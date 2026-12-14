#' Settings for the opt-in MAYBE refinements in a batched run
#'
#' Bundles what [pf_run_batches()] (and so [pf_link()]) needs to apply the
#' model lab's two `MAYBE` refinements inside the batch loop, where the scored
#' pairs still exist: [pf_rerank_maybe()] re-picks a `MAYBE` among its own
#' candidates, and [pf_promote_maybe()] moves a `MAYBE` to `YES` when the
#' promote head is confident. Everything that does not depend on the batch --
#' the BMF, the ORG-TEXT bundle and its token IDF, the affiliation links, the
#' prior run's `YES` picks -- is read and prepared here, once, so a batch pays
#' only for its own slice.
#'
#' @section The frame, and why it must be a prior run:
#' `frame` is the output of an earlier run over the grants (a [pf_link()]
#' result, `list(status, grants)` with identity-level `status` and grant-level
#' `grants`, or a grant-level data frame with `status`, `ein`, `EIN2` and
#' `recip_street` + `recip_zip5`). Its `YES` picks are the evidence both steps
#' read: the address anchors of re-rank rule E1 ([pf_address_anchors()]: some
#' other identity at the same street + ZIP cleared `YES` to that EIN) and the
#' promote head's funder and address lookups (`fr_same_funder_*`,
#' `fr_grantee_prior`, `fr_addr_anchor`; see [pf_promote_context()]).
#'
#' It has to be a *prior* run because the lookups are only meaningful over the
#' whole file, and a batch sees only itself: the current run's `YES` picks do
#' not exist yet for the batches still to come. That is how the lab built them
#' (from the TRI-V2 frame, `data-dev/model-lab/06-holdout/package-rerun.R` and
#' `08-round3/package-check.R`). Each batch's own identities are left out of the
#' frame before the lookups are counted, so no identity is its own evidence.
#' Without a `frame`, E1 is skipped and the promote head falls back to the
#' batch's own `YES` picks, which is not how it was trained.
#'
#' The grants' street and ZIP must be in the frame, since the anchors are keyed
#' on them; a bare [pf_run_batches()] status frame does not carry the street.
#'
#' @param rerank Apply [pf_rerank_maybe()] to each batch.
#' @param promote `"off"` (the default), or the [pf_promote_maybe()] mode:
#'   `"keep_pick"` or `"free"`.
#' @param frame A prior run; see *The frame, and why it must be a prior run*.
#'   Needed for rule E1, and strongly advised for the promote head.
#' @param bmf The NCCS unified BMF, as [pf_promote_context()] takes it (a path
#'   to `bmf_unified_geocoded.csv` or a data frame). Required when `promote` is
#'   on.
#' @param orgtext The ORG-TEXT bundle ([pf_build_org_text()]), a path or a data
#'   frame. Rule E1 needs it (an anchored alt must file ORG-TEXT); the promote
#'   head reads its text features from it.
#' @param affil Optional affiliation links ([pf_build_affiliation_links()]), a
#'   path or a data frame, for the promote head.
#' @param rerank_edits Which re-rank rules to apply; see [pf_rerank_maybe()].
#'   E1 is dropped, with a message, when `frame` or `orgtext` is missing.
#' @param promote_threshold Passed to [pf_promote_maybe()] as `threshold`;
#'   `NULL` uses the head's own (`tk` for `keep_pick`, `t95` for `free`).
#' @param dyads Optional dyad table for the promote head's dyad features (the
#'   lab's `data-dev/PF-DYADS-UNIFIED.rds`), a path or a data frame. `NULL`
#'   uses the `dyads` given to [pf_run_batches()], if any. Giving it here does
#'   not switch on the dyad collapse.
#' @param verbose Say what was read.
#' @return A `pf_refine_config` list, for `refine =` of [pf_run_batches()] or
#'   [pf_link()].
#' @seealso [pf_rerank_maybe()], [pf_promote_maybe()], [pf_not_exempt_guard()]
#' @examples
#' \dontrun{
#' prior <- readRDS("prior-link.rds")              # an earlier pf_link() result
#' cfg <- pf_refine_config(rerank = TRUE, promote = "keep_pick", frame = prior,
#'                         bmf = "bmf_unified_geocoded.csv",
#'                         orgtext = "ORG-TEXT-BUNDLE.rds",
#'                         affil = "AFFIL-LINKS.rds")
#' lnk <- pf_link(prep, ref, refine = cfg)
#' }
#' @export
pf_refine_config <- function(rerank = FALSE, promote = c("off", "keep_pick", "free"),
                             frame = NULL, bmf = NULL, orgtext = NULL, affil = NULL,
                             rerank_edits = c("E1", "E2"), promote_threshold = NULL,
                             dyads = NULL, verbose = TRUE) {
  say <- function(...) if (verbose) message(sprintf(...))
  if (!is.logical(rerank) || length(rerank) != 1L || is.na(rerank))
    stop("pf_refine_config(): `rerank` must be TRUE or FALSE.", call. = FALSE)
  promote <- match.arg(promote)
  rerank_edits <- match.arg(rerank_edits, c("E1", "E2", "E4"), several.ok = TRUE)
  on_promote <- promote != "off"
  if (!is.null(promote_threshold) &&
      (!is.numeric(promote_threshold) || length(promote_threshold) != 1L ||
       is.na(promote_threshold)))
    stop("pf_refine_config(): `promote_threshold` must be one number or NULL.", call. = FALSE)
  if (on_promote) {
    if (is.null(bmf))
      stop("pf_refine_config(): promote = \"", promote, "\" needs `bmf`, the NCCS unified BMF ",
           "(a path to bmf_unified_geocoded.csv or a data frame).", call. = FALSE)
    for (p in c("xgboost", "stringdist"))
      if (!requireNamespace(p, quietly = TRUE))
        stop("pf_refine_config(): the promote head needs the '", p, "' package.", call. = FALSE)
  }
  if (!rerank && !on_promote)
    say("pf_refine_config(): rerank = FALSE and promote = \"off\": the run is unchanged.")

  # E1 needs evidence it cannot run without: say so once, here, not per batch
  e1 <- rerank && "E1" %in% rerank_edits
  if (e1 && (is.null(frame) || is.null(orgtext))) {
    say("pf_refine_config(): re-rank rule E1 skipped (needs both `frame` and `orgtext`).")
    e1 <- FALSE
  }
  edits <- if (rerank) (if (e1) rerank_edits else setdiff(rerank_edits, "E1")) else character(0)

  need_frame <- e1 || on_promote
  fr <- if (!is.null(frame) && need_frame) .pfp_frame_prep(frame) else NULL
  if (!is.null(fr)) say("  frame: %s YES identities, %s grant rows",
                        format(fr$n_yes, big.mark = ","), format(nrow(fr$rows), big.mark = ","))

  # ORG-TEXT: the EIN set for E1; the slim bundle and its IDF for the head
  ot_eins <- NULL; ot <- NULL
  if (!is.null(orgtext) && (e1 || on_promote)) {
    ot0 <- if (is.character(orgtext)) readRDS(orgtext) else orgtext
    if (!is.data.frame(ot0)) stop("pf_refine_config(): `orgtext` must be a data frame or a path to one.",
                                  call. = FALSE)
    ot0 <- as.data.table(ot0)
    if (e1) ot_eins <- unique(.pf_ein(ot0$ein))
    if (on_promote) {
      ot_cols <- c("ein", "all_text", "mission", "prog_all", "has_mission", "has_program", "n_programs")
      miss <- setdiff(ot_cols, names(ot0))
      if (length(miss)) stop("pf_refine_config(): `orgtext` lacks ", paste(miss, collapse = ", "), call. = FALSE)
      toks <- pf_purpose_tokens(ot0$all_text, unique_only = TRUE)
      df <- table(unlist(toks, use.names = FALSE))
      idf <- stats::setNames(log(length(toks) / as.numeric(df)), names(df))
      rm(toks, df)
      ot <- structure(list(ot = ot0, text_idf = idf, n = nrow(ot0)), class = "pfp_orgtext")
    }
    say("  org text: %s rows", format(nrow(ot0), big.mark = ","))
    rm(ot0)
  }
  b <- NULL; af <- NULL; dy <- NULL
  if (on_promote) {
    b <- structure(list(b = .pfp_bmf_pre(bmf)), class = "pfp_bmf")
    say("  BMF: %s EINs", format(nrow(b$b), big.mark = ","))
    if (!is.null(affil)) af <- as.data.table(if (is.character(affil)) readRDS(affil) else affil)
    if (!is.null(dyads)) dy <- as.data.table(if (is.character(dyads)) readRDS(dyads) else dyads)
  }

  head <- if (on_promote) .pfp_head_meta() else NULL
  id <- list(
    rerank = rerank, rerank_edits = edits, rerank_top_n = if (rerank) 10L else NULL,
    promote = promote,
    promote_threshold = if (on_promote) (promote_threshold %||% "head default") else NULL,
    head = head,
    frame = if (is.null(fr)) NULL else list(n_rows = nrow(fr$rows), n_yes = fr$n_yes, mode = fr$mode),
    orgtext = if (is.null(ot) && is.null(ot_eins)) NULL else
      (if (!is.null(ot)) ot$n else length(ot_eins)),
    bmf = if (is.null(b)) NULL else nrow(b$b),
    affil = if (is.null(af)) NULL else nrow(af),
    dyads = if (!on_promote) NULL else if (is.null(dy)) "run" else
      list(n = nrow(dy), classes = table(as.character(dy$dyad_class))))
  structure(list(rerank = rerank, rerank_edits = edits, e1 = e1, promote = promote,
                 promote_threshold = promote_threshold, frame = fr, orgtext = ot,
                 orgtext_eins = ot_eins, bmf = b, affil = af, dyads = dy, id = id),
            class = "pf_refine_config")
}

