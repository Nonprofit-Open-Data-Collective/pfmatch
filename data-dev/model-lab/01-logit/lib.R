# 01-logit shared helpers
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setDTthreads(3); options(width = 250)
ROOT <- "C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"
setwd(ROOT)
FD <- "data-dev/model-lab/00-foundation"
OUT <- "data-dev/model-lab/01-logit"
source(file.path(FD, "eval.R"))

CONST <- c("placeholder_y","dba_eq_legal_x","zip9_eq","bmf_found","g_is_foreign",
           "g_has_street","geo_zip9","veto_forprofit","veto_roman")
RULE_DERIVED_J <- c("q_rule_rank","q_rule_gap_top","q_rule_margin","q_top_score")

load_data <- function() {
  cand <- readRDS(file.path(FD, "candidates.rds"))
  folds <- fread(file.path(FD, "folds.csv"))
  cand <- merge(cand, folds, by = "grant_id")
  dict <- fread(file.path(FD, "features.csv"))
  dict <- dict[feature %in% names(cand) & !feature %in% CONST]
  list(cand = cand, dict = dict)
}

# model matrix: numerics as is, factors one-hot (all levels, drop rare <15 rows)
# returns matrix with attr "feat" = source feature for each column
build_X <- function(cand, feats) {
  cols <- list(); src <- character()
  for (f in feats) {
    x <- cand[[f]]
    if (is.factor(x) || is.character(x)) {
      x <- factor(x); tb <- table(x)
      lv <- names(tb)[tb >= 15]
      if (length(lv) < 2) next
      lv <- lv[-which.max(tb[lv])]          # drop the modal level as reference
      for (l in lv) { cols[[paste0(f, "=", l)]] <- as.numeric(x == l); src <- c(src, f) }
    } else {
      x <- as.numeric(x)
      if (length(unique(x)) < 2) next
      cols[[f]] <- x; src <- c(src, f)
    }
  }
  X <- do.call(cbind, cols); attr(X, "feat") <- src; X
}

# per-group gap to group max for the given columns
add_gaps <- function(X, gid, cols) {
  G <- sapply(cols, function(cn) { v <- X[, cn]; v - ave(v, gid, FUN = max) })
  colnames(G) <- paste0("gap_", cols)
  src <- c(attr(X, "feat"), cols)
  X <- cbind(X, G); attr(X, "feat") <- src; X
}

# row weights: positives 1; negatives so each group's negatives sum to at most cap
row_w <- function(y, gid, cap = 30) {
  n <- ave(rep(1, length(gid)), gid, FUN = sum)
  ifelse(y == 1, 1, pmin(1, cap / n))
}

standardize <- function(Xtr, Xte) {
  mu <- colMeans(Xtr); sd <- sqrt(pmax(colMeans(Xtr^2) - mu^2, 0))
  keep <- sd > 1e-9
  list(tr = sweep(sweep(Xtr[, keep, drop = FALSE], 2, mu[keep]), 2, sd[keep], "/"),
       te = sweep(sweep(Xte[, keep, drop = FALSE], 2, mu[keep]), 2, sd[keep], "/"),
       keep = keep)
}


