# =============================================================================
# pfmatch model lab, 00-foundation: shared evaluator
#
#   source("data-dev/model-lab/00-foundation/eval.R")
#   res <- pf_lab_evaluate(pred, label = "01-logit", variant = "ridge_all")
#
# pred : data.table/data.frame with columns grant_id, ein, p (OUT-OF-FOLD;
#        higher = more likely the recipient). Several rows per (grant_id, ein)
#        are collapsed to the max p. Groups with no rows are NO.
# label: the approach id written to RESULTS.csv `approach`.
# Ground truth comes from 00-foundation/groups.csv, never from `pred`.
#
# THE BASELINE IS DIFFERENT FROM npmatch'S. Every gold group is a cascade MAYBE
# (the round was drawn from the MAYBE tier), so the cascade auto-accepts nothing
# here: its recall_auto is 0 and its precision undefined. What a model can add:
#   * PROMOTE  some groups to YES (auto-accept) at high precision;
#   * RE-PICK  a lower-ranked candidate when it is the right one;
#   * REJECT   groups with no right candidate (NO_ORG_*, or the right EIN never
#              retrieved) to NO instead of review.
#
# Decision rule.
#   mode = "free":      pick = EIN with the highest p.
#                       YES if p1 >= t and p1 - p2 >= m; NO if p1 < t_reject;
#                       MAYBE otherwise.
#   mode = "keep_pick": the cascade's pick is kept; YES if p(cascade pick) >= t,
#                       NO if p(cascade pick) < t_reject. No re-picking: the
#                       conservative form a promotion rule would ship in.
#
# Definitions (per group):
#   linkable    verdict ORG_FOUND (an exempt org with an EIN received the grant)
#   recoverable linkable and the correct EIN is among the group's candidates
#   correct     the pick's EIN digits equal correct_ein
# Metrics:
#   recall_auto      YES & correct / linkable
#   precision        YES & correct / YES          (+ bootstrap CI by group)
#   wrong_yes        YES & !correct
#   top1_acc         pick correct / linkable      (ranking quality, no threshold)
#   reject_precision NO & !recoverable / NO       (a reject is safe when there was
#                                                  nothing in the list to find)
#   reject_loss      NO & recoverable             (right answers sent away)
#   specificity      non-linkable at NO / non-linkable
# Operating points (chosen on the evaluated sample; same for everyone, so
# slightly optimistic for all alike):
#   p95 / p90        max recall_auto s.t. precision >= 95 / 90 (no reject)
#   utility          max correct_yes - c_fp * wrong_yes (c_fp = 10; no reject)
#   reject95         max #NO s.t. reject_precision >= 95 (no accept)
# =============================================================================

suppressPackageStartupMessages(library(data.table))

pf_lab_root <- function() {
  d <- normalizePath(getwd(), winslash = "/")
  repeat {
    if (dir.exists(file.path(d, "data-dev/model-lab/00-foundation"))) return(d)
    p <- dirname(d); if (p == d) stop("cannot find data-dev/model-lab from ", getwd()); d <- p
  }
}
PF_LAB_DIR <- file.path(pf_lab_root(), "data-dev/model-lab")
PF_LAB_RESULTS_COLS <- c("approach", "variant", "mode", "sample", "operating_point",
  "t", "m", "t_reject", "n_groups", "n_yes", "n_no", "recall_auto", "precision",
  "precision_lo", "precision_hi", "wrong_yes", "top1_acc", "reject_precision",
  "reject_loss", "specificity", "n_features", "fit_seconds", "notes")
PF_LAB_C_FP <- 10

.pf_lab_digits <- function(x) gsub("[^0-9]", "", ifelse(is.na(x), "", x))