#' @export
print.pf_refine_config <- function(x, ...) {
  cat(sprintf("<pf_refine_config> rerank: %s | promote: %s%s | frame: %s\n",
              if (x$rerank) paste(x$rerank_edits, collapse = "+") else "off",
              x$promote,
              if (x$promote != "off" && !is.null(x$promote_threshold))
                sprintf(" (threshold %.4f)", x$promote_threshold) else "",
              if (is.null(x$frame)) "none" else
                sprintf("%s YES identities", format(x$frame$n_yes, big.mark = ","))))
  invisible(x)
}

# The head's identity for the run stamp, read without loading xgboost.
.pfp_head_meta <- function() {
  f <- system.file("extdata", "promote-head", "head.dcf", package = "pfmatch")
  if (!nzchar(f)) return(NA_character_)
  meta <- as.list(read.dcf(f)[1, ])
  list(model = meta$model, t95 = meta$t95, tk = meta$tk)
}

# The whole BMF, prepared as .pfp_read_bmf() prepares its slice: one row per
# EIN, the latest last_year_in_bmf. Filtering this to a batch's EINs gives the
# same rows as reading the slice directly.
.pfp_bmf_pre <- function(bmf) {
  if (is.character(bmf)) {
    b <- fread(bmf, select = .pfp_BMF_COLS,
               colClasses = list(character = c("ein", "ruling_date", "org_addr_zip")), showProgress = FALSE)
  } else {
    b <- as.data.table(bmf)
    miss <- setdiff(.pfp_BMF_COLS, names(b))
    if (length(miss)) stop("pf_refine_config(): `bmf` lacks ", paste(miss, collapse = ", "), call. = FALSE)
    b <- b[, .pfp_BMF_COLS, with = FALSE]
    for (v in c("ein", "ruling_date", "org_addr_zip")) set(b, j = v, value = as.character(b[[v]]))
  }
  b[, ein := .pfp_digits(ein)]
  setorder(b, ein, -last_year_in_bmf, na.last = TRUE)
  b[!duplicated(ein)]
}

