# 03-boosting analysis: evaluation, overfitting check, SHAP, interactions, problem map, cases
# usage: Rscript analyze.R [write]    ("write" appends the chosen variants to RESULTS.csv)
args <- commandArgs(TRUE); WRITE <- length(args) && args[1] == "write"
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/03-boosting/common.R")
source("data-dev/model-lab/00-foundation/eval.R")
sink(file.path(OUT, "analysis-out.txt"), split = TRUE)
options(width = 200)

vars <- c(xgb_all = "all", xgb_noN = "noN", xgb_monotone = "mono", xgb_top20 = "top20",
          xgb_top20_noN = "top20_noN", ranger_all = "ranger")
fits <- list()
for (v in names(vars)) { f <- file.path(OUT, paste0("fit_", vars[[v]], ".rds")); if (file.exists(f)) fits[[v]] <- readRDS(f) }
cat("variants available:", names(fits), "\n")
g <- pf_lab_groups()

# ---------- 1. evaluation (write = FALSE unless asked) ----------
nfeat <- function(v) if (!is.null(fits[[v]]$feats)) length(fits[[v]]$feats) else if (grepl("noN", v)) length(FEAT_NON) else length(FEAT_ALL)
EV <- list()
for (v in names(fits)) for (md in c("free", "keep_pick")) {
  note <- if (grepl("noN", v)) "no cascade outputs (family N and rule-derived J dropped)" else "cascade outputs as inputs (rule_score, family N, rule-rank J); no rule_pick/rule_tier"
  r <- pf_lab_evaluate(oof_dt(fits[[v]]$p), label = "03-boosting", variant = v, mode = md,
                       n_features = nfeat(v), fit_seconds = round(fits[[v]]$secs), notes = note,
                       write = WRITE && v %in% names(vars))
  EV[[paste(v, md)]] <- r
}
ev <- rbindlist(EV)
cat("\n=== evaluation (sample all) ===\n")
print(ev[sample == "all", .(variant, mode, op = operating_point, t = signif(t, 3), m, n_yes, n_no, recall_auto,
                            precision, precision_lo, wrong_yes, top1_acc, reject_precision, reject_loss, specificity)])
cat("\n=== evaluation (sample stage1) ===\n")
print(ev[sample == "stage1", .(variant, mode, op = operating_point, n_yes, n_no, recall_auto, precision, wrong_yes, top1_acc, reject_precision, reject_loss)])
cat("\n=== baselines ===\n"); print(pf_lab_baseline_rows()[, .(variant, sample, n_yes, n_no, recall_auto, precision, wrong_yes, top1_acc, reject_precision)])
fwrite(ev, file.path(OUT, "eval-all-variants.csv"))

# ---------- 2. overfitting check ----------
grp_top1 <- function(dt) {  # dt: grant_id, label, p
  dt[order(-p), .SD[1], by = grant_id][, .(top1 = sum(label), n = .N)]
}
lk <- g[linkable == TRUE, grant_id]
auc <- function(y, p) { r <- rank(p); n1 <- sum(y); n0 <- length(y) - n1; (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0) }
cat("\n=== overfitting: train-fold vs OOF, per outer fold (top1 = true EIN ranked first / linkable groups) ===\n")
OF <- list()
for (v in intersect(names(fits), c("xgb_all", "xgb_noN", "xgb_monotone", "xgb_top20", "xgb_top20_noN"))) {
  f <- fits[[v]]
  for (k in 1:5) {
    te <- which(cand$fold == k)
    o <- cand[te, .(grant_id, label)][, p := f$p[te]]
    tr <- f$ptrain[fold_out == k]; ot <- cand[tr$row, .(grant_id, label)][, p := tr$p]
    a <- grp_top1(o[grant_id %in% lk]); b <- grp_top1(ot[grant_id %in% lk])
    nl_te <- sum(g$linkable & g$grant_id %in% o$grant_id); nl_tr <- sum(g$linkable & g$grant_id %in% ot$grant_id)
    OF[[length(OF) + 1]] <- data.table(variant = v, fold = k,
      train_top1 = round(100 * b$top1 / nl_tr, 1), oof_top1 = round(100 * a$top1 / nl_te, 1),
      train_auc = round(auc(ot$label, ot$p), 4), oof_auc = round(auc(o$label, o$p), 4),
      depth = f$tune[fold == k][1, max_depth], eta = f$tune[fold == k][1, eta],
      mcw = f$tune[fold == k][1, min_child_weight], nrounds = f$tune[fold == k][1, nrounds])
  }
}
of <- rbindlist(OF); print(of)
print(of[, .(train_top1 = mean(train_top1), oof_top1 = mean(oof_top1), gap = mean(train_top1 - oof_top1),
             oof_top1_sd = round(sd(oof_top1), 1), oof_top1_range = paste(range(oof_top1), collapse = "-"),
             train_auc = mean(train_auc), oof_auc = mean(oof_auc)), by = variant])