#' Group-level frame: ground truth + the cascade's decision (built by build.R).
pf_lab_groups <- function() {
  g <- fread(file.path(PF_LAB_DIR, "00-foundation/groups.csv"),
             colClasses = list(character = c("grant_id", "correct_ein", "rule_pick")))
  g[, linkable := as.logical(linkable)]
  g[, recoverable := as.logical(recoverable)]
  g[, gt_d := .pf_lab_digits(correct_ein)]
  g[, rule_pick_d := .pf_lab_digits(rule_pick)]
  g[]
}

#' Collapse predictions to one row per (grant_id, EIN): the max p.
pf_lab_ein_max <- function(pred) {
  pred <- as.data.table(pred)[, .(grant_id = as.character(grant_id),
                                  ein = as.character(ein), p = as.numeric(p))]
  pred[, ein_d := .pf_lab_digits(ein)]
  pred[, .(p = max(p)), by = .(grant_id, ein_d)]
}

.pf_lab_metrics <- function(tier, correct, link, recov) {
  yes <- tier == "YES"; no <- tier == "NO"
  c(n_groups = length(tier), n_yes = sum(yes), n_no = sum(no),
    recall_auto = 100 * sum(yes & correct) / max(1, sum(link)),
    precision = if (sum(yes)) 100 * sum(yes & correct) / sum(yes) else NA_real_,
    wrong_yes = sum(yes & !correct),
    reject_precision = if (sum(no)) 100 * sum(no & !recov) / sum(no) else NA_real_,
    reject_loss = sum(no & recov),
    specificity = if (sum(!link)) 100 * sum(!link & no) / sum(!link) else NA_real_)
}

.pf_lab_boot <- function(yes, correct, B, seed) {
  set.seed(seed)
  n <- length(yes); yc <- yes & correct
  pr <- vapply(seq_len(B), function(b) {
    i <- sample.int(n, n, replace = TRUE); 100 * sum(yc[i]) / max(1, sum(yes[i])) }, 0)
  c(lo = unname(quantile(pr, .025)), hi = unname(quantile(pr, .975)))
}

# per-group frame of p1/p2/pick and p of the cascade's pick
.pf_lab_frame <- function(pred, g) {
  pe <- pf_lab_ein_max(pred)[grant_id %in% g$grant_id]
  setorder(pe, grant_id, -p)
  top <- pe[, .(pick_d = ein_d[1], p1 = p[1], p2 = if (.N > 1) p[2] else 0), by = grant_id]
  f <- merge(g, top, by = "grant_id", all.x = TRUE)
  f[pe, on = .(grant_id, rule_pick_d = ein_d), p_rule := i.p]
  f[, has := !is.na(p1)]
  f[, margin := fifelse(has, p1 - p2, 0)]
  f[]
}

.pf_lab_tiers <- function(s, mode, t, m, tr) {
  if (mode == "free") {
    pick <- fifelse(s$has, s$pick_d, "")
    sc <- fifelse(s$has, s$p1, -Inf)
    yes <- sc >= t & s$margin >= m
  } else {
    pick <- s$rule_pick_d
    sc <- fifelse(is.na(s$p_rule), -Inf, s$p_rule)
    yes <- sc >= t
  }
  tier <- fifelse(yes, "YES", fifelse(sc < tr, "NO", "MAYBE"))
  correct <- s$linkable & nzchar(pick) & pick == s$gt_d
  list(tier = tier, correct = correct, pick = pick)
}

