# usage: Rscript run_xgb.R <noN_det | all_det>
v <- commandArgs(TRUE)[1]
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/05-detectors/common_xgb.R")
feats <- switch(v, noN_det = c(FEAT_NON, DET), all_det = c(FEAT_ALL, DET))
cat(v, "features:", length(feats), "\n")
fit <- run_oof(feats, tag = v); fit$feats <- feats
saveRDS(fit, file.path(OUT, paste0("fit_", v, ".rds")))
cat("done", v, round(fit$secs), "s\n")
