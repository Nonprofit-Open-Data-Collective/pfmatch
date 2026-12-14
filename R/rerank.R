#' Re-pick a MAYBE among its own candidates
#'
#' Applies the model lab's re-rank edits (`data-dev/model-lab/04-rules`,
#' report section 7, scored in `05-score.R`) to every `MAYBE` identity of a
#' [pf_match_grants()] result. Only the pick moves: the tier stays `MAYBE`.
#' Off unless called; a fresh labelled draw decides whether to use it.
#'
#' @section The rules:
#' For each `MAYBE`, the pick is compared with the `top_n` highest-scoring
#' non-pick candidates (the *alts*; hard-vetoed pairs are left out). The rules
#' are tried in this fixed order, and the first that fires decides; within a
#' rule the highest-scoring qualifying alt becomes the pick. `edits` only
#' chooses which rules are on.
#' \describe{
#'   \item{E1 (lab R1)}{an alt is address-anchored (another identity in the
#'     same run cleared `YES` to that EIN from the same street + ZIP key; see
#'     [pf_address_anchors()]) **and** files ORG-TEXT. No condition on the
#'     pick. Needs both `anchors` and `orgtext_eins`; skipped otherwise.
#'     Lab: 41 switched, 26 right, 8 right picks lost (net +18).}
#'   \item{E2, house number (lab R2)}{an alt's house number equals the
#'     grant's and the pick's conflicts with it. Lab: net +3 (marginal).}
#'   \item{E2, foundation word (lab R3)}{an alt's house number equals the
#'     grant's and the pick adds a foundation word (`FOUNDATION`, `FDN`,
#'     `FUND`, `ENDOWMENT`, `TRUST`) absent from the grant name. Lab: net +4.}
#'   \item{E4}{the pick adds a sibling marker ([pf_sibling_words()]) or a
#'     booster word (`BOOSTER(S)`, `PTA`, `PTO`, `PTSA`, `PARENT`, `ALUMNI`;
#'     npmatch's `kw_booster` group) absent from the grant name, and an alt
#'     does not. Proposed in the lab (such candidates were never the true EIN
#'     in 174 and 117 identities) but not part of its scorer, so unmeasured.}
#' }
#' There is no score tie band: an alt anywhere in the top `top_n` qualifies,
#' and so does every alt tied with the `top_n`-th on score (pair scores tie
#' often; without this the cut falls on row order).
#' E4 is off by default (`edits = c("E1", "E2")` reproduces the lab's scorer);
#' on the first locked holdout it fired 5 times that the lab never measured.
#'
#' House numbers are the leading number of the normalised street (the box
#' number for a PO box), read from the pairs' `street_norm_x` / `street_norm_y`
#' as the lab's `stnum_state` was, falling back to `street_x` / `street_y` and
#' then the grants' `recip_street`. "Adds a word" means the word is in the
#' candidate name and not in the grant name.
#'
#' For E1 an identity is anchored if ANY of its address keys carries the
#' anchor, as in the lab, where an identity's keys came from all of its grant
#' rows. Pass those in `keys` when the identity filed under more than one
#' address; by default the key is built from the grant's own street and ZIP.
#'
#' @param m A `pf_match` from [pf_match_grants()].
#' @param anchors Optional data frame with `key` (from [pf_anchor_key()]) and
#'   `ein`: the YES matches of other identities in the same run, usually
#'   [pf_address_anchors()]`(m)`.
#' @param orgtext_eins Optional EINs that file ORG-TEXT: a character vector, or
#'   a frame with an `ein` column such as [pf_build_org_text()]'s.
#' @param keys Optional data frame with `id` (the identity, `result$.id`) and
#'   `key` ([pf_anchor_key()]): every address key the identity filed under.
#'   Added to the key built from the grant's own street and ZIP.
#' @param edits Which rules to apply: any of `"E1"`, `"E2"`, `"E4"`. The
#'   default leaves E4 off.
#' @param top_n How many non-pick candidates, by score, each rule may switch to.
#' @return `m` with `result$overall_ein`, `overall_name_y`, `overall_score`
#'   and `overall_name_sim` rewritten where a rule fired, and two new result
#'   columns: `rerank` (`"E1:anchor_orgtext"`, `"E2:stnum_conflict"`,
#'   `"E2:foundation_word"`, `"E4:sibling_or_booster"`, `NA` otherwise) and
#'   `rerank_from_ein`.
#' @export
pf_rerank_maybe <- function(m, anchors = NULL, orgtext_eins = NULL, keys = NULL,
                            edits = c("E1", "E2"), top_n = 10L) {
  stopifnot(inherits(m, "pf_match"))
  edits <- match.arg(edits, c("E1", "E2", "E4"), several.ok = TRUE)
  res <- as.data.frame(m$result)
  res$rerank <- NA_character_
  res$rerank_from_ein <- NA_character_
  pr <- as.data.frame(attr(m$result, "pairs"))
  done <- function() structure(.pf_setresult(m, .pf_reclass(res, m$result)),
                               class = "pf_match")
  live <- res$.id[as.character(res$tier) %in% "MAYBE" & !is.na(res$overall_ein)]
  if (!nrow(pr) || !length(live)) return(done())
  if (!is.null(pr$veto)) pr <- pr[!(pr$veto %in% TRUE), , drop = FALSE]
  pr <- pr[pr$.id %in% live, , drop = FALSE]
  pr$ein <- .pf_ein(pr$.ein)
  pr <- pr[!is.na(pr$ein), , drop = FALSE]
  pr <- pr[order(pr$.id, -pr$score), , drop = FALSE]
  pr <- pr[!duplicated(paste(pr$.id, pr$ein)), , drop = FALSE]
  if (!nrow(pr)) return(done())

  g <- m$grants
  gi <- match(pr$.id, g$grant_id)
  gname <- if (!is.null(g$recip_name)) as.character(g$recip_name)[gi] else rep("", nrow(pr))
  graw <- if (!is.null(g$recip_street)) as.character(g$recip_street)[gi] else rep(NA_character_, nrow(pr))
  gstreet <- if (!is.null(pr$street_norm_x)) as.character(pr$street_norm_x)
             else if (!is.null(pr$street_x)) as.character(pr$street_x) else graw
  gzip <- if (!is.null(g$recip_zip5)) as.character(g$recip_zip5)[gi] else rep(NA_character_, nrow(pr))
  cstreet <- if (!is.null(pr$street_norm_y)) as.character(pr$street_norm_y)
             else if (!is.null(pr$street_y)) as.character(pr$street_y) else rep(NA_character_, nrow(pr))
  cname <- as.character(pr$name_y)

  # ---- per-candidate features --------------------------------------------
  nx <- .pf_stnum(gstreet); ny <- .pf_stnum(cstreet)
  pr$st_equal    <- nzchar(nx) & nzchar(ny) & nx == ny
  pr$st_conflict <- nzchar(nx) & nzchar(ny) & nx != ny
  fdn <- " (FOUNDATION|FDN|FUND|ENDOWMENT|TRUST) "
  bst <- " (BOOSTER|BOOSTERS|PTA|PTO|PTSA|PARENT|ALUMNI) "
  sx <- paste0(" ", .pf_rr_clean(gname), " "); sy <- paste0(" ", .pf_rr_clean(cname), " ")
  pr$adds_fdn <- grepl(fdn, sy) & !grepl(fdn, sx)
  qt <- .pf_sib_tokens(gname); bt <- .pf_sib_tokens(cname)
  sibre <- pf_sibling_words()
  sib <- vapply(seq_len(nrow(pr)), function(i) {
    extra <- bt[[i]][!bt[[i]] %in% qt[[i]]]
    length(extra) > 0 && grepl(sibre, paste(extra, collapse = " "), perl = TRUE)
  }, logical(1))
  pr$adds_sib <- sib | (grepl(bst, sy) & !grepl(bst, sx))
  pr$anch_txt <- FALSE
  use_e1 <- "E1" %in% edits && !is.null(anchors) && !is.null(orgtext_eins)
  if (use_e1) {
    ot <- if (is.data.frame(orgtext_eins)) orgtext_eins$ein else orgtext_eins
    ot <- unique(.pf_ein(ot))
    # every key the identity filed under: its own street + ZIP, plus `keys`
    own <- data.frame(id = pr$.id, key = pf_anchor_key(graw, gzip), stringsAsFactors = FALSE)
    if (!is.null(keys)) own <- rbind(own, data.frame(id = as.character(keys$id), key = as.character(keys$key),
                                                     stringsAsFactors = FALSE))
    own <- unique(own[!is.na(own$key) & nzchar(own$key), , drop = FALSE])
    ak <- paste(anchors$key, .pf_ein(anchors$ein))
    kk <- merge(own, data.frame(id = pr$.id, ein = pr$ein, stringsAsFactors = FALSE), by = "id")
    hit <- unique(paste(kk$id, kk$ein)[paste(kk$key, kk$ein) %in% ak])
    pr$anch_txt <- paste(pr$.id, pr$ein) %in% hit & pr$ein %in% ot
  }

  # ---- rules, per identity -----------------------------------------------
  sp <- split(seq_len(nrow(pr)), pr$.id)
  for (id in names(sp)) {
    rows <- sp[[id]]
    r <- match(id, res$.id)
    pick_ein <- .pf_ein(res$overall_ein[r])
    pk <- rows[pr$ein[rows] == pick_ein]
    alt <- rows[pr$ein[rows] != pick_ein]
    if (length(alt) > top_n)                  # already ordered by score; ties at the cutoff stay in
      alt <- alt[pr$score[alt] >= pr$score[alt[top_n]]]
    if (!length(alt)) next
    p_ok <- length(pk) == 1L
    choice <- NA_integer_; why <- NA_character_
    try_rule <- function(q, label) {
      if (is.na(choice) && any(q)) {
        choice <<- alt[which(q)[1L]]; why <<- label
      }
    }
    if (use_e1) try_rule(pr$anch_txt[alt], "E1:anchor_orgtext")
    if ("E2" %in% edits && p_ok) {
      try_rule(pr$st_equal[alt] & pr$st_conflict[pk], "E2:stnum_conflict")
      try_rule(pr$st_equal[alt] & pr$adds_fdn[pk], "E2:foundation_word")
    }
    if ("E4" %in% edits && p_ok && pr$adds_sib[pk])
      try_rule(!pr$adds_sib[alt], "E4:sibling_or_booster")
    if (is.na(choice)) next
    res$rerank[r] <- why
    res$rerank_from_ein[r] <- res$overall_ein[r]
    res$overall_ein[r] <- pr$.ein[choice]
    res$overall_name_y[r] <- pr$name_y[choice]
    res$overall_score[r] <- pr$score[choice]
    if (!is.null(pr$name_key) && !is.null(res$overall_name_sim))
      res$overall_name_sim[r] <- pr$name_key[choice]
  }
  done()
}

