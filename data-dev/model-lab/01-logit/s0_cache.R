# Build the model matrix once (333 columns: numerics + one-hot factors, constants dropped)
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
D <- load_data(); cand <- D$cand; dict <- D$dict
X <- build_X(cand, dict$feature); cat("X:", dim(X), "\n")
saveRDS(list(X = X, y = cand$label, gid = cand$grant_id, fold = cand$fold, ein = cand$ein_d,
             cand = cand[, .(grant_id, ein_d, label, rule_score, fold, rank_in_group)]), file.path(OUT, "cache_X.rds"))
