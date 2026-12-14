# ranger probability forest on all usable features, same outer folds (comparison only)
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/03-boosting/common.R")
suppressPackageStartupMessages(library(ranger))
X <- design(cand, FEAT_ALL); y <- cand$label
p <- numeric(nrow(cand)); t0 <- Sys.time()
for (k in 1:5) {
  tr <- which(cand$fold != k); te <- which(cand$fold == k)
  # mtry / min.node.size picked on the inner split: 2 settings, one inner 4-fold pass
  best <- NULL; bl <- Inf
  for (ns in c(5, 25)) {
    ug <- unique(cand$grant_id[tr]); set.seed(k); gf <- setNames(sample(rep(1:4, length.out = length(ug))), ug)
    ii <- gf[cand$grant_id[tr]]; pin <- numeric(length(tr))
    for (j in 1:4) {
      a <- tr[ii != j]; b <- tr[ii == j]
      rf <- ranger(x = X[a, ], y = factor(y[a]), probability = TRUE, num.trees = 300,
                   min.node.size = ns, num.threads = NTH, seed = k)
      pin[ii == j] <- predict(rf, X[b, ], num.threads = NTH)$predictions[, "1"]
    }
    pc <- pmin(pmax(pin, 1e-4), 1 - 1e-4)
    ll <- -mean(y[tr] * log(pc) + (1 - y[tr]) * log(1 - pc))
    if (ll < bl) { bl <- ll; best <- ns }
  }
  rf <- ranger(x = X[tr, ], y = factor(y[tr]), probability = TRUE, num.trees = 500,
               min.node.size = best, num.threads = NTH, seed = 100 + k)
  p[te] <- predict(rf, X[te, ], num.threads = NTH)$predictions[, "1"]
  cat(sprintf("[ranger] fold %d min.node.size %d inner logloss %.4f (%.1f min)\n", k, best, bl,
              as.numeric(difftime(Sys.time(), t0, units = "mins"))))
}
saveRDS(list(p = p, secs = as.numeric(difftime(Sys.time(), t0, units = "secs"))),
        file.path(OUT, "fit_ranger.rds"))
cat("done ranger\n")