#' Evaluate out-of-fold predictions; append rows to RESULTS.csv.
#'
#' @param samples "all" plus any values of groups.csv `sample` (e.g. "stage1").
#' @param m_grid margins to sweep in free mode (default 0, 0.05, 0.1, 0.2).
pf_lab_evaluate <- function(pred, label, variant, mode = c("free", "keep_pick"),
                            samples = c("all", "stage1"),
                            ops = c("p95", "p90", "utility", "reject95"),
                            m_grid = c(0, 0.05, 0.1, 0.2), c_fp = PF_LAB_C_FP,
                            n_features = NA, fit_seconds = NA, notes = "",
                            B = 500, seed = 20261213, write = TRUE) {
  mode <- match.arg(mode)
  if (missing(label) || missing(variant)) stop("label (approach id) and variant are required")
  g <- pf_lab_groups()
  f <- .pf_lab_frame(pred, g)
  out <- list(); grids <- list()
  for (smp in samples) {
    s <- if (smp == "all") f else f[sample == smp]
    if (!nrow(s)) next
    sc <- if (mode == "free") s$p1 else s$p_rule
    tg <- sort(unique(c(sc[!is.na(sc)], Inf)))
    mg <- if (mode == "free") m_grid else 0
    G <- rbindlist(lapply(mg, function(m) rbindlist(lapply(tg, function(t) {
      z <- .pf_lab_tiers(s, mode, t, m, -Inf)
      as.list(c(t = t, m = m, .pf_lab_metrics(z$tier, z$correct, s$linkable, s$recoverable)))
    }))))
    G[, util := (n_yes - wrong_yes) - c_fp * wrong_yes]
    R <- rbindlist(lapply(tg, function(tr) {
      z <- .pf_lab_tiers(s, mode, Inf, 0, tr)
      as.list(c(t_reject = tr, .pf_lab_metrics(z$tier, z$correct, s$linkable, s$recoverable)))
    }))
    grids[[smp]] <- cbind(sample = smp, G)
    z0 <- .pf_lab_tiers(s, mode, Inf, 0, -Inf)
    top1 <- 100 * sum(z0$correct) / max(1, sum(s$linkable))
    for (op in ops) {
      t <- Inf; m <- 0; tr <- -Inf; note <- ""
      if (op %in% c("p95", "p90")) {
        lev <- if (op == "p95") 95 else 90
        c1 <- G[!is.na(precision) & precision >= lev - 1e-9]
        if (!nrow(c1)) note <- sprintf("precision %d not reached at any threshold", lev)
        else { setorder(c1, -recall_auto, wrong_yes, -t); t <- c1$t[1]; m <- c1$m[1] }
      } else if (op == "utility") {
        c1 <- copy(G); setorder(c1, -util, wrong_yes, -t)
        if (c1$util[1] > 0) { t <- c1$t[1]; m <- c1$m[1] } else note <- "no threshold with positive utility"
      } else if (op == "reject95") {
        c1 <- R[!is.na(reject_precision) & reject_precision >= 95 - 1e-9]
        if (!nrow(c1)) note <- "reject precision 95 not reached"
        else { setorder(c1, -n_no, -t_reject); tr <- c1$t_reject[1] }
      }
      z <- .pf_lab_tiers(s, mode, t, m, tr)
      mt <- .pf_lab_metrics(z$tier, z$correct, s$linkable, s$recoverable)
      bt <- .pf_lab_boot(z$tier == "YES", z$correct, B, seed)
      nt <- paste(c(if (nzchar(notes)) notes,
                    sprintf("linkable=%d recoverable=%d", sum(s$linkable), sum(s$recoverable)),
                    if (mt[["n_yes"]] > 0) sprintf("beta95_upper_error=%.1f%%",
                      100 * qbeta(.95, mt[["wrong_yes"]] + 1, mt[["n_yes"]] - mt[["wrong_yes"]] + 1)),
                    if (nzchar(note)) note), collapse = "; ")
      out[[length(out) + 1]] <- data.table(
        approach = label, variant = variant, mode = mode, sample = smp, operating_point = op,
        t = signif(t, 6), m = m, t_reject = signif(tr, 6),
        n_groups = as.integer(mt[["n_groups"]]), n_yes = as.integer(mt[["n_yes"]]),
        n_no = as.integer(mt[["n_no"]]), recall_auto = round(mt[["recall_auto"]], 2),
        precision = round(mt[["precision"]], 2),
        precision_lo = if (mt[["n_yes"]] > 0) round(bt[["lo"]], 2) else NA_real_,
        precision_hi = if (mt[["n_yes"]] > 0) round(bt[["hi"]], 2) else NA_real_,
        wrong_yes = as.integer(mt[["wrong_yes"]]), top1_acc = round(top1, 2),
        reject_precision = round(mt[["reject_precision"]], 2),
        reject_loss = as.integer(mt[["reject_loss"]]), specificity = round(mt[["specificity"]], 2),
        n_features = n_features, fit_seconds = fit_seconds, notes = nt)
    }
  }
  res <- rbindlist(out)
  setcolorder(res, PF_LAB_RESULTS_COLS)
  if (write) pf_lab_append(res)
  attr(res, "grid") <- rbindlist(grids)
  invisible(res)
}

