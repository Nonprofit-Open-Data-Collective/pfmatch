# Ridge and elastic-net logit on all usable features, inner-CV tuned (4 inner folds by group)
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
which <- commandArgs(TRUE)[1]
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
cd[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
cat("X:", dim(X), "\n")
grid <- if (which == "ridge") data.table(lambda = c(1e-4, 3e-4, 1e-3, 3e-3, 1e-2, 3e-2), alpha = 0) else
  data.table(lambda = c(2e-3, 6e-3, 2e-2), alpha = 0.5)
t0 <- Sys.time()
r <- run_oof(X, y, gid, cd$fold, cd$ein_d, cd$rk, grid = grid)
r$secs <- as.numeric(Sys.time() - t0, units = "secs")
print(r$chosen)
saveRDS(r, file.path(OUT, sprintf("fit_%s_all.rds", which)))
print(quick_eval(r$oof, paste0(which, "_all")))
cat("secs", r$secs, "\n")