fwrite(of, file.path(OUT, "overfit-check.csv"))
cat("\ninner-CV grid, xgb_all fold 1 (best first):\n"); print(head(fits$xgb_all$tune[fold == 1], 12))

# ---------- 3. SHAP: true EINs vs wrong top picks ----------
shap_tab <- function(f, nm) {
  S <- f$shap; cols <- setdiff(colnames(S), "BIAS")
  cand[, p_ := f$p]
  top <- cand[, .I[which.max(p_)], by = grant_id]$V1
  wrong_top <- top[cand$label[top] == 0]
  true_r <- which(cand$label == 1)
  agg <- function(rows) { m <- colMeans(abs(S[rows, cols, drop = FALSE])); tapply(m, f$src[cols], sum) }
  aggs <- function(rows) { m <- colMeans(S[rows, cols, drop = FALSE]); tapply(m, f$src[cols], sum) }
  a_all <- agg(seq_len(nrow(S))); a_t <- agg(true_r); a_w <- agg(wrong_top)
  s_t <- aggs(true_r); s_w <- aggs(wrong_top)
  out <- data.table(model = nm, feature = names(a_all), mean_abs_all = a_all,
                    mean_abs_true = a_t[names(a_all)], mean_abs_wrongtop = a_w[names(a_all)],
                    mean_shap_true = s_t[names(a_all)], mean_shap_wrongtop = s_w[names(a_all)])
  out <- merge(out, built, by = "feature", all.x = TRUE)
  out[order(-mean_abs_all)]
}
for (v in intersect(names(fits), c("xgb_all", "xgb_noN", "xgb_top20", "xgb_top20_noN"))) {
  st <- shap_tab(fits[[v]], v)
  cat(sprintf("\n=== SHAP top 20 (%s): mean |SHAP| over all pairs, on true EINs, on wrong top picks; mean signed SHAP true vs wrong ===\n", v))
  print(st[1:20, .(feature, family, all = round(mean_abs_all, 3), true = round(mean_abs_true, 3), wrongtop = round(mean_abs_wrongtop, 3),
                   s_true = round(mean_shap_true, 3), s_wrong = round(mean_shap_wrongtop, 3))])
  fwrite(st, file.path(OUT, paste0("shap-", v, ".csv")))
}
cat("\nSHAP family share (xgb_all, mean |SHAP| all pairs):\n")
st_all <- fread(file.path(OUT, "shap-xgb_all.csv"))
print(st_all[, .(share = round(100 * sum(mean_abs_all) / sum(st_all$mean_abs_all), 1)), by = family][order(-share)])

