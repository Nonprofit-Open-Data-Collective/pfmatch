# usage: Rscript run_variant.R <variant>   (all | noN | mono | top20 | top20_noN)
args <- commandArgs(TRUE); v <- args[1]
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/03-boosting/common.R")
cat("features: all", length(FEAT_ALL), " noN", length(FEAT_NON), "\n")
top_feats <- function(from, n = 20) {
  r <- readRDS(file.path(OUT, paste0("fit_", from, ".rds")))
  S <- abs(r$shap[, setdiff(colnames(r$shap), "BIAS")])
  m <- colMeans(S); agg <- tapply(m, r$src[names(m)], sum)
  names(sort(agg, decreasing = TRUE))[1:n]
}
fit <- switch(v,
  all  = run_oof(FEAT_ALL, tag = v),
  noN  = run_oof(FEAT_NON, tag = v),
  mono = run_oof(FEAT_ALL, monotone = TRUE, tag = v),
  top20 = { f <- top_feats("all"); cat("top20:", f, "\n"); r <- run_oof(f, tag = v); r$feats <- f; r },
  top20_noN = { f <- top_feats("noN"); cat("top20:", f, "\n"); r <- run_oof(f, tag = v); r$feats <- f; r })
saveRDS(fit, file.path(OUT, paste0("fit_", v, ".rds")))
cat("done", v, round(fit$secs), "s\n")
