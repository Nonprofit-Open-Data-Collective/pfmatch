# Family ablation with the ridge (lambda fixed at the median inner-CV choice of s2 ridge)
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
feat <- attr(C$X, "feat")
dict <- fread(file.path(FD, "features.csv"))
fam <- dict$family[match(feat, dict$feature)]
cd[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
rr <- readRDS(file.path(OUT, "fit_ridge_all.rds"))
LAM <- median(rr$chosen[, .SD[which.min(ll)], by = fold]$lambda); cat("lambda", LAM, "\n")
variants <- c(list(full = rep(TRUE, length(feat))),
  setNames(lapply(c("A","B","C","D","E","F","G","H","I","J","K","Q","P","N","V"), function(f) fam != f),
           paste0("drop_", c("A","B","C","D","E","F","G","H","I","J","K","Q","P","N","V"))),
  list(noN_norule = fam != "N" & !feat %in% RULE_DERIVED_J,
       only_N = fam == "N"))
res <- list(); oofs <- list()
for (v in names(variants)) {
  ok <- variants[[v]]
  r <- run_oof(X[, ok, drop = FALSE], y, gid, cd$fold, cd$ein_d, cd$rk, lambda = LAM, verbose = FALSE)
  q <- quick_eval(r$oof, v); q[, n_cols := sum(ok)]
  print(q); res[[v]] <- q; oofs[[v]] <- r$oof$p
}
res <- rbindlist(res)
full <- res[variant == "full"]
res[, `:=`(d_top1 = top1 - full$top1, d_free_p95 = free_p95_rec - full$free_p95_rec,
           d_free_p90 = free_p90_rec - full$free_p90_rec, d_keep_p95 = keep_p95_rec - full$keep_p95_rec,
           d_keep_p90 = keep_p90_rec - full$keep_p90_rec)]
fwrite(res, file.path(OUT, "ablation.csv"))
saveRDS(list(res = res, oofs = oofs, lambda = LAM), file.path(OUT, "fit_ablation.rds"))
print(res[, .(variant, n_cols, top1, free_p95_rec, free_p90_rec, keep_p95_rec, keep_p90_rec, d_top1, d_free_p95, d_free_p90)])
