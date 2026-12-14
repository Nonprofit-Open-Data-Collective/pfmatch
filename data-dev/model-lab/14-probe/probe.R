# 14-probe/probe.R -- retrospective test of the node probe (dev/GENOMIC-CASCADE.md sections 6c, 9b).
#
# PRE-REGISTERED (written before any result was seen):
#   probe  = floor (parent's scores on the node) vs ceiling (generic ensemble: xgboost depth 4 / 200 rounds,
#            ranger 300 trees, xgboost gblinear on standardised X; probabilities averaged; no tuning),
#            out of fold on the node's own groups.
#   signal    : xgb-member score beats the 95th percentile of 20 label shuffles (within group for picks).
#   headroom  : vol95(ceiling) - vol95(floor), share of node groups, with a 300-draw group bootstrap;
#               "large" if the 90% interval excludes 0 and the point gain >= 3 points.
#   rising    : xgb-member gain per doubling of training groups (50% -> 100%) >= 1.5 points (top-1 or AUC).
#   reachable : the ceiling certifies some volume at a 95% one-sided Clopper-Pearson lower bound >= 0.95.
#   call      : no signal -> STOP; unreachable & rising -> BUY LABELS; unreachable & flat -> NEW INFORMATION;
#               large headroom -> SEARCH (+labels if rising); else -> STOP SPLITTING.
#   disagreement flag: errors on which every member AND the floor agree; >= 50% of the ceiling's errors
#               -> "read for new information". A STOP or STOP SPLITTING call with the flag counts as NEW INFORMATION.
#   hindsight : M1 SEARCH; M2 BUY LABELS or NEW INFORMATION; M3 NEW INFORMATION; M4 BUY LABELS; M5 STOP (SPLITTING).
#   pass      : the call matches hindsight on >= 4 of 5.
suppressPackageStartupMessages({library(data.table); library(xgboost); library(ranger)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(4); options(width = 200)
L <- "data-dev/model-lab"; OUT <- file.path(L, "14-probe"); NTH <- 4
LOG <- file.path(OUT, "PROBE.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
source(file.path(L, "08-round3/truncation.R"))
t_all <- Sys.time()

dict <- fread(file.path(L, "00-foundation/features.csv"))
CONST <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign", "g_has_street", "geo_zip9", "veto_forprofit", "veto_roman")
RULE_J <- c("q_rule_rank", "q_rule_gap_top", "q_rule_margin", "q_top_score", "q_n_close")
feat_non <- function(dt) { b <- dict[!grepl("^not built", source) & !grepl("[*]", feature) & feature %in% names(dt) & !feature %in% CONST]
  setdiff(b$feature, c(b[family == "N", feature], RULE_J)) }

design <- function(dt, feats) {
  cols <- list()
  for (f in feats) { v <- dt[[f]]
    if (is.factor(v) || is.character(v)) { v <- factor(v); lv <- levels(v); if (length(lv) < 2) next
      for (l in lv) cols[[paste0(f, ".", l)]] <- as.numeric(v == l) }
    else cols[[f]] <- as.numeric(v) }
  X <- do.call(cbind, cols); X[, apply(X, 2, function(z) length(unique(z[!is.na(z)])) > 1), drop = FALSE]
}
fit_members <- function(X, y, tr, which = c("xgb", "rf", "lin"), te = !tr) {
  out <- list()
  if ("xgb" %in% which) { set.seed(1)
    b <- xgb.train(list(objective = "binary:logistic", max_depth = 4, eta = 0.1, subsample = 0.8, colsample_bytree = 0.8, nthread = NTH),
                   xgb.DMatrix(X[tr, , drop = FALSE], label = y[tr]), 200, verbose = 0)
    out$xgb <- predict(b, xgb.DMatrix(X[te, , drop = FALSE])) }
  if ("rf" %in% which) { Xr <- X; Xr[is.na(Xr)] <- -999
    r <- ranger(x = Xr[tr, , drop = FALSE], y = factor(y[tr], levels = 0:1), num.trees = 300, probability = TRUE, num.threads = NTH, seed = 1)
    out$rf <- predict(r, Xr[te, , drop = FALSE])$predictions[, "1"] }
  if ("lin" %in% which) { mu <- colMeans(X[tr, , drop = FALSE], na.rm = TRUE); s <- apply(X[tr, , drop = FALSE], 2, sd, na.rm = TRUE); s[!is.finite(s) | s == 0] <- 1
    Z <- sweep(sweep(X, 2, mu), 2, s, "/"); Z[is.na(Z)] <- 0
    b <- xgb.train(list(booster = "gblinear", objective = "binary:logistic", lambda = 1, alpha = 0, nthread = NTH),
                   xgb.DMatrix(Z[tr, , drop = FALSE], label = y[tr]), 100, verbose = 0)
    out$lin <- predict(b, xgb.DMatrix(Z[te, , drop = FALSE])) }
  out
}
oof <- function(X, y, fold, which = c("xgb", "rf", "lin"), keep = NULL) {  # keep: training-row mask (learning curve)
  P <- matrix(NA_real_, length(y), length(which), dimnames = list(NULL, which))
  for (k in sort(unique(fold))) { tr <- fold != k; if (!is.null(keep)) tr <- tr & keep
    if (length(unique(y[tr])) < 2) next
    m <- fit_members(X, y, tr, which, te = fold == k); for (w in which) P[fold == k, w] <- m[[w]] }
  P
}
# group summary of a pick task: top candidate per group, is it right
top_of <- function(g, p, lab) { d <- data.table(g, p, lab)[order(g, -p)]; d[, .(top_p = p[1], right = lab[1]), by = g] }
vol <- function(score, right, lb = FALSE) {        # share of groups accepted at precision >= 95%
  o <- order(-score); r <- right[o]; x <- cumsum(r); k <- seq_along(r)
  ok <- if (lb) qbeta(0.05, x, k - x + 1) >= 0.95 else x / k >= 0.95
  if (!any(ok)) 0 else max(k[ok]) / length(r)
}
auc <- function(s, y) { r <- rank(s); n1 <- sum(y == 1); n0 <- sum(y == 0); (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0) }

# ---- the probe ----
probe <- function(id, task, D, feats_ceiling, floor, hind) {
  t0 <- Sys.time(); X <- design(D$x, feats_ceiling); y <- D$y; fold <- D$fold; g <- D$g
  say("\n==== %s (%s): %d rows, %d groups, %d columns ====", id, task, nrow(X), uniqueN(g), ncol(X))
  P <- oof(X, y, fold); ens <- rowMeans(P)
  if (task == "pick") {
    TOPm <- lapply(c(list(ens = ens), as.list(as.data.table(P))), function(p) top_of(g, p, y))
    FL <- merge(TOPm$ens[, .(g)], floor, by = "g", sort = TRUE); CE <- TOPm$ens
    stopifnot(identical(FL$g, CE$g))
    rec <- D$rec$rec[match(CE$g, D$rec$g)] %in% TRUE
    metr <- function(T) c(top1 = mean(T$right[rec]), vol95 = vol(T$top_p, T$right), volLB = vol(T$top_p, T$right, TRUE))
    mf <- metr(FL); mc <- metr(CE)
    sig_real <- mean(TOPm$xgb$right[rec])
    nulls <- replicate(20, { yy <- ave(y, g, FUN = function(v) v[sample.int(length(v))])
      Pn <- oof(X, yy, fold, "xgb"); T <- top_of(g, Pn[, 1], yy); mean(T$right[rec]) })
    lc <- sapply(c(0.5, 1), function(f) { set.seed(7); keepg <- sample(unique(g), round(f * uniqueN(g)))
      T <- top_of(g, oof(X, y, fold, "xgb", g %in% keepg)[, 1], y); mean(T$right[rec]) })
    B <- replicate(300, { i <- sample(nrow(CE), replace = TRUE); vol(CE$top_p[i], CE$right[i]) - vol(FL$top_p[i], FL$right[i]) })
    wrongC <- CE$right == 0 & (rec | CE$top_p > 0.5)
    allw <- Reduce(`&`, lapply(TOPm[-1], function(T) T$right == 0)) & FL$right == 0 & wrongC
    say("floor   : top-1 %.3f  vol95 %.3f  volLB %.3f", mf["top1"], mf["vol95"], mf["volLB"])
    say("ceiling : top-1 %.3f  vol95 %.3f  volLB %.3f   (members top-1: %s)", mc["top1"], mc["vol95"], mc["volLB"],
        paste(sprintf("%s %.3f", names(TOPm)[-1], sapply(TOPm[-1], function(T) mean(T$right[rec]))), collapse = ", "))
    head_pt <- mc["vol95"] - mf["vol95"]; reach <- mc["volLB"] > 0; metric <- "top-1"
  } else {
    G <- data.table(g, y)
    mf <- c(auc = auc(floor, y), vol95 = vol(floor, y), volLB = vol(floor, y, TRUE))
    mc <- c(auc = auc(ens, y), vol95 = vol(ens, y), volLB = vol(ens, y, TRUE))
    sig_real <- auc(P[, "xgb"], y)
    nulls <- replicate(20, { yy <- sample(y); auc(oof(X, yy, fold, "xgb")[, 1], yy) })
    lc <- sapply(c(0.5, 1), function(f) { set.seed(7); kp <- seq_along(y) %in% sample(length(y), round(f * length(y)))
      auc(oof(X, y, fold, "xgb", kp)[, 1], y) })
    B <- replicate(300, { i <- sample(length(y), replace = TRUE); vol(ens[i], y[i]) - vol(floor[i], y[i]) })
    wrongC <- (ens > 0.5) != (y == 1)
    allw <- wrongC & apply(P > 0.5, 1, function(r) length(unique(r)) == 1) & ((floor > 0.5) == (ens > 0.5))
    say("floor   : AUC %.3f  vol95 %.3f  volLB %.3f", mf["auc"], mf["vol95"], mf["volLB"])
    say("ceiling : AUC %.3f  vol95 %.3f  volLB %.3f   (members AUC: %s)", mc["auc"], mc["vol95"], mc["volLB"],
        paste(sprintf("%s %.3f", colnames(P), apply(P, 2, auc, y = y)), collapse = ", "))
    head_pt <- mc["vol95"] - mf["vol95"]; reach <- mc["volLB"] > 0; metric <- "AUC"
  }
  ci <- quantile(B, c(0.05, 0.95)); signal <- sig_real > quantile(nulls, 0.95)
  rising <- (lc[2] - lc[1]) >= 0.015; large <- ci[1] > 0 && head_pt >= 0.03
  flag <- sum(allw) >= 0.5 * max(1, sum(wrongC))
  call <- if (!signal) "STOP" else if (!reach && rising) "BUY LABELS" else if (!reach) "NEW INFORMATION" else
          if (large) (if (rising) "SEARCH (+labels)" else "SEARCH") else "STOP SPLITTING"
  call_f <- if (flag && call %in% c("STOP", "STOP SPLITTING")) "NEW INFORMATION" else call
  say("signal  : %s %.3f vs shuffled 95th pct %.3f (max %.3f)", metric, sig_real, quantile(nulls, 0.95), max(nulls))
  say("headroom: vol95 %+.3f, 90%% interval [%+.3f, %+.3f] -> %s", head_pt, ci[1], ci[2], if (large) "large" else "small")
  say("curve   : %s at 50%% of groups %.3f, at 100%% %.3f -> gain per doubling %+.3f (%s)", metric, lc[1], lc[2], lc[2] - lc[1], if (rising) "rising" else "flat")
  say("reach   : ceiling certifies %.3f of groups at lower bound >= 0.95; n groups %d (best possible bound with all right: %.3f)",
      mc["volLB"], uniqueN(g), 0.05^(1 / uniqueN(g)))
  say("disagree: %d of %d ceiling errors are shared by every member and the floor (%s)", sum(allw), sum(wrongC), if (flag) "FLAG: read" else "no flag")
  say("CALL    : %s%s   | hindsight: %s   | %.1f min", call, if (call_f != call) sprintf(" -> with flag: %s", call_f) else "", hind,
      as.numeric(difftime(Sys.time(), t0, units = "mins")))
  ids <- if (task == "pick") CE$g[allw] else g[allw]
  data.table(moment = id, call = call, call_flag = call_f, hindsight = hind, signal, head = head_pt, lo = ci[1], hi = ci[2], rising,
             gain_doubling = lc[2] - lc[1], reach, n_groups = uniqueN(g), shared_errors = sum(allw), errors = sum(wrongC),
             shared_ids = paste(head(ids, 12), collapse = " "))
}

R <- list()
## ---- M1: accept node, round 1 (gold only, round-1 labels); floor = the cascade's rule score ----
c1 <- readRDS(file.path(L, "00-foundation/candidates.rds")); setDT(c1)
c1 <- merge(c1, fread(file.path(L, "00-foundation/folds.csv")), by = "grant_id")
g1 <- fread(file.path(L, "00-foundation/groups.csv"))
fl1 <- c1[, .(g = grant_id, p = fifelse(veto == 1L, 0, rule_score), lab = label)][order(g, -p)][, .(top_p = p[1], right = lab[1]), by = g]
R$M1 <- probe("M1 accept node, round 1", "pick",
  list(x = c1, y = c1$label, fold = c1$fold, g = c1$grant_id, rec = g1[, .(g = grant_id, rec = recoverable)]),
  feat_non(c1), fl1, "SEARCH")

## ---- M2: reject side at rounds 2-3 (gold + holdout 1, round-3 labels); group level ----
o3 <- readRDS(file.path(L, "08-round3/oof3.rds"))$noN_trunc$G
GF <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown", grep("^d_", names(o3), value = TRUE))
R$M2 <- probe("M2 reject side, rounds 2-3", "binary",
  list(x = o3, y = as.integer(!o3$recoverable), fold = o3$fold, g = o3$grant_id),
  GF, 1 - o3$top_p, "BUY LABELS or NEW INFORMATION")

## ---- M3 / M4: public bodies before and after the convention; floor = the parent head's OOF top pick ----
pub_node <- function(tr, G) {
  pb <- tr[, .(pub = max(d_public_school + d_public_univ + d_library + d_gov_agency + d_public_body) > 0), by = grant_id][pub == TRUE, grant_id]
  x <- tr[grant_id %in% pb]; if (!all(TRUNC_FEATS %in% names(x))) x <- merge(x, pf_trunc_features(x), by = c("grant_id", "ein_d"), all.x = TRUE, suffixes = c("", ".t"))
  list(x = x, ids = pb, floor = G[grant_id %in% pb, .(g = grant_id, top_p, right = top_label)],
       rec = G[grant_id %in% pb, .(g = grant_id, rec = recoverable)])
}
t3 <- readRDS(file.path(L, "08-round3/train3.rds")); setDT(t3)
nd3 <- pub_node(t3, o3)
FE3 <- unique(c(feat_non(t3), intersect(TRUNC_FEATS, names(nd3$x)), grep("^d_", names(t3), value = TRUE)))
R$M3 <- probe("M3 public bodies, before the convention", "pick",
  list(x = nd3$x, y = nd3$x$label, fold = nd3$x$fold, g = nd3$x$grant_id, rec = nd3$rec), FE3, nd3$floor, "NEW INFORMATION")
rm(t3); invisible(gc())
t4 <- readRDS(file.path(L, "10-round4/train4.rds")); setDT(t4); o4 <- readRDS(file.path(L, "10-round4/oof4.rds"))$noN_trunc$G
nd4 <- pub_node(t4, o4)
R$M4 <- probe("M4 public bodies, after relabelling", "pick",
  list(x = nd4$x, y = nd4$x$label, fold = nd4$x$fold, g = nd4$x$grant_id, rec = nd4$rec), FE3, nd4$floor, "BUY LABELS")
rm(t4); invisible(gc())

## ---- M5: detectors as pair features (gold, round 2); floor = the same generic ensemble without them ----
c5 <- readRDS(file.path(L, "05-detectors/candidates_r2.rds")); setDT(c5)
c5 <- merge(c5, fread(file.path(L, "00-foundation/folds.csv")), by = "grant_id")
F5 <- feat_non(c5); D5 <- setdiff(grep("^d_", names(c5), value = TRUE), F5)
P0 <- rowMeans(oof(design(c5, F5), c5$label, c5$fold))
fl5 <- top_of(c5$grant_id, P0, c5$label)
R$M5 <- probe("M5 detectors inside the pair model", "pick",
  list(x = c5, y = c5$label, fold = c5$fold, g = c5$grant_id, rec = g1[, .(g = grant_id, rec = recoverable)]),
  c(F5, D5), fl5, "STOP SPLITTING")

RR <- rbindlist(R)
match_h <- function(call, h) any(vapply(strsplit(h, " or ")[[1]], function(x) startsWith(call, x) || (x == "STOP SPLITTING" && call == "STOP"), TRUE))
RR[, right_call := mapply(match_h, call_flag, hindsight)]
say("\n==== SUMMARY ====\n%s", paste(capture.output(print(RR[, .(moment, call, call_flag, hindsight, right_call, head = round(head, 3),
    gain_doubling = round(gain_doubling, 3), reach, n_groups, shared = sprintf("%d/%d", shared_errors, errors))])), collapse = "\n"))
say("matches hindsight: %d of %d (pre-registered pass: >= 4)   total %.1f min", sum(RR$right_call), nrow(RR),
    as.numeric(difftime(Sys.time(), t_all, units = "mins")))
fwrite(RR, file.path(OUT, "PROBE.csv"))