#' Address anchors from the YES matches of a run
#'
#' One row per (address key, EIN) that some identity cleared `YES` to, for
#' rule E1 of [pf_rerank_maybe()]. Because the identities being re-ranked are
#' `MAYBE`, an identity never anchors itself.
#'
#' @param m A `pf_match` from [pf_match_grants()].
#' @return A data frame with `key` ([pf_anchor_key()]), `ein` and `n_ids`
#'   (distinct YES grants at that key that matched that EIN).
#' @export
pf_address_anchors <- function(m) {
  stopifnot(inherits(m, "pf_match"))
  res <- as.data.frame(m$result)
  y <- res[as.character(res$tier) %in% "YES" & !is.na(res$overall_ein), , drop = FALSE]
  g <- m$grants[match(y$.id, m$grants$grant_id), , drop = FALSE]
  d <- data.frame(key = pf_anchor_key(g$recip_street, g$recip_zip5),
                  ein = .pf_ein(y$overall_ein), id = y$.id,
                  stringsAsFactors = FALSE)
  d <- d[!is.na(d$key) & !is.na(d$ein), , drop = FALSE]
  if (!nrow(d)) return(data.frame(key = character(0), ein = character(0),
                                  n_ids = integer(0)))
  a <- stats::aggregate(id ~ key + ein, d, function(v) length(unique(v)))
  names(a)[3] <- "n_ids"
  a
}

