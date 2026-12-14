# Round 5 (13-address): train4.R unchanged except inputs/outputs in 13-address/ (train5.rds, groups5.csv).
# Round 4: retrain on gold + holdout 1 + holdout 2 with public bodies relabelled to their support arms (frame4.R).
# threshold for the second holdout. Variants: xgb_noN (round-1 features) and xgb_noN_trunc
# (+ truncation features); decision layer = truncation rule + person c/o guard + reject head.
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(3); options(width = 200)
L <- "data-dev/model-lab"; OUT <- file.path(L, "13-address"); source(file.path(L, "08-round3/truncation.R"))

tr <- readRDS(file.path(OUT, "train5.rds")); gg <- fread(file.path(OUT, "groups5.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
dict <- fread(file.path(L, "00-foundation/features.csv"))
CONST <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign", "g_has_street", "geo_zip9", "veto_forprofit", "veto_roman")
built <- dict[!grepl("^not built", source) & !grepl("[*]", feature) & feature %in% names(tr) & !feature %in% CONST]
RULE_J <- c("q_rule_rank", "q_rule_gap_top", "q_rule_margin", "q_top_score", "q_n_close")
FEAT_NON <- setdiff(built$feature, c(built[family == "N", feature], RULE_J))
source(file.path(L, "05-detectors/common_xgb.R"), local = (E <- new.env()))   # for design()
design <- E$design
PRM <- list(objective = "binary:logistic", eval_metric = "logloss", tree_method = "hist", subsample = 0.8,
            colsample_bytree = 0.5, lambda = 1, nthread = 3, max_depth = 4L, eta = 0.05, min_child_weight = 5)
NR <- 350L
setorder(tr, grant_id, -rule_score)

oof_fit <- function(feats) {
  X <- design(tr, feats); p <- numeric(nrow(tr))
  for (k in 1:5) { i <- tr$fold != k; set.seed(100 + k)
    b <- xgb.train(PRM, xgb.DMatrix(X[i, ], label = tr$label[i], nthread = 3), NR, verbose = 0)
    p[!i] <- predict(b, xgb.DMatrix(X[!i, ], nthread = 3)) }
  list(p = p, cols = colnames(X))
}
V <- list(noN = FEAT_NON, noN_trunc = c(FEAT_NON, TRUNC_FEATS))
fits <- lapply(V, oof_fit)

# ---- decision layer ----
CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ", "d_library",
          "d_gov_agency", "d_public_body", "d_church", "d_pta_state", "d_team_no_booster", "d_private_school",
          "d_support_word", "d_n_hi90", "d_best_cmp")
ridge <- function(X, y, lam = 2) {
  mu <- colMeans(X); sd <- apply(X, 2, sd); sd[sd == 0] <- 1; Z <- cbind(1, sweep(sweep(X, 2, mu), 2, sd, "/"))
  b <- rep(0, ncol(Z)); P <- diag(c(0, rep(lam, ncol(Z) - 1)))
  for (i in 1:50) { pr <- plogis(drop(Z %*% b)); W <- pr * (1 - pr)
    bn <- drop(solve(crossprod(Z, Z * W) + P, crossprod(Z, W * drop(Z %*% b) + y - pr))); if (max(abs(bn - b)) < 1e-8) { b <- bn; break }; b <- bn }
  list(b = b, mu = mu, sd = sd)
}
rpred <- function(m, X) plogis(drop(cbind(1, sweep(sweep(X, 2, m$mu), 2, m$sd, "/")) %*% m$b))

group_summary <- function(d, trunc_rule = TRUE) {
  d <- copy(d)
  if (trunc_rule) d[, p_eff := fifelse(tr_q_any_extends == 1L & tr_extends == 0L, p * 0.5, p)] else d[, p_eff := p]
  setorder(d, grant_id, -p_eff)
  G <- d[, .(top_ein = ein_d[1], top_p = p[1], p2 = if (.N > 1) p_eff[2] else 0, top_label = label[1], n = .N,
             top_is_rule = rule_pick[1], old_person = max(g_looks_personal), old_indiv = max(g_flag_individual),
             old_gov = max(g_flag_government), rt_unknown = as.integer(as.character(g_rtype[1]) == "other_unknown"),
             d_person_co_edu = d_person_co_edu[1]), by = grant_id]
  G[, `:=`(lg_top = qlogis(pmin(pmax(top_p, 1e-4), 1 - 1e-4)), gap = top_p - p2, ln = log(n))]
  dets <- unique(d[, c("grant_id", setdiff(DETF, "d_person_co_edu")), with = FALSE], by = "grant_id")
  merge(G, dets, by = "grant_id")
}
thr_yes <- function(s, ok, target = 0.95) {     # lowest threshold with precision >= target (max recall)
  o <- order(-s); prec <- cumsum(ok[o]) / seq_along(o); k <- suppressWarnings(max(which(prec >= target)))
  if (!is.finite(k)) Inf else s[o][k]
}
thr_no <- function(s, ok, target = 0.95) {
  o <- order(s); prec <- cumsum(ok[o]) / seq_along(o); k <- suppressWarnings(max(which(prec >= target)))
  if (!is.finite(k)) -Inf else s[o][k]
}
res <- list(); keep <- list()
for (v in names(fits)) for (rule in c(FALSE, TRUE)) {
  if (v == "noN" && rule) next
  d <- tr[, c("grant_id", "ein_d", "label", "rule_pick", "fold", "g_looks_personal", "g_flag_individual", "g_flag_government",
              "g_rtype", DETF, TRUNC_FEATS), with = FALSE][, p := fits[[v]]$p]
  G <- merge(group_summary(d, rule), gg[, .(grant_id, src, fold, linkable, recoverable)], by = "grant_id")
  G[, P := NA_real_]
  for (k in 1:5) { i <- G$fold != k; m <- ridge(as.matrix(G[i, c(CORE, DETF), with = FALSE]), G$top_label[i])
    G[!i, P := rpred(m, as.matrix(G[!i, c(CORE, DETF), with = FALSE]))] }
  G[, yes_ok := top_label == 1L]
  G[, guard := d_person_co_edu == 1]
  t95 <- thr_yes(G[guard == FALSE]$top_p, G[guard == FALSE]$yes_ok)
  tk  <- thr_yes(G[guard == FALSE & top_is_rule == 1]$top_p, G[guard == FALSE & top_is_rule == 1]$yes_ok)
  tno <- thr_no(G$P, !G$recoverable)
  G[, `:=`(yes = top_p >= t95 & !guard, yes_keep = top_p >= tk & top_is_rule == 1 & !guard, no = P <= tno)]
  nm <- paste0(v, if (rule) "+truncrule" else "")
  for (s in c("all", "gold", "holdout1", "holdout2")) { H <- if (s == "all") G else G[src == s]
    res[[length(res) + 1]] <- data.table(variant = nm, sample = s, groups = nrow(H),
      top1 = round(100 * H[linkable == TRUE, mean(yes_ok)], 1),
      yes = H[, sum(yes)], wrong = H[yes == TRUE, sum(!yes_ok)], prec = round(100 * H[yes == TRUE, mean(yes_ok)], 1),
      yes_keep = H[, sum(yes_keep)], wrong_keep = H[yes_keep == TRUE, sum(!yes_ok)],
      no = H[, sum(no & !yes)], no_lost = H[no & !yes, sum(recoverable)], t_yes = signif(t95, 4), t_keep = signif(tk, 4), t_no = signif(tno, 4)) }
  keep[[nm]] <- list(G = G, t95 = t95, tk = tk, tno = tno)
}
R <- rbindlist(res); print(R); fwrite(R, file.path(OUT, "TRAIN5-OOF.csv"))
saveRDS(keep, file.path(OUT, "oof5.rds"))

# ---- final fits on all 621 groups for the chosen variant (+ the round-1 variant for comparison) ----
for (v in names(V)) { X <- design(tr, V[[v]]); set.seed(7)
  b <- xgb.train(PRM, xgb.DMatrix(X, label = tr$label, nthread = 3), NR, verbose = 0)
  xgb.save(b, file.path(OUT, sprintf("final-%s.model", v))); saveRDS(colnames(X), file.path(OUT, sprintf("final-%s-cols.rds", v))) }
for (nm in names(keep)) { G <- keep[[nm]]$G
  keep[[nm]]$head <- ridge(as.matrix(G[, c(CORE, DETF), with = FALSE]), G$top_label) }
saveRDS(lapply(keep, function(k) k[c("t95", "tk", "tno", "head")]), file.path(OUT, "final-decision.rds"))
cat("saved final models, heads and thresholds\n")
