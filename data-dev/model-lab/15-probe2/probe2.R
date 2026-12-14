# 15-probe2/probe2.R -- second test of the node probe: the revised probe on twelve planted moments.
# Pre-registered in dev/GENOMIC-CASCADE.md section 9c (written before this script ran).
# Usage: Rscript probe2.R 1,2,3   (moment ids; each moment writes m<id>.rds and appends to its log)
#
# Per moment: (1) the probe, which sees only the visible features and the probe sample's labels, makes its call;
# (2) the oracle, which may also use the hidden features (W) and the label reserve, measures each lever.
suppressPackageStartupMessages({library(data.table); library(xgboost); library(ranger)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); options(width = 200)
L <- "data-dev/model-lab"; OUT <- file.path(L, "15-probe2"); NTH <- as.integer(Sys.getenv("NTH", "6")); setDTthreads(NTH)
IDS <- as.integer(strsplit(commandArgs(TRUE)[1], ",")[[1]])
LOG <- file.path(OUT, sprintf("log-%s.txt", paste(IDS, collapse = "-"))); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
source(file.path(L, "08-round3/truncation.R"))

# ---- data: round-4 frame ----
tr <- readRDS(file.path(L, "10-round4/train4.rds")); setDT(tr); setorder(tr, grant_id, -rule_score)
gg <- fread(file.path(L, "10-round4/groups4.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
GT <- copy(readRDS(file.path(L, "10-round4/oof4.rds"))$noN_trunc$G); setorder(GT, grant_id)
dict <- fread(file.path(L, "00-foundation/features.csv"))
CONST <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign", "g_has_street", "geo_zip9", "veto_forprofit", "veto_roman")
RULE_J <- c("q_rule_rank", "q_rule_gap_top", "q_rule_margin", "q_top_score", "q_n_close")
built <- dict[!grepl("^not built", source) & !grepl("[*]", feature) & feature %in% names(tr) & !feature %in% CONST]
FEAT_NON <- setdiff(built$feature, c(built[family == "N", feature], RULE_J))
F0 <- unique(c(FEAT_NON, TRUNC_FEATS))
fam <- function(...) intersect(built[family %in% c(...), feature], F0)
ARM <- intersect(c("arm_state", "arm_core_eq", "q_core_twin", "q_core_arm_mix", "sib_added", "dy_in_q", "dy_subst_in_q", "af_link_in_q"), F0)
CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ", "d_library",
          "d_gov_agency", "d_public_body", "d_church", "d_pta_state", "d_team_no_booster", "d_private_school",
          "d_support_word", "d_n_hi90", "d_best_cmp")

# ---- split: probe sample S / reserve R (half within each fold); S2 = half of S (moment 4) ----
G0 <- unique(tr[, .(grant_id, fold)]); setorder(G0, grant_id)
set.seed(20261215); G0[, u := runif(.N)]
G0[, S := frank(u, ties.method = "first") <= ceiling(.N / 2), by = fold]
G0[, S2 := S & frank(fifelse(S, u, Inf), ties.method = "first") <= ceiling(sum(S) / 2), by = fold]
gS <- G0[S == TRUE, grant_id]; gR <- G0[S == FALSE, grant_id]; gS2 <- G0[S2 == TRUE, grant_id]; gS2r <- setdiff(gS, gS2)
REC <- setNames(gg$recoverable, gg$grant_id)

# ---- design matrix over all base features (one-hot factors), with a column -> feature map ----
design <- function(dt, feats) {
  cols <- list(); src <- character()
  for (f in feats) { v <- dt[[f]]
    if (is.factor(v) || is.character(v)) { v <- factor(v); lv <- levels(v); if (length(lv) < 2) next
      for (l in lv) { cols[[paste0(f, ".", l)]] <- as.numeric(v == l); src <- c(src, f) } }
    else { cols[[f]] <- as.numeric(v); src <- c(src, f) } }
  X <- do.call(cbind, cols); keep <- apply(X, 2, function(z) length(unique(z[!is.na(z)])) > 1)
  structure(X[, keep, drop = FALSE], src = src[keep])
}
XA <- design(tr, F0); SRC <- attr(XA, "src")
cols_of <- function(feats) which(SRC %in% feats)
Y <- tr$label; GRP <- tr$grant_id; FOLD <- tr$fold

# ---- models ----
PRM <- list(objective = "binary:logistic", eval_metric = "logloss", tree_method = "hist", subsample = 0.8,
            colsample_bytree = 0.5, lambda = 1, nthread = NTH, max_depth = 4L, eta = 0.05, min_child_weight = 5)
xgbfit <- function(prm, nr, X, y, tr, te, grp = NULL) { set.seed(1)
  d <- xgb.DMatrix(X[tr, , drop = FALSE], label = y[tr]); if (!is.null(grp)) setinfo(d, "group", rle(grp[tr])$lengths)
  predict(xgb.train(prm, d, nr, verbose = 0), xgb.DMatrix(X[te, , drop = FALSE])) }
ridge_fit <- function(X, y, tr, te, lam = 2) {
  mu <- colMeans(X[tr, , drop = FALSE]); sd <- apply(X[tr, , drop = FALSE], 2, sd); sd[!is.finite(sd) | sd == 0] <- 1
  Z <- function(i) cbind(1, sweep(sweep(X[i, , drop = FALSE], 2, mu), 2, sd, "/")); Zt <- Z(tr); yt <- y[tr]
  b <- rep(0, ncol(Zt)); P <- diag(c(0, rep(lam, ncol(Zt) - 1)))
  for (i in 1:50) { pr <- plogis(drop(Zt %*% b)); W <- pr * (1 - pr)
    bn <- drop(solve(crossprod(Zt, Zt * W) + P, crossprod(Zt, W * drop(Zt %*% b) + yt - pr))); if (max(abs(bn - b)) < 1e-8) { b <- bn; break }; b <- bn }
  plogis(drop(Z(te) %*% b))
}
MODELS <- list(
  lab  = function(X, y, tr, te, grp) xgbfit(PRM, 350, X, y, tr, te),
  deep = function(X, y, tr, te, grp) xgbfit(modifyList(PRM, list(max_depth = 6L)), 600, X, y, tr, te),
  xgbp = function(X, y, tr, te, grp) xgbfit(list(objective = "binary:logistic", max_depth = 4, eta = 0.1, subsample = 0.8,
                                                  colsample_bytree = 0.8, nthread = NTH), 200, X, y, tr, te),
  rank = function(X, y, tr, te, grp) xgbfit(modifyList(PRM, list(objective = "rank:pairwise", eval_metric = NULL)), 350, X, y, tr, te, grp),
  rf   = function(X, y, tr, te, grp, nt = 500) { Xr <- X; Xr[is.na(Xr)] <- -999
    r <- ranger(x = Xr[tr, , drop = FALSE], y = factor(y[tr], levels = 0:1), num.trees = nt, probability = TRUE, num.threads = NTH, seed = 1)
    predict(r, Xr[te, , drop = FALSE])$predictions[, "1"] },
  rf300 = function(X, y, tr, te, grp) MODELS$rf(X, y, tr, te, grp, 300),
  lin  = function(X, y, tr, te, grp) {
    mu <- colMeans(X[tr, , drop = FALSE], na.rm = TRUE); s <- apply(X[tr, , drop = FALSE], 2, sd, na.rm = TRUE); s[!is.finite(s) | s == 0] <- 1
    Z <- sweep(sweep(X, 2, mu), 2, s, "/"); Z[is.na(Z)] <- 0
    xgbfit(list(booster = "gblinear", objective = "binary:logistic", lambda = 1, alpha = 0, nthread = NTH), 100, Z, y, tr, te) },
  ridge = function(X, y, tr, te, grp) ridge_fit(X, y, tr, te))
# out of fold: train on (train & fold != k) | reserve, predict eval & fold == k
oof <- function(m, X, y, grp, fold, train, eval, reserve = rep(FALSE, length(y))) {
  p <- rep(NA_real_, length(y))
  for (k in sort(unique(fold[eval]))) { trn <- (train & fold != k) | reserve; te <- eval & fold == k
    if (!any(te) || length(unique(y[trn])) < 2) next
    p[te] <- MODELS[[m]](X, y, trn, te, grp) }
  p
}
ENS <- c("xgbp", "rf300", "lin")

# ---- metrics ----
top_of <- function(g, p, lab) { d <- data.table(g, p, lab)[order(g, -p)]; d[, .(top_p = p[1], right = lab[1]), by = g] }
vol <- function(score, ok) { o <- order(-score); r <- ok[o]; k <- seq_along(r); ok2 <- cumsum(r) / k >= 0.95
  if (!any(ok2)) 0 else max(k[ok2]) / length(r) }
auc <- function(s, y) { r <- rank(s); n1 <- sum(y == 1); n0 <- sum(y == 0); (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0) }

# ---- the twelve moments (section 9c) ----
gq <- tr[, .(exact2 = max(q_n_exact_name_eins, na.rm = TRUE) >= 2), by = grant_id]
SPEC <- list(
  list(id = 1, task = "pick", name = "all, family P hidden", samp = gS, res = gR, F = setdiff(F0, fam("P")), W = fam("P"), floor = "lab"),
  list(id = 2, task = "pick", name = "all, floor = rule score", samp = gS, res = gR, F = F0, W = NULL, floor = "rule"),
  list(id = 3, task = "pick", name = "all, floor = lab xgboost", samp = gS, res = gR, F = F0, W = NULL, floor = "lab"),
  list(id = 4, task = "pick", name = "all, half the labels", samp = gS2, res = gS2r, F = F0, W = NULL, floor = "lab"),
  list(id = 5, task = "pick", name = "all, families C E H I hidden", samp = gS, res = gR, F = setdiff(F0, fam("C", "E", "H", "I")), W = fam("C", "E", "H", "I"), floor = "lab"),
  list(id = 6, task = "pick", name = "all, family K hidden", samp = gS, res = gR, F = setdiff(F0, fam("K")), W = fam("K"), floor = "lab"),
  list(id = 7, task = "pick", name = "all, family A hidden", samp = gS, res = gR, F = setdiff(F0, fam("A")), W = fam("A"), floor = "lab"),
  list(id = 8, task = "reject", name = "reject, detectors hidden", samp = gS, res = gR, F = CORE, W = DETF, floor = "ridge"),
  list(id = 9, task = "reject", name = "reject, with detectors", samp = gS, res = gR, F = c(CORE, DETF), W = NULL, floor = "ridge"),
  list(id = 10, task = "pick", name = "sub: parent pick != cascade pick", samp = gS, res = gR, F = F0, W = NULL, floor = "lab",
       node = GT[top_is_rule == 0, grant_id]),
  list(id = 11, task = "pick", name = "sub: support word, arm features hidden", samp = gS, res = gR, F = setdiff(F0, ARM), W = ARM, floor = "lab",
       node = GT[d_support_word == 1, grant_id]),
  list(id = 12, task = "pick", name = "sub: 2+ exact-name EINs, family I hidden", samp = gS, res = gR, F = setdiff(F0, fam("I")), W = fam("I"), floor = "lab",
       node = gq[exact2 == TRUE, grant_id]))

run_moment <- function(s) {
  t0 <- Sys.time(); sub <- !is.null(s$node)
  if (s$task == "pick") {
    X <- XA[, cols_of(s$F), drop = FALSE]; y <- Y; g <- GRP; fold <- FOLD
    XW <- if (length(s$W)) XA[, cols_of(c(s$F, s$W)), drop = FALSE] else NULL
    in_s <- g %in% s$samp; in_r <- g %in% s$res; in_n <- in_s & (if (sub) g %in% s$node else TRUE)
    if (sub) { ind <- as.numeric(g %in% s$node); X <- cbind(X, node_ind = ind); if (!is.null(XW)) XW <- cbind(XW, node_ind = ind) }
    Xp <- if (sub) X[, colnames(X) != "node_ind", drop = FALSE] else X     # the parent's own model has no indicator
    score <- function(p) { T <- top_of(g[in_n], p[in_n], y[in_n]); T[, rec := REC[g] %in% TRUE]; T }
    metric <- function(T) mean(T$right[T$rec]); v95 <- function(T) vol(T$top_p, T$right == 1)
    floorT <- if (s$floor == "rule") score(tr$rule_score) else score(oof("lab", Xp, y, g, fold, in_s, in_n))
  } else {
    D <- GT[grant_id %in% c(s$samp, s$res)]; g <- D$grant_id; y <- as.integer(!D$recoverable); fold <- D$fold
    X <- as.matrix(D[, s$F, with = FALSE]); XW <- if (length(s$W)) as.matrix(D[, c(s$F, s$W), with = FALSE]) else NULL; Xp <- X
    in_s <- g %in% s$samp; in_r <- g %in% s$res; in_n <- in_s
    score <- function(p) data.table(g = g[in_n], top_p = p[in_n], right = y[in_n])
    metric <- function(T) auc(T$top_p, T$right); v95 <- function(T) vol(T$top_p, T$right == 1)
    floorT <- score(oof("ridge", Xp, y, g, fold, in_s, in_n))
  }
  say("\n==== M%d %s (%s): node %d groups, sample %d, reserve %d, %d columns visible, %d hidden ====", s$id, s$name, s$task,
      uniqueN(g[in_n]), length(intersect(s$samp, g)), length(intersect(s$res, g)), ncol(X), if (is.null(XW)) 0L else ncol(XW) - ncol(X))
  # ---------------- PROBE (visible features, sample labels only) ----------------
  P <- sapply(ENS, function(m) oof(m, X, y, g, fold, in_s, in_n)); ensT <- score(rowMeans(P))
  memT <- lapply(ENS, function(m) score(P[, m]))
  sig_real <- metric(memT[[1]])
  nulls <- sapply(1:10, function(r) { set.seed(100 + r); yy <- y
    if (s$task == "pick") yy[in_s] <- ave(y[in_s], g[in_s], FUN = function(v) v[sample.int(length(v))]) else yy[in_s] <- sample(y[in_s])
    p <- oof("xgbp", X, yy, g, fold, in_s, in_n)
    if (s$task == "pick") { T2 <- top_of(g[in_n], p[in_n], yy[in_n]); T2[, rec := REC[g] %in% TRUE]; metric(T2) }
    else auc(p[in_n], yy[in_n]) })
  half <- sapply(1:2, function(r) { set.seed(7 + r); ug <- unique(g[in_s]); keepg <- sample(ug, round(length(ug) / 2))
    metric(score(oof("xgbp", X, y, g, fold, in_s & g %in% keepg, in_n))) })
  gain_curve <- sig_real - mean(half)
  fv <- v95(floorT); ev <- v95(ensT); head_pt <- ev - fv
  stopifnot(identical(floorT$g, ensT$g))
  B <- replicate(300, { i <- sample(nrow(ensT), replace = TRUE); vol(ensT$top_p[i], ensT$right[i] == 1) - vol(floorT$top_p[i], floorT$right[i] == 1) })
  ci <- quantile(B, c(0.05, 0.95)); signal <- sig_real > quantile(nulls, 0.95)
  large <- ci[1] > 0 && head_pt >= 0.03; rising <- gain_curve >= 0.015
  call <- if (!signal) "STOP" else if (large && rising) "SEARCH+LABELS" else if (large) "SEARCH" else if (rising) "BUY LABELS" else "READ"
  mname <- if (s$task == "pick") "top-1" else "AUC"
  say("floor   : %s %.3f  vol95 %.3f", mname, metric(floorT), fv)
  say("ensemble: %s %.3f  vol95 %.3f   (members: %s)", mname, metric(ensT), ev, paste(sprintf("%s %.3f", ENS, sapply(memT, metric)), collapse = ", "))
  say("signal  : %.3f vs shuffled 95th pct %.3f -> %s", sig_real, quantile(nulls, 0.95), signal)
  say("headroom: %+.3f [%+.3f, %+.3f] -> %s", head_pt, ci[1], ci[2], if (large) "large" else "small")
  say("curve   : %s at 50%% %.3f (2 draws), at 100%% %.3f -> %+.3f (%s)", mname, mean(half), sig_real, gain_curve, if (rising) "rising" else "flat")
  say("PROBE CALL: %s   (%.1f min)", call, as.numeric(difftime(Sys.time(), t0, units = "mins")))
  probe_row <- data.table(moment = s$id, name = s$name, task = s$task, n_node = nrow(ensT), floor_metric = metric(floorT), ens_metric = metric(ensT),
                          floor_v95 = fv, ens_v95 = ev, head = head_pt, lo = ci[1], hi = ci[2], signal, sig_real, null95 = quantile(nulls, 0.95),
                          curve_gain = gain_curve, rising, large, call)
  fwrite(probe_row, file.path(OUT, sprintf("probe-m%02d.csv", s$id)))
  saveRDS(list(ens = ensT, P = P, rows = which(in_n), floor = floorT), file.path(OUT, sprintf("probe-m%02d.rds", s$id)))
  # ---------------- ORACLE (may use the hidden features and the reserve) ----------------
  t1 <- Sys.time()
  grid <- if (s$task == "pick") c("lab", "deep", "rf", "lin", "rank") else c("ridge", "lab", "deep", "rf", "lin")
  base <- if (s$task == "pick") "lab" else "ridge"
  GV <- c(sapply(grid, function(m) v95(score(oof(m, X, y, g, fold, in_s, in_n)))), ens = ev)
  v_lab <- GV[[base]]
  v_lab2 <- v95(score(oof(base, X, y, g, fold, in_s, in_n, reserve = in_r)))
  v_info <- if (!is.null(XW)) v95(score(oof(base, XW, y, g, fold, in_s, in_n))) else NA_real_
  gains <- c(SEARCH = max(GV) - fv, LABELS = v_lab2 - v_lab, INFO = if (is.na(v_info)) NA_real_ else v_info - v_lab)
  best <- max(gains, na.rm = TRUE)
  ok <- names(gains)[!is.na(gains) & gains >= 0.03 & gains >= best - 0.02]
  hind <- if (length(ok)) paste(ok, collapse = "|") else "STOP"
  say("oracle  : grid vol95 %s", paste(sprintf("%s %.3f", names(GV), GV), collapse = ", "))
  say("oracle  : lab+reserve %.3f, lab+hidden %s", v_lab2, if (is.na(v_info)) "-" else sprintf("%.3f", v_info))
  say("GAINS   : search %+.3f, labels %+.3f, new info %s -> HINDSIGHT %s   (%.1f min)", gains[1], gains[2],
      if (is.na(gains[3])) "-" else sprintf("%+.3f", gains[3]), hind, as.numeric(difftime(Sys.time(), t1, units = "mins")))
  orc <- data.table(moment = s$id, t(GV), v_lab2, v_info, g_search = gains[1], g_labels = gains[2], g_info = gains[3], hindsight = hind)
  fwrite(orc, file.path(OUT, sprintf("oracle-m%02d.csv", s$id)))
}
for (s in SPEC[IDS]) run_moment(s)
say("done")