# ---------- 4. pairwise interactions (out of fold, refit per outer fold with the tuned params, sampled rows) ----------
inter_oof <- function(f, feats, nrand, chunk = 100, seed = 7) {
  X <- design(cand, feats); src <- attr(X, "src")
  set.seed(seed); pp <- f$p
  top3 <- cand[, .(r = .I, p = pp)][, .(r = r[order(-p)][1:min(3, .N)]), by = cand$grant_id]$r
  rows <- unique(c(which(cand$label == 1), top3, sample(nrow(cand), nrand)))
  I <- NULL; n <- 0
  for (k in 1:5) {
    tr <- which(cand$fold != k); te <- intersect(rows, which(cand$fold == k))
    b <- f$tune[fold == k][1]
    prm <- c(BASE, list(max_depth = b$max_depth, eta = b$eta, min_child_weight = b$min_child_weight))
    bst <- xgb.train(params = prm, data = xgb.DMatrix(X[tr, ], label = cand$label[tr], nthread = NTH), nrounds = b$nrounds)
    for (ch in split(te, ceiling(seq_along(te) / chunk))) {
      A <- predict(bst, xgb.DMatrix(X[ch, , drop = FALSE], nthread = NTH), predinteraction = TRUE)
      m <- colSums(abs(A), dims = 1)
      I <- if (is.null(I)) m else I + m; n <- n + length(ch)
    }
  }
  I <- I / n; cn <- dimnames(A)[[2]]; cn[!cn %in% names(src)] <- "BIAS"
  sv <- c(src[cn[cn != "BIAS"]], BIAS = "BIAS"); us <- unique(sv)
  M <- sapply(us, function(s) as.numeric(sv[cn] == s))
  Is <- t(M) %*% I %*% M; dimnames(Is) <- list(us, us)
  ii <- which(upper.tri(Is), arr.ind = TRUE)
  it <- data.table(a = us[ii[, 1]], b = us[ii[, 2]], mean_abs_interaction = 2 * Is[ii])
  it <- it[a != "BIAS" & b != "BIAS"][order(-mean_abs_interaction)]
  attr(it, "n") <- n
  it
}
for (v in c("xgb_top20_noN", "xgb_noN")) if (!is.null(fits[[v]])) {
  feats <- if (!is.null(fits[[v]]$feats)) fits[[v]]$feats else FEAT_NON
  it <- inter_oof(fits[[v]], feats, nrand = if (v == "xgb_noN") 500 else 3000)
  cat(sprintf("\n=== top 25 pairwise SHAP interactions (%s, OOF, %d sampled rows: all true EINs, model top-3 per group, random) ===\n", v, attr(it, "n")))
  print(head(it, 25))
  focus <- "arm_state|q_core_arm_mix|q_core_twin|arm_core_eq|kw_foundation|fr_addr_anchor|q_addr_anchor_eins|q_n_any_exact_eins|q_n_other_exact_name|ein_any_name_exact|q_n_exact_name_eins|^fr_|^pur_|^fd_|^dy_|^af_|sib_added|^amt_"
  cat(sprintf("--- %s: top 20 interactions involving arm / foundation / anchors / exact-name collisions / P family ---\n", v))
  print(head(it[grepl(focus, a) | grepl(focus, b)], 20))
  fwrite(it, file.path(OUT, paste0("shap-interactions-", v, ".csv")))
}

