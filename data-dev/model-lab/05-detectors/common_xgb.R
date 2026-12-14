# 03-boosting: shared setup (data, feature sets, design matrix, tuned OOF fit)
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
setDTthreads(3)
OUT <- "data-dev/model-lab/05-detectors"
NTH <- 3

cand  <- readRDS("data-dev/model-lab/05-detectors/candidates_r2.rds"); setDT(cand)
folds <- fread("data-dev/model-lab/00-foundation/folds.csv")
dict  <- fread("data-dev/model-lab/00-foundation/features.csv")
cand  <- merge(cand, folds, by = "grant_id")
setorder(cand, grant_id, -rule_score)

CONST <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign",
           "g_has_street", "geo_zip9", "veto_forprofit", "veto_roman")
built <- dict[!grepl("^not built", source) & !grepl("[*]", feature), .(feature, family)]
built <- built[feature %in% names(cand) & !feature %in% CONST]
FEAT_ALL <- built$feature
# cascade outputs: family N (incl. rule_score, pass) + J features derived from the rule score
RULE_J <- c("q_rule_rank", "q_rule_gap_top", "q_rule_margin", "q_top_score", "q_n_close")
FEAT_NON <- setdiff(FEAT_ALL, c(built[family == "N", feature], RULE_J))

# one-hot design matrix (all levels), numeric otherwise; column -> source feature map
design <- function(dt, feats) {
  cols <- list(); src <- character()
  for (f in feats) {
    v <- dt[[f]]
    if (is.factor(v) || is.character(v)) {
      v <- factor(v); lv <- levels(v)
      if (length(lv) < 2) next
      for (l in lv) { nm <- paste0(f, ".", l); cols[[nm]] <- as.numeric(v == l); src[nm] <- f }
    } else if (is.logical(v)) { cols[[f]] <- as.numeric(v); src[f] <- f }
    else { cols[[f]] <- as.numeric(v); src[f] <- f }
  }
  X <- do.call(cbind, cols); colnames(X) <- names(cols)
  keep <- apply(X, 2, function(z) length(unique(z)) > 1)
  X <- X[, keep, drop = FALSE]
  attr(X, "src") <- src[colnames(X)]
  X
}

# monotone directions by design-matrix column name
mono_dir <- function(cn) {
  up <- c("^tok_jaccard$", "^tok_cov_", "^tok_idf_cov_", "^tok_fuzzy_cov$", "^tok_despaced_eq$",
          "^tok_rarest_", "^sim_(jw|lv|cos3|lcs|tsort|raw_jw|soundex_cov)$", "^shared_idf_sum$",
          "^cmp_", "^zip5_eq$", "^zip3_eq$", "^city_eq$", "^city_jw$", "^state_eq$",
          "^street_full_eq$", "^stname_sim$", "^fr_addr_anchor$", "^fr_grantee_prior$",
          "^fr_same_funder_", "^ein_any_name_exact$", "^ein_legal_eq_x$", "^ein_any_city_match$",
          "^rule_score$", "^geo_(state|zip5|zip3|stnum)$", "^stnum_state[.]equal$",
          "^num_state[.]equal$", "^arm_core_eq$")
  dn <- c("^veto", "^tok_unshared_", "^sib_added$", "^q_other_exact_while_not$",
          "^q_n_other_exact_name$", "^q_rule_rank$", "^q_rule_gap_top$",
          "^(num|dir|stnum|ord)_state[.]conflict$", "^kw_booster[.]y_only$",
          "^kw_friends[.]y_only$")
  d <- integer(length(cn))
  for (p in up) d[grepl(p, cn)] <- 1L
  for (p in dn) d[grepl(p, cn)] <- -1L
  d
}

BASE <- list(objective = "binary:logistic", eval_metric = "logloss", tree_method = "hist",
             subsample = 0.8, colsample_bytree = 0.5, lambda = 1, nthread = NTH)
GRID <- CJ(max_depth = c(2L, 3L, 4L), eta = c(0.05, 0.15), min_child_weight = c(1, 5))

# inner CV inside the training folds (by group); returns best config + nrounds
tune_inner <- function(X, y, grp, mono = NULL, grid = GRID, seed = 1) {
  ug <- unique(grp); set.seed(seed)
  gf <- setNames(sample(rep(1:4, length.out = length(ug))), ug)
  fl <- split(seq_along(y), gf[grp])
  d <- xgb.DMatrix(X, label = y, nthread = NTH)
  res <- rbindlist(lapply(seq_len(nrow(grid)), function(i) {
    p <- c(BASE, as.list(grid[i]))
    if (!is.null(mono)) p$monotone_constraints <- mono
    set.seed(seed)
    cv <- xgb.cv(params = p, data = d, nrounds = 1500, folds = fl,
                 early_stopping_rounds = 40, verbose = 0)
    bi <- cv$early_stop$best_iteration
    data.table(grid[i], nrounds = bi,
               logloss = cv$evaluation_log$test_logloss_mean[bi],
               train_logloss = cv$evaluation_log$train_logloss_mean[bi])
  }))
  res[order(logloss)]
}

# full OOF run: outer 5 folds, inner tuning, OOF p + OOF SHAP + train-fold p
run_oof <- function(feats, monotone = FALSE, grid = GRID, shap = TRUE, tag = "") {
  X <- design(cand, feats); src <- attr(X, "src")
  mono <- if (monotone) mono_dir(colnames(X)) else NULL
  y <- cand$label; p <- numeric(nrow(cand)); ptr <- rep(NA_real_, nrow(cand))
  S <- if (shap) matrix(0, nrow(cand), ncol(X) + 1) else NULL
  tun <- list(); t0 <- Sys.time(); ptrain <- list()
  for (k in 1:5) {
    tr <- which(cand$fold != k); te <- which(cand$fold == k)
    tn <- tune_inner(X[tr, ], y[tr], cand$grant_id[tr], mono, grid, seed = k)
    b <- tn[1]
    prm <- c(BASE, list(max_depth = b$max_depth, eta = b$eta, min_child_weight = b$min_child_weight))
    if (!is.null(mono)) prm$monotone_constraints <- mono
    set.seed(100 + k)
    dtr <- xgb.DMatrix(X[tr, ], label = y[tr], nthread = NTH)
    bst <- xgb.train(params = prm, data = dtr, nrounds = b$nrounds, verbose = 0)
    dte <- xgb.DMatrix(X[te, ], nthread = NTH)
    p[te] <- predict(bst, dte)
    ptrain[[k]] <- data.table(fold_out = k, row = tr, p = predict(bst, dtr))
    if (shap) S[te, ] <- predict(bst, dte, predcontrib = TRUE)
    tun[[k]] <- cbind(fold = k, tn)
    cat(sprintf("[%s] fold %d: depth %d eta %.2f mcw %g nrounds %d inner logloss %.4f (%s)\n",
                tag, k, b$max_depth, b$eta, b$min_child_weight, b$nrounds, b$logloss,
                format(round(difftime(Sys.time(), t0, units = "mins"), 1))))
  }
  if (shap) colnames(S) <- c(colnames(X), "BIAS")
  list(p = p, shap = S, tune = rbindlist(tun), ptrain = rbindlist(ptrain),
       cols = colnames(X), src = src, mono = mono,
       secs = as.numeric(difftime(Sys.time(), t0, units = "secs")))
}

oof_dt <- function(p) cand[, .(grant_id, ein = ein_d, p = p)]

# round 2: detector columns (group level)
DET <- setdiff(names(fread("data-dev/model-lab/05-detectors/detectors.csv", nrows = 1)), "grant_id")
