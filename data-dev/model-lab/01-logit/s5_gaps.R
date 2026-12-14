# Within-group normalisation: add x - max_group(x) for the top-10 ridge columns
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
feat <- attr(C$X, "feat")
dict <- fread(file.path(FD, "features.csv"))
fam <- dict$family[match(feat, dict$feature)]
cd[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
rr <- readRDS(file.path(OUT, "fit_ridge_all.rds"))
LAM <- median(rr$chosen[, .SD[which.min(ll)], by = fold]$lambda)
# columns that vary within groups
wv <- apply(X, 2, function(v) any(ave(v, gid, FUN = function(z) max(z) - min(z)) > 0))
cf <- rr$coefs[col != "(Intercept)", .(mb = mean(beta)), by = col][col %in% colnames(X)[wv]][order(-abs(mb))]
top <- head(cf$col, 10); cat("gap columns:", top, "\n")
out <- list()
for (v in c("gaps_all", "gaps_noN")) {
  ok <- if (v == "gaps_all") rep(TRUE, length(feat)) else fam != "N" & !feat %in% RULE_DERIVED_J
  Xv <- X[, ok, drop = FALSE]; attr(Xv, "feat") <- feat[ok]
  tc <- if (v == "gaps_all") top else head(cf[col %in% colnames(Xv)]$col, 10)
  Xg <- add_gaps(Xv, gid, tc)
  r <- run_oof(Xg, y, gid, cd$fold, cd$ein_d, cd$rk, lambda = LAM)
  r$gap_cols <- tc; r$lambda <- LAM
  saveRDS(r, file.path(OUT, sprintf("fit_%s.rds", v)))
  out[[v]] <- quick_eval(r$oof, v)
}
print(rbindlist(out))