# ---------- 5. targeted rule probes (pair + group level) ----------
best <- "xgb_noN"; cand[, p_ := fits[[best]]$p]
cand[, mrank := frank(-p_, ties.method = "first"), by = grant_id]
gl <- function(cond, nm, among = "all pairs") {
  d <- cand[cond]
  data.table(rule = nm, among = among, rows = nrow(d), groups = uniqueN(d$grant_id),
             true_ein = sum(d$label), precision = round(100 * mean(d$label), 1),
             model_top_rows = sum(d$mrank == 1), model_top_correct = sum(d$mrank == 1 & d$label == 1))
}
num <- function(x) as.numeric(x)
probes <- rbindlist(list(
  gl(cand$arm_state == "y_only", "candidate is arm, grant name not"),
  gl(cand$arm_state == "y_only" & cand$q_core_arm_mix == 1, "arm y_only AND operating twin in list"),
  gl(cand$arm_state == "y_only" & cand$q_core_arm_mix == 0, "arm y_only, no operating twin"),
  gl(cand$arm_state == "x_only" & cand$q_core_arm_mix == 1, "grant is arm, candidate is the operating twin"),
  gl(cand$arm_state == "both", "both arm"),
  gl(cand$kw_foundation == "y_only" & cand$q_core_twin == 1, "foundation word y_only AND core twin in list"),
  gl(num(cand$fr_addr_anchor) > 0, "fr_addr_anchor > 0"),
  gl(num(cand$fr_addr_anchor) > 0 & cand$mrank == 1, "fr_addr_anchor > 0, model top pick", "model top"),
  gl(num(cand$fr_addr_anchor) > 0 & cand$ein_any_name_exact == 1, "fr_addr_anchor > 0 AND exact name row"),
  gl(num(cand$fr_addr_anchor) > 0 & cand$ein_any_name_exact == 0, "fr_addr_anchor > 0, no exact name row"),
  gl(num(cand$fr_addr_anchor) > 0 & num(cand$q_addr_anchor_eins) == 1, "fr_addr_anchor > 0 AND sole anchored EIN"),
  gl(num(cand$fr_addr_anchor) > 0 & num(cand$q_addr_anchor_eins) > 1, "fr_addr_anchor > 0 AND several anchored EINs"),
  gl(cand$ein_any_name_exact == 1 & num(cand$q_n_any_exact_eins) == 1, "only exact-name EIN in list"),
  gl(cand$ein_any_name_exact == 1 & num(cand$q_n_any_exact_eins) >= 2, "exact name, collision (>= 2 exact EINs)"),
  gl(cand$ein_any_name_exact == 1 & num(cand$q_n_any_exact_eins) >= 2 & cand$zip5_eq == 1, "exact-name collision AND zip5 equal"),
  gl(cand$ein_any_name_exact == 1 & num(cand$q_n_any_exact_eins) >= 2 & cand$zip5_eq == 0, "exact-name collision, zip5 differs"),
  gl(cand$q_other_exact_while_not == 1, "another candidate has the exact name, this one not"),
  gl(num(cand$fr_grantee_prior) > 0, "fr_grantee_prior > 0"),
  gl(num(cand$fr_grantee_prior) > 0 & cand$mrank == 1, "fr_grantee_prior > 0, model top", "model top"),
  gl(cand$fr_same_funder_any == 1, "same funder chose this EIN elsewhere"),
  gl(cand$sib_added == 1, "sib_added"),
  gl(cand$kw_booster == "y_only", "kw_booster y_only"),
  gl(cand$veto_affiliate == 1, "veto_affiliate"),
  gl(cand$state_eq == 0, "state differs"),
  gl(cand$zip5_eq == 1 & cand$ein_any_name_exact == 1, "exact name + zip5"),
  gl(num(cand$pur_cov) >= 0.5, "pur_cov >= 0.5"),
  gl(cand$dy_in_q == 1, "dyad with another candidate"),
  gl(num(cand$af_link_in_q) > 0, "Schedule A/R link to another candidate")
))
cat("\n=== rule probes (pair level; precision = true EIN share of firing rows; model = ", best, ") ===\n"); print(probes)
fwrite(probes, file.path(OUT, "rule-probes.csv"))

