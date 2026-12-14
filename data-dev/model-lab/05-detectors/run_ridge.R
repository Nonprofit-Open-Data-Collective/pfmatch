# Ridge logit (round-1 01-logit recipe) with the round-2 detectors added
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
OUT <- "data-dev/model-lab/05-detectors"
cand <- readRDS(file.path(OUT, "candidates_r2.rds"))
cand <- merge(cand, fread(file.path(FD, "folds.csv")), by = "grant_id")
dict <- fread(file.path(FD, "features.csv")); dict <- dict[feature %in% names(cand) & !feature %in% CONST]
DET <- setdiff(names(fread(file.path(OUT, "detectors.csv"), nrows = 1)), "grant_id")
X <- build_X(cand, c(dict$feature, DET)); cat("X:", dim(X), "\n")
cand[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
grid <- data.table(lambda = c(1e-3, 3e-3, 1e-2, 3e-2), alpha = 0)
t0 <- Sys.time()
r <- run_oof(X, cand$label, cand$grant_id, cand$fold, cand$ein_d, cand$rk, grid = grid)
r$secs <- as.numeric(Sys.time() - t0, units = "secs"); print(r$chosen)
saveRDS(r, file.path(OUT, "fit_ridge_det.rds"))
print(quick_eval(r$oof, "ridge_all_det")); cat("secs", r$secs, "\n")