# ---- hand-rolled penalized logistic regression (no glmnet) --------------------
# objective: (1/sum w) * sum w * logloss + lambda * ((1-alpha)/2 ||b||^2 + alpha ||b||_1)
# intercept unpenalized; X assumed standardized.
sigm <- function(z) 1 / (1 + exp(-z))
fit_ridge <- function(X, y, w, lambda, b0 = NULL, maxit = 50, tol = 1e-6) {
  sw <- sum(w); Z <- cbind(1, X); p <- ncol(Z)
  b <- if (is.null(b0)) c(qlogis(max(1e-4, sum(w * y) / sw)), rep(0, p - 1)) else b0
  pen <- c(0, rep(lambda, p - 1))
  obj <- function(eta, b) { sum(w * (log1p(exp(-abs(eta))) + pmax(eta, 0) - y * eta)) / sw + sum(pen * b^2) / 2 }
  eta <- drop(Z %*% b); f <- obj(eta, b)
  for (it in 1:maxit) {
    mu <- sigm(eta); v <- w * mu * (1 - mu) / sw
    g <- drop(crossprod(Z, w * (mu - y))) / sw + pen * b
    H <- crossprod(Z, Z * v); diag(H) <- diag(H) + pen + 1e-8
    step <- solve(H, g); a <- 1
    repeat {
      bn <- b - a * step; en <- drop(Z %*% bn); fn <- obj(en, bn)
      if (fn <= f + 1e-12 || a < 1e-4) break
      a <- a / 2
    }
    conv <- abs(f - fn) < tol * (abs(f) + 1e-8) || max(abs(a * step)) < 1e-6
    b <- bn; eta <- en; f <- fn
    if (conv) break
  }
  list(b = b, lambda = lambda, alpha = 0, iter = it)
}
fit_enet <- function(X, y, w, lambda, alpha, b0 = NULL, maxit = 3000, tol = 1e-7) {
  if (alpha == 0) return(fit_ridge(X, y, w, lambda, b0))
  sw <- sum(w); Z <- cbind(1, X); p <- ncol(Z)
  b <- if (is.null(b0)) c(qlogis(max(1e-4, sum(w * y) / sw)), rep(0, p - 1)) else b0
  # Lipschitz: 0.25 * eigmax(Z' W Z / sw) via power iteration
  v <- rnorm(p); for (i in 1:30) { v <- drop(crossprod(Z, w * drop(Z %*% v))) / sw; ev <- sqrt(sum(v^2)); v <- v / ev }
  L <- 0.25 * ev + lambda * (1 - alpha); st <- 1 / L
  l1 <- c(0, rep(lambda * alpha, p - 1)); l2 <- c(0, rep(lambda * (1 - alpha), p - 1))
  zb <- b; tk <- 1
  for (it in 1:maxit) {
    mu <- sigm(drop(Z %*% zb))
    g <- drop(crossprod(Z, w * (mu - y))) / sw + l2 * zb
    u <- zb - st * g
    bn <- sign(u) * pmax(abs(u) - st * l1, 0)
    tn <- (1 + sqrt(1 + 4 * tk^2)) / 2
    zb <- bn + ((tk - 1) / tn) * (bn - b)
    d <- max(abs(bn - b)); b <- bn; tk <- tn
    if (d < tol) break
  }
  list(b = b, lambda = lambda, alpha = alpha, iter = it)
}
fit_pl <- function(X, y, w, lambda, alpha = 0, b0 = NULL) fit_enet(X, y, w, lambda, alpha, b0)
pred_pl <- function(m, X) sigm(drop(cbind(1, X) %*% m$b))

# training subsample: per group keep the top `keep_top` rows by rule_score rank,
# a random `keep_rand` of the rest, and the positive. Negative weights cap each group at `cap`.
train_rows <- function(rank, y, gid, keep_top = 60, keep_rand = 20, seed = 1) {
  set.seed(seed)
  keep <- rank <= keep_top | y == 1
  rest <- which(!keep)
  if (length(rest)) {
    rg <- split(rest, gid[rest])
    keep[unlist(lapply(rg, function(ix) if (length(ix) <= keep_rand) ix else sample(ix, keep_rand)))] <- TRUE
  }
  keep
}
wlogloss <- function(p, y, w) { p <- pmin(pmax(p, 1e-9), 1 - 1e-9); -sum(w * (y * log(p) + (1 - y) * log(1 - p))) / sum(w) }

# group top1 among linkable (positive-containing) groups + NONE-groups max p
top1 <- function(p, y, gid) {
  dt <- data.table(p, y, gid)[order(gid, -p)]
  dt[, .(has = any(y == 1), hit = y[1] == 1), by = gid][has == TRUE, mean(hit)]
}

