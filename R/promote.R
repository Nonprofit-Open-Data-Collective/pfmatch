#' External tables for the promote head
#'
#' Gathers, for one [pf_match_grants()] result, every table outside the match
#' that the promote head's features read, restricted to what that result
#' needs. The output goes to [pf_promote_maybe()]. The features are the model
#' lab's (`data-dev/model-lab/00-foundation/features.R`, ported unchanged into
#' `R/promote-features.R`), and so are these inputs: each one below says where
#' the lab took it from. Leaving an optional input out does not stop the head
#' from running, but its features are then set as if nothing were found, which
#' is not how the head was trained, so its probabilities move.
#'
#' @param m A `pf_match` from [pf_match_grants()] (its `result` must carry the
#'   `pairs` attribute, as every cascade result does).
#' @param ref The reference bundle `m` was matched against (a list with
#'   `reference`, `token_idf` and `name_freq`, as [pf_build_reference()] or
#'   [pf_reference()] returns; the lab used `data-dev/REF-augmented.rds`). It
#'   must be the same object, in the same row order, because the pairs point
#'   into it by row (`.y`). Read: the rows of the candidate EINs (names, city,
#'   street key, PO box / mail-only / placeholder flags), the number of EINs
#'   and names at each candidate address across the whole reference, the token
#'   IDF and the name frequencies.
#' @param bmf The NCCS unified BMF: a path to `bmf_unified_geocoded.csv` (the
#'   lab's `../npmatch/data-raw/bmf_unified_geocoded.csv`) or a data frame with
#'   its columns `ein`, `org_name_raw`, `dba_name_raw`, `in_care_of_name_raw`,
#'   `subsection_code`, `ruling_date`, `group_exemption_number`,
#'   `affiliation_code`, `foundation_code`, `ntee_code_clean`,
#'   `revenue_amount`, `asset_amount`, `filing_requirement_code`,
#'   `first_year_in_bmf`, `last_year_in_bmf`, `org_addr_state`,
#'   `org_addr_zip`, `org_addr_full`. Kept for the candidate EINs, the funders
#'   (`EIN2`) and the filers (`ORG_EIN`), one row per EIN (the latest
#'   `last_year_in_bmf`).
#' @param orgtext Optional ORG-TEXT bundle ([pf_build_org_text()]; the lab's
#'   `data-dev/ORG-TEXT-BUNDLE.rds`), a path or a data frame with `ein`,
#'   `all_text`, `mission`, `prog_all`, `has_mission`, `has_program`,
#'   `n_programs`. Gives purpose-versus-mission coverage (with token IDF taken
#'   over the whole bundle, so pass all of it, not a slice) and the
#'   text-presence features. `NULL`: no candidate files text.
#' @param affil Optional Schedule A/R affiliation links
#'   ([pf_build_affiliation_links()]; the lab's `data-dev/AFFIL-LINKS.rds`), a
#'   path or a data frame with EIN columns `a` and `b`. `NULL`: no links.
#' @param dyads Optional dyad table ([pf_build_dyads()]; the lab's
#'   `data-dev/PF-DYADS-UNIFIED.rds`), a path or a data frame with `ein_a`,
#'   `ein_b`, `dyad_class`. `NULL`: no dyads.
#' @param frame Optional prior run whose `YES` picks give the funder and
#'   address lookups (`fr_same_funder_*`, `fr_grantee_prior`,
#'   `fr_addr_anchor`): a list with grant-level `grants` (`EIN2`, `status`,
#'   `ein`, an identity id `recipient_uid` or `recipient_id`, and `key` or
#'   `recip_street` + `recip_zip5`), and optionally an identity-level `status`
#'   with `grant_id`, `recipient_uid`, `status` and `ein` (the lab's
#'   `data-dev/TRI-V2-MATCH.rds` has both, and then the identity-level status
#'   decides). Identities of `m` are left out of it, as the lab left the scored
#'   identities out of the TRI-V2 frame. `NULL` (the default): the `YES`
#'   identities of `m` itself, which never include the `MAYBE` identities
#'   being promoted, so no identity is its own evidence.
#' @param grants Optional grant rows of the identities in `m` (for example
#'   [pf_prepare()]`$grants`), carrying the identity id in `recipient_id`.
#'   The group features (number of grants, funders, years, dollars, purpose
#'   text, funders' addresses) are read from every grant row of the identity,
#'   as in the lab. `NULL`: `m$grants`, which holds one representative row per
#'   identity when `m` was matched on [pf_prepare()]`$recipients`, so the counts
#'   are 1 and only that row's funder and purpose are seen. Also the source of
#'   the default `frame`'s funders.
#' @param verbose Print what was gathered.
#' @return A `pf_promote_context` list, for [pf_promote_maybe()] on the same
#'   `m`.
#' @seealso [pf_promote_maybe()]
#' @export
pf_promote_context <- function(m, ref, bmf, orgtext = NULL, affil = NULL,
                               dyads = NULL, frame = NULL, grants = NULL,
                               verbose = TRUE) {
  stopifnot(inherits(m, "pf_match"))
  say <- function(...) if (verbose) message(sprintf(...))
  pr <- attr(m$result, "pairs")
  if (is.null(pr) || !nrow(pr)) stop("pf_promote_context(): `m` has no candidate pairs.", call. = FALSE)
  P <- .pfp_prepare(pr)
  ids <- unique(P$grant_id)

  # ---- reference slice (lab 01-match.R, "the slice of the reference") ------
  bundle <- if (is.list(ref) && !is.null(ref$reference)) ref else list(reference = ref)
  if (is.null(bundle$token_idf) || is.null(bundle$name_freq))
    stop("pf_promote_context(): `ref` must be the reference bundle with `token_idf` and `name_freq`.",
         call. = FALSE)
  R <- bundle$reference
  need_cols <- c(".ein", "name", "dba", "name_key", "city", "state", "zip5", "street_key",
                 "street_num", "is_po_box", "is_mail_only", "name_placeholder")
  miss <- setdiff(need_cols, names(R))
  if (length(miss)) stop("pf_promote_context(): the reference lacks ", paste(miss, collapse = ", "), call. = FALSE)
  eins <- unique(P$.ein)
  w <- which(R$.ein %in% eins)
  ref_cand <- data.table(.row = w)
  for (v in need_cols) set(ref_cand, j = v, value = R[[v]][w])
  ky <- unique(paste(R$street_key, R$zip5)[sort(unique(P$.y))])
  pk <- paste(R$street_key, R$zip5)
  wp <- which(nzchar(R$street_key) & pk %in% ky)
  place <- data.table(place_key = pk[wp], .ein = R$.ein[wp], name_key = R$name_key[wp])[
    , list(place_n_eins = uniqueN(.ein), place_n_names = uniqueN(name_key)), by = place_key]
  rm(pk, wp)
  nf <- bundle$name_freq[names(bundle$name_freq) %in% unique(c(P$name_key_x, P$name_key_y))]
  n_ref <- nrow(R)
  say("  reference: %d rows for %d candidate EINs; %d place keys", nrow(ref_cand), length(eins), nrow(place))

  # ---- grant rows of the identities ----------------------------------------
  gc <- .pfp_grant_ctx(if (is.null(grants)) m$grants else grants, ids)
  say("  grant rows: %d for %d identities", nrow(gc), uniqueN(gc$identity))

  # ---- frame lookups (lab build.R lines 41-49) -----------------------------
  frame_tabs <- .pfp_frame_tabs(m, frame, gc, ids)
  say("  frame lookups: %d funder-EIN pairs, %d EINs with a grantee prior, %d address-EIN anchors",
      nrow(frame_tabs$funder_yes), nrow(frame_tabs$grantee_prior), nrow(frame_tabs$addr_yes))

  # ---- BMF ------------------------------------------------------------------
  need <- unique(c(P$ein_d, .pfp_digits(gc$EIN2), .pfp_digits(gc$ORG_EIN)))
  b <- .pfp_read_bmf(bmf, need)
  say("  BMF: %d EINs", nrow(b))

  # ---- org text -------------------------------------------------------------
  ot_cols <- c("ein", "all_text", "mission", "prog_all", "has_mission", "has_program", "n_programs")
  if (is.null(orgtext)) {
    ot <- data.table(ein = character(), all_text = character(), mission = character(), prog_all = character(),
                     has_mission = logical(), has_program = logical(), n_programs = numeric())
    text_idf <- stats::setNames(numeric(0), character(0))
  } else if (inherits(orgtext, "pfp_orgtext")) {
    # read and tokenised once by pf_refine_config(), for a batched run
    text_idf <- orgtext$text_idf
    ot <- orgtext$ot[ein %in% unique(P$ein_d)]
  } else {
    ot0 <- if (is.character(orgtext)) readRDS(orgtext) else orgtext
    ot0 <- as.data.table(ot0)
    miss <- setdiff(ot_cols, names(ot0))
    if (length(miss)) stop("pf_promote_context(): `orgtext` lacks ", paste(miss, collapse = ", "), call. = FALSE)
    toks <- pf_purpose_tokens(ot0$all_text, unique_only = TRUE)
    df <- table(unlist(toks, use.names = FALSE))
    text_idf <- stats::setNames(log(length(toks) / as.numeric(df)), names(df))
    rm(toks, df)
    ot <- ot0[ein %in% unique(P$ein_d)]
    rm(ot0)
  }
  say("  org text: %d rows for candidates; idf over %d tokens", nrow(ot), length(text_idf))

  # ---- affiliation links and dyads --------------------------------------------
  if (is.null(affil)) {
    af <- data.table(a = character(), b = character())
  } else {
    af0 <- as.data.table(if (is.character(affil)) readRDS(affil) else affil)
    e_all <- unique(c(P$ein_d, b$ein))
    af <- unique(rbind(af0[a %in% e_all & b %in% e_all, list(a, b)],
                       af0[a %in% e_all & b %in% e_all, list(a = b, b = a)]))
    rm(af0)
  }
  if (is.null(dyads)) {
    dy <- data.table(ein_a = character(), ein_b = character(), dyad_class = character())
  } else {
    dy0 <- as.data.table(if (is.character(dyads)) readRDS(dyads) else dyads)
    dy <- dy0[ein_a %in% P$ein_d & ein_b %in% P$ein_d, list(ein_a, ein_b, dyad_class)]
    rm(dy0)
  }
  say("  affiliation links: %d directed; dyads among candidates: %d", nrow(af), nrow(dy))

  structure(list(ref = ref_cand, place = place, n_ref = n_ref,
                 idf = data.table(token = names(bundle$token_idf), idf = as.numeric(bundle$token_idf)),
                 name_freq = data.table(name_key = names(nf), n = as.integer(nf)),
                 frame = frame_tabs, grant_ctx = gc, bmf = b, orgtext = ot, text_idf = text_idf,
                 affil = af, dyads = dy, ids = ids, n_pairs = nrow(P)),
            class = "pf_promote_context")
}