#' Address key for the triangulation anchor
#'
#' The street with everything but letters and digits removed, a bar, and the
#' ZIP5: the key the triangulation frame (`dev/build-triangulation-sample.R`)
#' and the model lab's `fr_addr_anchor` use. `NA` for a PO box, a blank street
#' or a blank ZIP.
#'
#' @param street,zip5 Street line and five-digit ZIP.
#' @return Character vector of keys.
#' @examples
#' pf_anchor_key(c("12 Main St.", "PO Box 7"), c("59715", "59715"))
#' @export
pf_anchor_key <- function(street, zip5) {
  sq <- function(v) { v <- as.character(v); v[is.na(v)] <- ""; trimws(v) }
  st <- gsub("[^A-Z0-9]", "", toupper(sq(street)))
  z <- sq(zip5)
  pobox <- grepl("^P?O?BOX|^POST", st)
  ifelse(nzchar(st) & !pobox & nzchar(z), paste(st, z, sep = "|"), NA_character_)
}

.pf_rr_clean <- function(x) {
  x <- toupper(ifelse(is.na(x), "", as.character(x)))
  trimws(gsub(" +", " ", gsub("[^A-Z0-9 ]", " ", x)))
}

# Leading house number of a street (or the number of a PO box), "" if none.
# The lab's street parser, cut to the number.
.pf_stnum <- function(s) {
  s <- .pf_rr_clean(s)
  pob <- grepl("^(P ?O ?)?BOX [0-9A-Z]|^POB [0-9]|^PO DRAWER|^P O DRAWER|^DRAWER [0-9]", s)
  first <- sub(" .*$", "", s)
  num <- ifelse(grepl("^[0-9]", first), first, "")
  if (any(pob)) {
    tl <- strsplit(s[pob], " ", fixed = TRUE)
    num[pob] <- vapply(tl, function(t) {
      d <- t[grepl("[0-9]", t)]; if (length(d)) d[1] else ""
    }, character(1))
  }
  num
}