# ---------- 6. problem map: slices, model (free, top1 + utility accepts) vs cascade ----------
op_util <- ev[variant == best & mode == "free" & sample == "all" & operating_point == "utility"]
op_p95  <- ev[variant == best & mode == "free" & sample == "all" & operating_point == "p90"]
dec <- pf_lab_decisions(oof_dt(fits[[best]]$p), mode = "free", t = op_util$t, m = op_util$m)
dec[, cascade_correct := linkable & nzchar(rule_pick_d) & rule_pick_d == gt_d]
dec[, model_top1 := linkable & !is.na(pick_d) & pick_d == gt_d]
gq <- cand[, .(g_n_grants = g_n_grants[1], g_rtype = g_rtype[1], g_purpose_band = g_purpose_band[1],
               q_n_close = num(q_n_close[1]), arm_mix = num(max(num(q_core_arm_mix))), anchor_any = num(any(num(fr_addr_anchor) > 0)),
               n_exact = num(q_n_any_exact_eins[1]), true_rank_rule = if (any(label == 1)) num(q_rule_rank[label == 1][1]) else NA_real_),
           by = grant_id]
dec <- merge(dec, gq, by = "grant_id", all.x = TRUE)
dec[, region := fifelse(!linkable, "NONE (no org)", fifelse(!recoverable, "linkable, not retrieved", "recoverable"))]
dec[, rank_band := fifelse(is.na(true_rank_rule), "-", fifelse(true_rank_rule == 1, "true at rule rank 1", "true at rule rank 2+"))]
sl <- function(by) dec[, .(groups = .N, linkable = sum(linkable), cascade_right = sum(cascade_correct), model_top1_right = sum(model_top1),
                           util_yes = sum(tier == "YES"), util_wrong = sum(tier == "YES" & !correct),
                           mean_p1 = round(mean(p1, na.rm = TRUE), 3)), by = by][order(get(by[1]))]
cat(sprintf("\n=== problem map (model %s, free mode, utility point t=%.3f m=%.2f) ===\n", best, op_util$t, op_util$m))
for (b in list("region", c("region", "rank_band"), "cur_pass", "purpose_band", "g_rtype", "arm_mix", "anchor_any")) print(sl(b))
dec[, n_exact_b := fifelse(is.na(n_exact), "na", fifelse(n_exact == 0, "0 exact", fifelse(n_exact == 1, "1 exact", "2+ exact")))]
print(sl("n_exact_b"))
dec[, close_b := fifelse(q_n_close <= 1, "<=1 close", fifelse(q_n_close <= 3, "2-3 close", "4+ close"))]
print(sl("close_b"))
dec[, grants_b := fifelse(g_n_grants <= log1p(1), "1 grant", "2+ grants")]
print(sl("grants_b"))

# ---------- 7. cases: model right & cascade wrong, and vice versa ----------
nm <- cand[, .(grant_id, ein_d, name_y)][!duplicated(cand[, .(grant_id, ein_d)])]
nx <- cand[, .(name_x = name_x[1]), by = grant_id]
dec <- merge(dec, nx, by = "grant_id", all.x = TRUE)
dec[nm, on = .(grant_id, pick_d = ein_d), model_pick_name := i.name_y]
dec[nm, on = .(grant_id, rule_pick_d = ein_d), cascade_pick_name := i.name_y]
dec[nm, on = .(grant_id, gt_d = ein_d), true_name := i.name_y]
w <- dec[model_top1 & !cascade_correct, .(grant_id, name_x, model_pick = pick_d, model_pick_name, cascade_pick = rule_pick_d, cascade_pick_name, p1 = round(p1, 3), tier)]
l <- dec[!model_top1 & cascade_correct, .(grant_id, name_x, cascade_pick = rule_pick_d, cascade_pick_name, model_pick = pick_d, model_pick_name, p1 = round(p1, 3), tier)]
cat(sprintf("\n=== model top pick right, cascade pick wrong: %d groups ===\n", nrow(w))); print(w)
cat(sprintf("\n=== cascade pick right, model top pick wrong: %d groups ===\n", nrow(l))); print(l)
wy <- dec[tier == "YES" & !correct, .(grant_id, name_x, verdict, model_pick_name, true_name, p1 = round(p1, 3))]
cat("\n=== wrong YES at the utility point ===\n"); print(wy)
fwrite(dec, file.path(OUT, "decisions-xgb_noN-utility.csv"))
fwrite(rbind(cbind(kind = "model_right_cascade_wrong", w), cbind(kind = "cascade_right_model_wrong", l), fill = TRUE),
       file.path(OUT, "cases-vs-cascade.csv"))