#' @export
print.pf_promote_context <- function(x, ...) {
  cat(sprintf("<pf_promote_context> %d identities, %d pairs; %d BMF EINs, %d org-text rows, %d frame anchors\n",
              length(x$ids), x$n_pairs, nrow(x$bmf), nrow(x$orgtext), nrow(x$frame$addr_yes)))
  invisible(x)
}

# Grant rows -> the lab's grant_ctx (01-match.R): one row per grant, with the
# identity id and the address key.
.pfp_grant_ctx <- function(g, ids) {
  g <- as.data.frame(g)
  idv <- if (!is.null(g$recipient_id)) as.character(g$recipient_id) else as.character(g$grant_id)
  keep <- idv %in% ids
  g <- g[keep, , drop = FALSE]; idv <- idv[keep]
  col <- function(nm) .pf_col(g, nm)
  lg <- function(nm) if (!is.null(g[[nm]])) as.logical(g[[nm]]) else rep(NA, nrow(g))
  key <- if (!is.null(g$key)) as.character(g$key) else pf_anchor_key(g$recip_street, g$recip_zip5)
  data.table(identity = idv, EIN2 = col("EIN2"), ORG_EIN = col("ORG_EIN"), TAX_YEAR = col("TAX_YEAR"),
             PF_15_G_PAID_PURPOSE = col("PF_15_G_PAID_PURPOSE"), PF_15_G_PAID_AMT = col("PF_15_G_PAID_AMT"),
             PF_15_G_PAID_RELATIONSHIP = col("PF_15_G_PAID_RELATIONSHIP"),
             recip_name = col("recip_name"), recip_street = col("recip_street"), recip_zip5 = col("recip_zip5"),
             recipient_type = col("recipient_type"), looks_personal = lg("looks_personal"),
             flag_individual = lg("flag_individual"), flag_government = lg("flag_government"),
             is_foreign = lg("is_foreign"), name_truncated = lg("name_truncated"))[, key := key][]
}