#' Per-group decisions at one operating point, for reading cases.
pf_lab_decisions <- function(pred, mode = "free", t = Inf, m = 0, t_reject = -Inf) {
  g <- pf_lab_groups(); f <- .pf_lab_frame(pred, g)
  z <- .pf_lab_tiers(f, mode, t, m, t_reject)
  f[, `:=`(tier = z$tier, pick = z$pick, correct = z$correct)]
  f[]
}

#' Append rows (RESULTS schema) to data-dev/model-lab/RESULTS.csv.
pf_lab_append <- function(rows) {
  path <- file.path(PF_LAB_DIR, "RESULTS.csv")
  rows <- as.data.table(rows)[, PF_LAB_RESULTS_COLS, with = FALSE]
  fwrite(rows, path, append = file.exists(path))
  invisible(path)
}

#' The cascade baselines as RESULTS rows.
#'   frozen_baseline : the TRI-V2 run as drawn -- every group a MAYBE
#'   cascade_current : the current pipeline replayed (01-match.R): its own
#'                     YES / MAYBE / NO tiers and picks
pf_lab_baseline_rows <- function(samples = c("all", "stage1"), B = 500, seed = 20261213) {
  g <- pf_lab_groups()
  rbindlist(lapply(samples, function(smp) {
    s <- if (smp == "all") g else g[sample == smp]
    rbindlist(lapply(c("frozen_baseline", "cascade_current"), function(v) {
      if (v == "frozen_baseline") { tier <- s$frozen_tier; pick <- .pf_lab_digits(s$frozen_pick) }
      else { tier <- s$rule_tier; pick <- s$rule_pick_d }
      correct <- s$linkable & nzchar(pick) & pick == s$gt_d
      mt <- .pf_lab_metrics(tier, correct, s$linkable, s$recoverable)
      bt <- .pf_lab_boot(tier == "YES", correct, B, seed)
      data.table(approach = "00-foundation", variant = v, mode = "rule",
        sample = smp, operating_point = "rule", t = NA_real_, m = NA_real_, t_reject = NA_real_,
        n_groups = nrow(s), n_yes = as.integer(mt[["n_yes"]]), n_no = as.integer(mt[["n_no"]]),
        recall_auto = round(mt[["recall_auto"]], 2), precision = round(mt[["precision"]], 2),
        precision_lo = if (mt[["n_yes"]] > 0) round(bt[["lo"]], 2) else NA_real_,
        precision_hi = if (mt[["n_yes"]] > 0) round(bt[["hi"]], 2) else NA_real_,
        wrong_yes = as.integer(mt[["wrong_yes"]]),
        top1_acc = round(100 * sum(correct) / max(1, sum(s$linkable)), 2),
        reject_precision = round(mt[["reject_precision"]], 2), reject_loss = as.integer(mt[["reject_loss"]]),
        specificity = round(mt[["specificity"]], 2), n_features = NA, fit_seconds = NA,
        notes = sprintf("pick right %d of %d groups (%d linkable, %d recoverable)%s",
                        sum(correct), nrow(s), sum(s$linkable), sum(s$recoverable),
                        if (mt[["n_yes"]] > 0) sprintf("; beta95_upper_error=%.1f%%",
                          100 * qbeta(.95, mt[["wrong_yes"]] + 1, mt[["n_yes"]] - mt[["wrong_yes"]] + 1)) else ""))
    }))
  }))
}
