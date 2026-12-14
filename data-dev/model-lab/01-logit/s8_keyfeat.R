# KEY-FEATURES.csv from the ridge_all coefficients + sparse stability
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
feat <- setNames(attr(C$X, "feat"), colnames(C$X))
dict <- fread(file.path(FD, "features.csv"))
r <- readRDS(file.path(OUT, "fit_ridge_all.rds"))
st <- fread(file.path(OUT, "sparse_stability_all.csv"))
cf <- r$coefs[col != "(Intercept)", .(weight = mean(beta), sd = sd(beta), sign_folds = sum(sign(beta) == sign(mean(beta)))), by = col][order(-abs(weight))]
cf <- head(cf, 25)
g <- pf_lab_groups(); recov <- g[recoverable == TRUE, grant_id]
res <- rbindlist(lapply(seq_len(nrow(cf)), function(i) {
  cn <- cf$col[i]; v <- X[, cn]; dirn <- sign(cf$weight[i])
  bin <- all(v %in% c(0, 1))
  dt <- data.table(gid, y, v = v * dirn)[gid %in% recov]
  # top precision: groups where the (signed) feature's max is attained by exactly one row; share where it is the true EIN
  tp <- dt[, .(nmax = sum(v == max(v)), hit = y[which.max(v)] == 1 & sum(v == max(v)) == 1, has = any(y == 1)), by = gid][has == TRUE & nmax == 1]
  gl <- all(ave(v, gid, FUN = function(z) max(z) - min(z)) == 0)
  sup <- uniqueN(gid[v != 0])
  prec <- if (bin) round(mean(y[v != 0 & gid %in% recov]), 4) else NA
  data.table(feature = cn, weight = round(cf$weight[i], 4), direction = ifelse(dirn > 0, "+ (supports)", "- (demotes)"),
             support = sup, precision = prec, top_precision = if (gl) NA else round(mean(tp$hit), 3), top_groups = if (gl) NA else nrow(tp), level = ifelse(gl, "group", "pair"),
             sign_stable_folds = cf$sign_folds[i], sparse_folds = st$n_folds[match(cn, st$col)],
             family = dict$family[match(feat[cn], dict$feature)],
             description = paste0(dict$description[match(feat[cn], dict$feature)],
                                  ifelse(grepl("=", cn), paste0(" [level ", sub(".*=", "", cn), "]"), "")))
}))
res[is.na(sparse_folds), sparse_folds := 0L]
fwrite(res, file.path(OUT, "KEY-FEATURES.csv"))
print(res[, !"description"])