# Funder / address lookups from YES identities (lab build.R lines 41-49).
.pfp_frame_tabs <- function(m, frame, gc, ids) {
  if (inherits(frame, "pfp_frame")) return(.pfp_frame_tabs_pre(frame, ids))
  if (is.null(frame)) {
    res <- as.data.frame(m$result)
    y <- res[as.character(res$tier) %in% "YES" & .pfp_nz(res$overall_ein), , drop = FALSE]
    yes <- data.table(uid = as.character(y$.id), ein = .pfp_digits(y$overall_ein))
    fy <- unique(gc[identity %in% yes$uid, list(uid = identity, funder = .pfp_digits(EIN2), key)])
  } else {
    fg <- as.data.frame(if (is.data.frame(frame)) frame else frame$grants)
    st <- if (!is.data.frame(frame)) frame$status else NULL
    fkey <- if (!is.null(fg$key)) as.character(fg$key) else pf_anchor_key(fg$recip_street, fg$recip_zip5)
    fun <- .pfp_digits(.pf_col(fg, "EIN2"))
    if (!is.null(st) && all(c("grant_id", "recipient_uid", "status", "ein") %in% names(st)) &&
        !is.null(fg$recipient_uid)) {
      st <- as.data.table(st)
      yes <- st[as.character(status) == "YES" & .pfp_nz(ein), list(uid = as.character(recipient_uid), ein = .pfp_digits(ein))]
      yes <- yes[!uid %in% as.character(st$recipient_uid[st$grant_id %in% ids])]
      fid <- as.character(fg$recipient_uid)
      fy <- unique(as.data.table(list(uid = fid, funder = fun, key = fkey))[uid %in% yes$uid])
    } else {
      if (is.null(fg$status) || is.null(fg$ein))
        stop("pf_promote_context(): `frame` grants need `status` and `ein`.", call. = FALSE)
      fid <- if (!is.null(fg$recipient_uid)) as.character(fg$recipient_uid) else
             if (!is.null(fg$recipient_id)) as.character(fg$recipient_id) else as.character(fg$grant_id)
      own <- if (!is.null(fg$recipient_id)) as.character(fg$recipient_id) %in% ids else fid %in% ids
      ok <- as.character(fg$status) %in% "YES" & .pfp_nz(fg$ein) & !own
      yes <- unique(data.table(uid = fid[ok], ein = .pfp_digits(fg$ein[ok])), by = "uid")
      fy <- unique(as.data.table(list(uid = fid, funder = fun, key = fkey))[ok])
    }
  }
  fy[yes, on = "uid", ein := i.ein]
  list(funder_yes = fy[nzchar(funder), list(n_ids = uniqueN(uid)), by = c("funder", "ein")],
       grantee_prior = fy[nzchar(funder), list(n_funders = uniqueN(funder)), by = "ein"],
       addr_yes = fy[.pfp_nz(key), list(n_ids = uniqueN(uid)), by = c("key", "ein")])
}