# A prior run's YES grant rows, slimmed once: what .pfp_frame_tabs() reads from
# `frame`, before the per-batch exclusion. Two shapes, as there:
#   "status" -- an identity-level status (grant_id, recipient_uid, status, ein)
#               decides YES, and grant rows give funders and addresses by uid;
#   "grants" -- grant rows carry status and ein themselves.
.pfp_frame_prep <- function(frame) {
  if (!is.data.frame(frame) && !(is.list(frame) && !is.null(frame$grants)))
    stop("pf_refine_config(): `frame` must be a prior run with grant rows: a pf_link() result, ",
         "list(status, grants), or a grant-level data frame.", call. = FALSE)
  fg <- if (is.data.frame(frame)) frame else frame$grants
  st <- if (!is.data.frame(frame)) frame$status else NULL
  if (is.null(fg$key) && (is.null(fg$recip_street) || is.null(fg$recip_zip5)))
    stop("pf_refine_config(): `frame` grant rows need `recip_street` and `recip_zip5` ",
         "(a bare pf_run_batches() status frame does not carry the street).", call. = FALSE)
  akey <- if (!is.null(fg$recip_street)) pf_anchor_key(fg$recip_street, fg$recip_zip5)
          else rep(NA_character_, nrow(fg))
  fkey <- if (!is.null(fg$key)) as.character(fg$key) else akey
  fun <- .pfp_digits(.pf_col(fg, "EIN2"))
  if (!is.null(st) && all(c("grant_id", "recipient_uid", "status", "ein") %in% names(st)) &&
      !is.null(fg$recipient_uid)) {
    yes <- data.table(uid = as.character(st$recipient_uid), status = as.character(st$status),
                      ein = st$ein)[status == "YES" & .pfp_nz(ein), list(uid, ein = .pfp_digits(ein))]
    fid <- as.character(fg$recipient_uid)
    keep <- fid %in% yes$uid
    rows <- unique(as.data.table(list(uid = fid[keep], funder = fun[keep], key = fkey[keep], akey = akey[keep])))
    rows[yes, on = "uid", ein := i.ein]
    excl <- data.table(grant_id = as.character(st$grant_id), uid = as.character(st$recipient_uid))
    out <- list(mode = "status", rows = rows, excl = excl, n_yes = uniqueN(rows$uid))
  } else {
    if (is.null(fg$status) || is.null(fg$ein))
      stop("pf_refine_config(): `frame` grants need `status` and `ein`.", call. = FALSE)
    fid <- if (!is.null(fg$recipient_uid)) as.character(fg$recipient_uid) else
           if (!is.null(fg$recipient_id)) as.character(fg$recipient_id) else as.character(fg$grant_id)
    rid <- if (!is.null(fg$recipient_id)) as.character(fg$recipient_id) else fid
    ok <- as.character(fg$status) %in% "YES" & .pfp_nz(fg$ein)
    rows <- as.data.table(list(uid = fid[ok], rid = rid[ok], funder = fun[ok], key = fkey[ok],
                       akey = akey[ok], ein_row = .pfp_digits(fg$ein[ok])))
    out <- list(mode = "grants", rows = rows, excl = NULL, n_yes = uniqueN(rows$uid))
  }
  structure(c(out, list(exclude = character(0))), class = "pfp_frame")
}

