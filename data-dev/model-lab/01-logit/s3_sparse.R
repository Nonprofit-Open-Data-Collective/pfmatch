# Sparse "few stable features": L1 path per outer fold until <= 15 nonzero columns,
# then a light-ridge refit on the selected columns. Reports selection stability.
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
args <- commandArgs(TRUE); tag <- if (length(args)) args[1] else "all"
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
feat <- attr(C$X, "feat")
dict <- fread(file.path(FD, "features.csv"))
if (tag == "noN") {   # without the cascade's own outputs
  fam <- dict$family[match(feat, dict$feature)]
  ok <- fam != "N" & !feat %in% RULE_DERIVED_J
  X <- X[, ok]; feat <- feat[ok]
}
cd[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
MAXF <- 15
p <- rep(NA_real_, length(y)); sel <- list(); t0 <- Sys.time()
for (k in 1:5) {
  tr <- cd$fold != k
  keep <- tr & train_rows(cd$rk, y, gid, seed = k)
  w <- row_w(y[keep], gid[keep], 30)
  s <- standardize(X[keep, ], X[!tr, ])
  lam <- 0.03; b0 <- NULL; last <- NULL
  repeat {
    m <- fit_enet(s$tr, y[keep], w, lam, 1, b0 = b0, maxit = 2000, tol = 1e-6)
    nz <- sum(m$b[-1] != 0)
    if (nz > MAXF) break
    last <- m; b0 <- m$b; lam <- lam * 0.8
    if (lam < 1e-5) break
  }
  if (is.null(last)) last <- m
  cols <- colnames(s$tr)[which(last$b[-1] != 0)]
  cat(sprintf("fold %d: lasso lambda=%g selected %d\n", k, last$lambda, length(cols)))
  s2 <- standardize(X[keep, cols, drop = FALSE], X[!tr, cols, drop = FALSE])
  m2 <- fit_ridge(s2$tr, y[keep], w, 1e-3)
  p[!tr] <- pred_pl(m2, s2$te)
  sel[[k]] <- data.table(fold = k, col = cols, beta_refit = m2$b[-1], beta_lasso = last$b[-1][last$b[-1] != 0],
                         lasso_lambda = last$lambda)
  cat(sprintf("  top1=%.3f\n", top1(p[!tr], y[!tr], gid[!tr])))
}
sel <- rbindlist(sel)
stab <- sel[, .(n_folds = .N, sign_pos = sum(beta_refit > 0), mean_beta = mean(beta_refit),
                sd_beta = sd(beta_refit), min_beta = min(beta_refit), max_beta = max(beta_refit)), by = col][order(-n_folds, -abs(mean_beta))]
print(stab)
r <- list(oof = data.table(grant_id = gid, ein = cd$ein_d, p = p), sel = sel, stab = stab,
          secs = as.numeric(Sys.time() - t0, units = "secs"))
saveRDS(r, file.path(OUT, sprintf("fit_sparse_%s.rds", tag)))
fwrite(stab, file.path(OUT, sprintf("sparse_stability_%s.csv", tag)))
print(quick_eval(r$oof, paste0("sparse15_", tag)))
