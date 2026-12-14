# Final: RESULTS.csv rows (<= 6 variants x free/keep_pick), oof_predictions.csv, KEY-FEATURES.csv
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
args <- commandArgs(TRUE); WRITE <- length(args) && args[1] == "write"
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
ab <- readRDS(file.path(OUT, "fit_ablation.rds"))
V <- list(
  logit_rule_score = list(oof = readRDS(file.path(OUT, "oof_baseline.rds")), nf = 1, note = "baseline: glm(label ~ rule_score) per fold; calibration of the current score"),
  ridge_all = c(readRDS(file.path(OUT, "fit_ridge_all.rds"))[c("oof", "secs")], nf = 333, note = "ridge logit, all usable features (333 cols), lambda by inner 4-fold group CV (chose 0.01 in 5/5 folds); trained on top-60 + 20 random rows/group"),
  enet_all = if (file.exists(file.path(OUT, "fit_enet_all.rds"))) c(readRDS(file.path(OUT, "fit_enet_all.rds"))[c("oof", "secs")], nf = 333, note = "elastic net alpha 0.5, lambda by inner CV") else NULL,
  sparse15 = c(readRDS(file.path(OUT, "fit_sparse_all.rds"))[c("oof", "secs")], nf = 15, note = "L1 path to <=15 columns per fold, light-ridge refit"),
  ridge_noN_norule = list(oof = data.table(grant_id = gid, ein = cd$ein_d, p = ab$oofs$noN_norule), nf = sum(!is.na(ab$oofs$noN_norule)) * 0 + 308,
                          note = "ridge without family N and without rule-derived J (q_rule_rank/gap/margin/top_score): no cascade outputs"),
  gaps_all = c(readRDS(file.path(OUT, "fit_gaps_all.rds"))[c("oof")], nf = 343, note = "ridge_all + gap-to-group-max for the top-10 ridge columns")
)
V <- V[!sapply(V, is.null)]
summ <- rbindlist(lapply(names(V), function(v) {
  o <- V[[v]]$oof
  for (md in c("free", "keep_pick")) pf_lab_evaluate(o, label = "01-logit", variant = v, mode = md, n_features = V[[v]]$nf,
     fit_seconds = if (is.null(V[[v]]$secs)) NA else round(V[[v]]$secs), notes = V[[v]]$note, write = WRITE, B = 500)
  quick_eval(o, v)
}))
print(summ)
fwrite(summ, file.path(OUT, "variant_summary.csv"))