# The frame's YES rows with the given identities (and the batch's, set in
# `exclude`) left out; columns uid, funder, key, akey, ein.
.pfp_frame_rows <- function(fp, ids) {
  ids <- unique(c(as.character(ids), fp$exclude))
  if (fp$mode == "status") {
    drop <- fp$excl$uid[fp$excl$grant_id %in% ids]
    fp$rows[!uid %in% drop]
  } else {
    r <- fp$rows[!rid %in% ids]
    yes <- unique(r[, list(uid, ein = ein_row)], by = "uid")
    fy <- unique(r[, list(uid, funder, key, akey)])
    fy[yes, on = "uid", ein := i.ein]
    fy
  }
}

# .pfp_frame_tabs() for a prepared frame.
.pfp_frame_tabs_pre <- function(fp, ids) {
  fy <- .pfp_frame_rows(fp, ids)
  list(funder_yes = fy[nzchar(funder), list(n_ids = uniqueN(uid)), by = c("funder", "ein")],
       grantee_prior = fy[nzchar(funder), list(n_funders = uniqueN(funder)), by = "ein"],
       addr_yes = fy[.pfp_nz(key), list(n_ids = uniqueN(uid)), by = c("key", "ein")])
}

# Address anchors for rule E1 from a prepared frame (package-rerun.R's).
.pfp_frame_anchors <- function(fp, ids) {
  fy <- .pfp_frame_rows(fp, ids)
  a <- unique(fy[!is.na(akey) & .pfp_nz(ein), list(key = akey, ein)])
  as.data.frame(a)
}