# inner CV over a grid (rows already the training subsample); returns logloss and top1
tune_inner <- function(X, y, w, gid, ifold, grid) {
  res <- list()
  for (k in sort(unique(ifold))) {
    tr <- ifold != k; s <- standardize(X[tr, ], X[!tr, ])
    b0 <- NULL
    for (i in order(-grid$lambda)) {        # warm start from strong to weak
      m <- fit_pl(s$tr, y[tr], w[tr], grid$lambda[i], grid$alpha[i], b0 = if (grid$alpha[i] == 0) NULL else b0)
      b0 <- m$b; p <- pred_pl(m, s$te)
      res[[length(res) + 1]] <- data.table(k = k, lambda = grid$lambda[i], alpha = grid$alpha[i],
        ll = wlogloss(p, y[!tr], w[!tr]), top1 = top1(p, y[!tr], gid[!tr]))
    }
  }
  rbindlist(res)[, .(ll = mean(ll), top1 = mean(top1)), by = .(lambda, alpha)]
}

# full outer OOF run. rank = rule-score rank in group (for the training subsample).
run_oof <- function(X, y, gid, fold, ein, rank, grid = NULL, lambda = 1e-3, alpha = 0,
                    cap = 30, verbose = TRUE) {
  p <- rep(NA_real_, length(y)); coefs <- list(); chosen <- list()
  for (k in 1:5) {
    tr <- fold != k
    keep <- tr & train_rows(rank, y, gid, seed = k)
    w <- row_w(y[keep], gid[keep], cap)
    if (!is.null(grid) && nrow(grid) > 1) {
      ug <- unique(gid[keep]); set.seed(100 + k)
      gf <- setNames(sample(rep(1:4, length.out = length(ug))), ug)
      tu <- tune_inner(X[keep, ], y[keep], w, gid[keep], gf[gid[keep]], grid)
      b <- tu[which.min(ll)]; lam <- b$lambda; al <- b$alpha
      chosen[[k]] <- cbind(fold = k, tu)
    } else { lam <- lambda; al <- alpha }
    s <- standardize(X[keep, ], X[!tr, ])
    m <- fit_pl(s$tr, y[keep], w, lam, al)
    p[!tr] <- pred_pl(m, s$te)
    coefs[[k]] <- data.table(fold = k, col = c("(Intercept)", colnames(s$tr)),
                             beta = m$b, lambda = lam, alpha = al)
    if (verbose) cat(sprintf("  fold %d lambda=%g alpha=%g nz=%d top1=%.3f\n", k, lam, al,
                             sum(m$b[-1] != 0), top1(p[!tr], y[!tr], gid[!tr])))
  }
  list(oof = data.table(grant_id = gid, ein = ein, p = p), coefs = rbindlist(coefs),
       chosen = rbindlist(chosen))
}

# quick summary from the evaluator without writing
quick_eval <- function(oof, variant) {
  a <- pf_lab_evaluate(oof, label = "01-logit", variant = variant, mode = "free", samples = "all", write = FALSE, B = 50)
  b <- pf_lab_evaluate(oof, label = "01-logit", variant = variant, mode = "keep_pick", samples = "all", write = FALSE, B = 50)
  data.table(variant = variant, top1 = a$top1_acc[1],
             free_p95_rec = a[operating_point == "p95", recall_auto], free_p95_n = a[operating_point == "p95", n_yes],
             free_p90_rec = a[operating_point == "p90", recall_auto], free_p90_n = a[operating_point == "p90", n_yes],
             free_util_rec = a[operating_point == "utility", recall_auto], free_util_wrong = a[operating_point == "utility", wrong_yes],
             free_rej95_n = a[operating_point == "reject95", n_no],
             keep_p95_rec = b[operating_point == "p95", recall_auto], keep_p90_rec = b[operating_point == "p90", recall_auto],
             keep_rej95_n = b[operating_point == "reject95", n_no])
}