# ---------- 8. OOF predictions + KEY-FEATURES ----------
fwrite(cand[, .(grant_id, ein = ein_d, p = fits[[best]]$p, label, fold)], file.path(OUT, "oof_predictions.csv"))
kf <- fread(file.path(OUT, paste0("shap-", best, ".csv")))[1:20]
X1 <- design(cand, kf$feature); S1 <- fits[[best]]$shap
kf_rows <- rbindlist(lapply(kf$feature, function(ft) {
  cs <- names(fits[[best]]$src)[fits[[best]]$src == ft]
  phi <- rowSums(S1[, cs, drop = FALSE]); v <- cand[[ft]]
  if (is.factor(v)) {
    lv <- tapply(phi, v, mean); hi <- names(which.max(lv)); lo <- names(which.min(lv))
    fires <- v == hi; dirn <- sprintf("up when %s, down when %s", hi, lo)
  } else {
    v <- num(v); r <- suppressWarnings(cor(v, phi)); dirn <- if (is.na(r)) "flat" else if (r > 0) "up (higher value -> higher p)" else "down (higher value -> lower p)"
    up <- !is.na(r) && r > 0
    if (all(v %in% c(0, 1))) fires <- if (up) v == 1 else v == 0
    else if (up) { thr <- quantile(v, 0.9); if (thr <= min(v)) { fires <- v > min(v); dirn <- sprintf("%s; fires = value > %.3g", dirn, min(v)) } else { fires <- v >= thr; dirn <- sprintf("%s; fires = value >= %.3g (top decile)", dirn, thr) } }
    else { thr <- quantile(v, 0.1); if (thr >= max(v)) { fires <- v < max(v) } else { fires <- v <= thr }; dirn <- sprintf("%s; fires = value <= %.3g (bottom decile)", dirn, thr) }
  }
  data.table(feature = ft, weight = round(mean(abs(phi)), 4), direction = dirn,
             support = uniqueN(cand$grant_id[fires]), precision = round(100 * mean(cand$label[fires]), 2),
             description = dict[feature == ft, description][1])
}))
kf_rows[, `feature|rule` := feature]
rule_rows <- probes[rule %in% c("fr_addr_anchor > 0 AND exact name row", "fr_addr_anchor > 0 AND sole anchored EIN",
  "fr_addr_anchor > 0, model top pick", "only exact-name EIN in list", "exact-name collision AND zip5 equal",
  "exact-name collision, zip5 differs", "sib_added", "kw_booster y_only", "fr_grantee_prior > 0, model top",
  "arm y_only AND operating twin in list", "both arm")]
rule_rows <- rule_rows[, .(`feature|rule` = paste0("RULE: ", rule), weight = NA_real_,
  direction = fifelse(precision >= 50, "support / promote", fifelse(true_ein == 0, "demote (never the true EIN)", "weak; no rule")),
  support = groups, precision,
  description = sprintf("pair-level probe (%s): %d rows, %d true EINs; xgb_noN ranks it first in %d groups, right in %d", among, rows, true_ein, model_top_rows, model_top_correct))]
fwrite(rbind(kf_rows[, .(`feature|rule`, weight, direction, support, precision, description)], rule_rows), file.path(OUT, "KEY-FEATURES.csv"))
cat("\nKEY-FEATURES written (support = groups where the p-raising side fires: binary in the SHAP-up state, numeric in the SHAP-up decile, factor = level with highest mean SHAP; precision = % of firing pairs that are the true EIN; base rate 0.4%)\n")
print(kf_rows[, .(feature, weight, direction, support, precision)])
sink()