# Rerank, then promote, one batch's pf_match. The batch's identities are the
# rows of m$grants; `grant_rows` are every grant row of those identities
# (keyed by recipient_id), or NULL.
.pf_refine_batch <- function(m, refine, ref, grant_rows = NULL, dyads = NULL) {
  ids <- unique(as.character(m$grants$grant_id))
  fr <- refine$frame
  if (!is.null(fr)) fr$exclude <- ids
  if (isTRUE(refine$rerank) && length(refine$rerank_edits)) {
    anchors <- NULL; keys <- NULL
    if (isTRUE(refine$e1)) {
      anchors <- .pfp_frame_anchors(fr, ids)
      if (!is.null(grant_rows) && nrow(grant_rows)) {
        rid <- if (!is.null(grant_rows$recipient_id)) as.character(grant_rows$recipient_id)
               else as.character(grant_rows$grant_id)
        keys <- data.frame(id = rid, key = pf_anchor_key(grant_rows$recip_street, grant_rows$recip_zip5),
                           stringsAsFactors = FALSE)
        keys <- unique(keys[!is.na(keys$key), , drop = FALSE])
      }
    }
    m <- pf_rerank_maybe(m, anchors = anchors, orgtext_eins = refine$orgtext_eins, keys = keys,
                         edits = refine$rerank_edits)
  }
  if (!identical(refine$promote, "off")) {
    pr <- attr(m$result, "pairs")
    if (!is.null(pr) && nrow(pr) && any(as.character(m$result$tier) %in% "MAYBE")) {
      gr <- if (!is.null(grant_rows) && nrow(grant_rows)) grant_rows else NULL
      ctx <- pf_promote_context(m, ref, bmf = refine$bmf, orgtext = refine$orgtext,
                                affil = refine$affil, dyads = refine$dyads %||% dyads,
                                frame = fr, grants = gr, verbose = FALSE)
      m <- pf_promote_maybe(m, ctx, mode = refine$promote, threshold = refine$promote_threshold)
    }
  }
  m
}

# pf_status() builds a fixed set of columns; join the refinement trail back on,
# as .pf_attach_dyad_cols() does for the collapse.
.pf_refine_cols <- c("rerank", "rerank_from_ein", "promote_p", "promote_reason",
                     "promote_from_ein")

.pf_attach_refine_cols <- function(st, m) {
  res <- as.data.frame(m$result)
  i <- match(st$grant_id, res$.id)
  for (col in .pf_refine_cols) {
    na <- if (col == "promote_p") NA_real_ else NA_character_
    st[[col]] <- if (!is.null(res[[col]])) res[[col]][i] else rep(na, nrow(st))
  }
  st
}