.pfp_BMF_COLS <- c("ein", "org_name_raw", "dba_name_raw", "in_care_of_name_raw",
  "subsection_code", "ruling_date", "group_exemption_number", "affiliation_code", "foundation_code",
  "ntee_code_clean", "revenue_amount", "asset_amount", "filing_requirement_code", "first_year_in_bmf",
  "last_year_in_bmf", "org_addr_state", "org_addr_zip", "org_addr_full")

.pfp_read_bmf <- function(bmf, need) {
  # already read, digit-cleaned and cut to one row per EIN by pf_refine_config()
  if (inherits(bmf, "pfp_bmf")) return(bmf$b[ein %in% need])
  if (is.character(bmf)) {
    b <- fread(bmf, select = .pfp_BMF_COLS,
               colClasses = list(character = c("ein", "ruling_date", "org_addr_zip")), showProgress = FALSE)
  } else {
    b <- as.data.table(bmf)
    miss <- setdiff(.pfp_BMF_COLS, names(b))
    if (length(miss)) stop("pf_promote_context(): `bmf` lacks ", paste(miss, collapse = ", "), call. = FALSE)
    b <- b[, .pfp_BMF_COLS, with = FALSE]
    for (v in c("ein", "ruling_date", "org_addr_zip")) set(b, j = v, value = as.character(b[[v]]))
  }
  b[, ein := .pfp_digits(ein)]
  b <- b[ein %in% need]
  setorder(b, ein, -last_year_in_bmf, na.last = TRUE)
  b[!duplicated(ein)]
}

# ------------------------------------------------------------------ head ----
.pfp_head_env <- new.env(parent = emptyenv())

.pfp_head <- function() {
  if (!requireNamespace("xgboost", quietly = TRUE))
    stop("pf_promote_maybe() needs the 'xgboost' package (>= 3.0): install.packages(\"xgboost\").",
         call. = FALSE)
  if (is.null(.pfp_head_env$head)) {
    dir <- system.file("extdata", "promote-head", package = "pfmatch")
    if (!nzchar(dir)) stop("promote head files not found in the installed pfmatch.", call. = FALSE)
    meta <- as.list(read.dcf(file.path(dir, "head.dcf"))[1, ])
    .pfp_head_env$head <- list(
      booster = xgboost::xgb.load(file.path(dir, meta$model)),
      cols = readLines(file.path(dir, meta$columns)),
      t95 = as.numeric(meta$t95), tk = as.numeric(meta$tk), meta = meta)
  }
  .pfp_head_env$head
}

# Score every shortlisted pair of `m` with the head; the lab's score2.R for
# the variant without the truncation rule. Returns the shortlist with `p`.
.pf_promote_score <- function(m, context, verbose = FALSE) {
  stopifnot(inherits(m, "pf_match"), inherits(context, "pf_promote_context"))
  if (!requireNamespace("stringdist", quietly = TRUE))
    stop("pf_promote_maybe() needs the 'stringdist' package.", call. = FALSE)
  hd <- .pfp_head()
  P <- .pfp_prepare(attr(m$result, "pairs"))
  if (nrow(P) != context$n_pairs || !setequal(unique(P$grant_id), context$ids))
    stop("`context` was built for a different match; rebuild it with pf_promote_context(m, ...).", call. = FALSE)
  if (anyDuplicated(P[, list(grant_id, ein_d)])) {
    setorder(P, grant_id, ein_d, -score)
    P <- P[!duplicated(P[, list(grant_id, ein_d)])]
    setorder(P, .r)
    P[, .r := .I]
  }
  ctx <- list2env(context[setdiff(names(context), c("ids", "n_pairs"))])
  ctx$grant_ctx <- copy(context$grant_ctx)
  setkey(ctx$idf, token)
  ctx$cache <- new.env()
  res <- as.data.frame(m$result)
  rule_pick <- stats::setNames(as.character(res$overall_ein), as.character(res$.id))
  FE <- .pfp_build(P, ctx, rule_pick, verbose = verbose)
  S <- FE[in_shortlist == TRUE]
  S <- merge(S, .pfp_trunc_features(S), by = c("grant_id", "ein_d"))
  X <- .pfp_design(S, hd$cols)
  S[, p := stats::predict(hd$booster, xgboost::xgb.DMatrix(X))]
  setorder(S, grant_id, -p, ein_d)
  S
}

#' Promote MAYBE identities with the model lab's head
#'
#' Scores every candidate on the shortlist of each `MAYBE` identity with the
#' gradient-boosted head the model lab trained (round 4, variant `noN_trunc`:
#' all lab features except the cascade's own rule outputs, plus the
#' truncation features; `inst/extdata/promote-head`), and moves the `MAYBE` to
#' `YES` when the head's top candidate clears the threshold. Opt-in: nothing
#' in the pipeline calls it.
#'
#' @section What it does, per MAYBE identity:
#' The shortlist is the lab's: the 30 best candidates by rule score, plus any
#' with `cmp_name >= 0.5`, plus the cascade's pick. Each gets a probability
#' `p` that it is the right EIN; the head's top is the highest `p`.
#' \describe{
#'   \item{guard}{An identity whose name reads as a person care of a school
#'     ([pf_recipient_kind()] `person_care_of_edu`) is never promoted: the
#'     true recipient is a student or teacher, not an exempt body.}
#'   \item{`mode = "keep_pick"`}{`YES` when the head's top candidate is the
#'     cascade's own pick and its `p` is at least the threshold (default
#'     `tk`). The pick never changes.}
#'   \item{`mode = "free"`}{`YES` when the head's top `p` is at least the
#'     threshold (default `t95`), with the head's top as the pick; the
#'     `overall_*` columns are rewritten from that pair when it differs.}
#' }
#' `YES` and `NO` identities are never touched.
#'
#' @section Thresholds and what they were measured on:
#' Fixed in `data-dev/model-lab/10-round4/train4.R` on 797 labelled `MAYBE`
#' identities (out of fold), with a grant to a public body labelled as its
#' support organisation's (PTO, foundation, "friends of"): `t95` is the
#' lowest threshold with precision of at least 95% for the free pick, `tk` the
#' same for the kept pick (`head.dcf` in the head's folder has the values and
#' the out-of-fold counts). On a simple random draw of 400 `MAYBE` identities
#' the head promoted 146 in keep_pick (4 wrong of 138 labelled, 97.1%) and
#' 135 in free mode (4 of 128, 96.9%).
#'
#' @param m A `pf_match` from [pf_match_grants()].
#' @param context The [pf_promote_context()] of the same `m`.
#' @param mode `"keep_pick"` (the default) or `"free"`.
#' @param threshold Probability the head's top must reach; `NULL` uses the
#'   lab's `tk` for `keep_pick` and `t95` for `free`.
#' @return `m` with promoted identities' `result$tier` set to `"YES"` and
#'   three new result columns: `promote_p` (the head's top probability, `NA`
#'   for identities not scored), `promote_reason` (`"keep_pick"`, `"free"`,
#'   `"free:repick"` for a promotion; otherwise `"below_threshold"`,
#'   `"top_not_pick"`, `"guard:person_care_of_edu"`, `"no_candidates"`; `NA`
#'   for `YES` and `NO`), and `promote_from_ein` (the cascade's pick where
#'   `free` replaced it).
#' @seealso [pf_promote_context()]
#' @examples
#' \dontrun{
#' ctx <- pf_promote_context(m, ref, bmf = "bmf_unified_geocoded.csv",
#'                           orgtext = "ORG-TEXT-BUNDLE.rds",
#'                           affil = "AFFIL-LINKS.rds", dyads = "PF-DYADS-UNIFIED.rds",
#'                           grants = prep$grants)
#' m2 <- pf_promote_maybe(m, ctx, mode = "keep_pick")
#' table(m2$result$promote_reason)
#' }
#' @export
pf_promote_maybe <- function(m, context, mode = c("keep_pick", "free"), threshold = NULL) {
  stopifnot(inherits(m, "pf_match"))
  mode <- match.arg(mode)
  hd <- .pfp_head()
  thr <- if (is.null(threshold)) (if (mode == "free") hd$t95 else hd$tk) else as.numeric(threshold)
  res <- as.data.frame(m$result)
  res$promote_p <- NA_real_
  res$promote_reason <- NA_character_
  res$promote_from_ein <- NA_character_
  maybe <- which(as.character(res$tier) %in% "MAYBE")
  done <- function() structure(.pf_setresult(m, .pf_reclass(res, m$result)), class = class(m))
  if (!length(maybe)) return(done())
  res$promote_reason[maybe] <- "no_candidates"

  S <- .pf_promote_score(m, context)
  ids <- as.character(res$.id[maybe])
  S <- S[grant_id %in% ids]
  if (!nrow(S)) return(done())
  top <- S[!duplicated(grant_id)]                     # S is ordered by -p within identity
  kind <- pf_recipient_kind(S$name_x)
  guard <- tapply(kind$person_care_of_edu, S$grant_id, any)
  top$guard <- as.logical(guard[top$grant_id])
  r <- match(top$grant_id, as.character(res$.id))
  pick <- .pfp_digits(res$overall_ein[r])
  is_pick <- nzchar(pick) & top$ein_d == pick
  res$promote_p[r] <- top$p
  won <- if (mode == "keep_pick") ifelse(is_pick, "keep_pick", "top_not_pick")
         else ifelse(is_pick, "free", "free:repick")
  why <- ifelse(top$guard, "guard:person_care_of_edu", ifelse(top$p < thr, "below_threshold", won))
  res$promote_reason[r] <- why
  up <- why %in% c("keep_pick", "free", "free:repick")
  if (any(up)) {
    if (is.factor(res$tier) && !"YES" %in% levels(res$tier)) levels(res$tier) <- c(levels(res$tier), "YES")
    res$tier[r[up]] <- "YES"
    rp <- which(why == "free:repick")
    if (length(rp)) {
      pr <- as.data.frame(attr(m$result, "pairs"))
      k <- match(paste(top$grant_id[rp], top$ein[rp]), paste(pr$.id, pr$.ein))
      rr <- r[rp]
      res$promote_from_ein[rr] <- res$overall_ein[rr]
      res$overall_ein[rr] <- pr$.ein[k]
      if (!is.null(pr$name_y)) res$overall_name_y[rr] <- pr$name_y[k]
      if (!is.null(pr$score)) res$overall_score[rr] <- pr$score[k]
      if (!is.null(pr$name_key) && !is.null(res$overall_name_sim)) res$overall_name_sim[rr] <- pr$name_key[k]
    }
  }
  done()
}
