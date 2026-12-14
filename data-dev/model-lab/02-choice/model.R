# 02-choice: conditional logit with a NONE alternative, and xgboost ranker + abstain.
# Run: Rscript data-dev/model-lab/02-choice/model.R [write]
# Out of fold by group (folds.csv). Saves every variant's OOF to oof_all.rds.
suppressPackageStartupMessages({ library(data.table); library(xgboost) })
setDTthreads(3)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
OUT <- "data-dev/model-lab/02-choice"
args <- commandArgs(TRUE); WRITE <- "write" %in% args
source("data-dev/model-lab/00-foundation/eval.R")
set.seed(20261213)

cand  <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
folds <- fread("data-dev/model-lab/00-foundation/folds.csv")
cand  <- merge(cand, folds, by = "grant_id")
G0    <- pf_lab_groups()
cand[, label := as.integer(label)]

# ---------------------------------------------------------------- features
yo <- function(f) as.integer(f == "y_only")
cand[, `:=`(kw_booster_y = yo(kw_booster), kw_foundation_y = yo(kw_foundation),
            arm_y = yo(arm_state), kw_chapter_y = yo(kw_chapter), kw_friends_y = yo(kw_friends))]
cand[, anchor_any := as.integer(fr_addr_anchor > 0)]

# candidate utility (small, stable set; within-group variation only)
XC_CORE <- c("cmp_name", "cmp_street", "cmp_city", "cmp_zip5", "state_eq",
             "tok_idf_cov_min", "sim_tsort", "ein_any_name_exact", "ein_legal_eq_x",
             "fr_addr_anchor", "fr_grantee_prior", "fr_same_funder_any",
             "veto", "veto_soft", "veto_legal_form", "sib_added", "kw_booster_y",
             "kw_foundation_y", "arm_y", "q_other_exact_while_not")
XC_RULE <- c(XC_CORE, "rule_score", "q_rule_gap_top")

# group-level NONE utility
grp <- cand[, .(best_cmp_name = max(cmp_name), best_tok = max(tok_idf_cov_min),
                n_name90 = log1p(uniqueN(ein_d[cmp_name >= 0.9])),
                best_zip_name = max(cmp_name * cmp_zip5),
                any_anchor = as.integer(any(fr_addr_anchor > 0)),
                best_prior = max(fr_grantee_prior),
                g_flag_government = g_flag_government[1], g_flag_individual = g_flag_individual[1],
                g_looks_personal = g_looks_personal[1],
                rt_individual = as.integer(g_rtype[1] == "individual"),
                rt_other_unknown = as.integer(g_rtype[1] == "other_unknown"),
                q_n_close = log1p(q_n_close[1]), q_top_score = q_top_score[1],
                q_n_cand_eins = q_n_cand_eins[1], g_n_grants = g_n_grants[1],
                g_n_funders = g_n_funders[1], g_log_dollars = g_log_dollars[1],
                fold = fold[1], has_pos = as.integer(any(label == 1))),
            by = grant_id]
setorder(grp, grant_id)
ZN <- c("g_flag_government", "g_flag_individual", "g_looks_personal", "rt_individual",
        "rt_other_unknown", "best_cmp_name", "best_tok", "n_name90", "best_zip_name",
        "any_anchor", "best_prior", "q_n_close", "q_top_score", "q_n_cand_eins",
        "g_n_grants", "g_n_funders", "g_log_dollars")
setorder(cand, grant_id, rank_in_group)
cand[, gidx := match(grant_id, grp$grant_id)]

# ---------------------------------------------------------------- clogit (hand-rolled ridge softmax)
std_fit <- function(M) { mu <- colMeans(M); sd <- apply(M, 2, sd); sd[!is.finite(sd) | sd == 0] <- 1
  list(mu = mu, sd = sd) }
std_app <- function(M, s) sweep(sweep(M, 2, s$mu), 2, s$sd, "/")

cl_prep <- function(rows, groups, xc) {
  # rows: cand subset; groups: grp subset (same grant_ids)
  g <- match(rows$grant_id, groups$grant_id)
  list(X = as.matrix(rows[, ..xc]), Z = as.matrix(groups[, ..ZN]), g = g,
       y = rows$label, yn = 1L - groups$has_pos, G = nrow(groups))
}
cl_lse <- function(u, un, g, G) {
  m <- pmax(un, vapply(split(u, factor(g, levels = seq_len(G))), function(v) if (length(v)) max(v) else -Inf, 0))
  s <- as.vector(rowsum(exp(u - m[g]), factor(g, levels = seq_len(G)), reorder = TRUE))
  s[is.na(s)] <- 0
  log(s + exp(un - m)) + m
}
cl_fit <- function(d, lambda, sx, sz) {
  X <- std_app(d$X, sx); Z <- cbind(1, std_app(d$Z, sz))
  p <- ncol(X); q <- ncol(Z); fg <- factor(d$g, levels = seq_len(d$G))
  pen <- c(rep(1, p), 0, rep(1, q - 1))
  nll <- function(th) { b <- th[1:p]; gm <- th[(p + 1):(p + q)]
    u <- drop(X %*% b); un <- drop(Z %*% gm); l <- cl_lse(u, un, d$g, d$G)
    -(sum(d$y * u) + sum(d$yn * un) - sum(l)) + lambda / 2 * sum(pen * th^2) }
  gr <- function(th) { b <- th[1:p]; gm <- th[(p + 1):(p + q)]
    u <- drop(X %*% b); un <- drop(Z %*% gm); l <- cl_lse(u, un, d$g, d$G)
    pj <- exp(u - l[d$g]); pn <- exp(un - l)
    c(-drop(crossprod(X, d$y - pj)), -drop(crossprod(Z, d$yn - pn))) + lambda * pen * th }
  o <- optim(rep(0, p + q), nll, gr, method = "BFGS", control = list(maxit = 500))
  list(beta = o$par[1:p], gamma = o$par[(p + 1):(p + q)], sx = sx, sz = sz, conv = o$convergence)
}
cl_pred <- function(fit, d) {
  X <- std_app(d$X, fit$sx); Z <- cbind(1, std_app(d$Z, fit$sz))
  u <- drop(X %*% fit$beta); un <- drop(Z %*% fit$gamma); l <- cl_lse(u, un, d$g, d$G)
  list(p = exp(u - l[d$g]), pnone = exp(un - l), u = u, un = un)
}
cl_ll <- function(pr, d) sum(log(pmax(pr$p[d$y == 1], 1e-12))) + sum(log(pmax(pr$pnone[d$yn == 1], 1e-12)))

cl_cv <- function(xc, lambdas = c(0.3, 3, 30)) {
  out <- list(); coefs <- list(); lam_used <- c()
  for (k in 1:5) {
    tr_g <- grp[fold != k]; te_g <- grp[fold == k]
    tr <- cand[fold != k]; te <- cand[fold == k]
    # inner CV for lambda
    inner <- sapply(lambdas, function(lam) sum(sapply(setdiff(1:5, k), function(j) {
      a <- tr_g[fold != j]; b <- tr_g[fold == j]
      da <- cl_prep(tr[fold != j], a, xc); db <- cl_prep(tr[fold == j], b, xc)
      f <- cl_fit(da, lam, std_fit(da$X), std_fit(da$Z)); cl_ll(cl_pred(f, db), db) })))
    lam <- lambdas[which.max(inner)]; lam_used[k] <- lam
    d <- cl_prep(tr, tr_g, xc); f <- cl_fit(d, lam, std_fit(d$X), std_fit(d$Z))
    dt <- cl_prep(te, te_g, xc); pr <- cl_pred(f, dt)
    out[[k]] <- data.table(grant_id = te$grant_id, ein = te$ein_d, p = pr$p, u = pr$u,
                           pnone = pr$pnone[dt$g], label = te$label)
    coefs[[k]] <- data.table(fold = k, term = c(xc, "NONE_intercept", paste0("NONE:", ZN)),
                             coef = c(f$beta, f$gamma))
  }
  list(oof = rbindlist(out), coefs = rbindlist(coefs), lambda = lam_used)
}

# ---------------------------------------------------------------- xgboost ranker + abstain
excl <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign", "g_has_street",
          "geo_zip9", "veto_forprofit", "veto_roman", "pass")
dict <- fread("data-dev/model-lab/00-foundation/features.csv")
feat_all <- intersect(dict[!grepl("^not built", source) & !feature %in% excl, feature], names(cand))
MM <- model.matrix(~ . - 1, data = cand[, ..feat_all])
colnames(MM) <- make.names(colnames(MM))
XGB_P <- list(objective = "rank:pairwise", eta = 0.05, max_depth = 4, min_child_weight = 2,
              subsample = 0.8, colsample_bytree = 0.6, lambda = 2, nthread = 3,
              eval_metric = "ndcg@1")
rank_fit <- function(idx, obj = "rank:pairwise", nr = 250) {
  # idx: rows of cand (already sorted by grant_id) -- only groups with a positive carry pairs
  keep <- idx[cand$grant_id[idx] %in% grp[has_pos == 1, grant_id]]
  dm <- xgb.DMatrix(MM[keep, , drop = FALSE], label = cand$label[keep],
                    group = as.integer(rle(cand$grant_id[keep])$lengths))
  pp <- XGB_P; pp$objective <- obj
  xgb.train(pp, dm, nrounds = nr, verbose = 0)
}
rank_pred <- function(bst, idx) predict(bst, xgb.DMatrix(MM[idx, , drop = FALSE]))

# group summary of a score vector over rows idx
grp_summ <- function(idx, s) {
  d <- data.table(grant_id = cand$grant_id[idx], ein = cand$ein_d[idx], s = s, label = cand$label[idx])
  d[, sh := exp(s - max(s)) / sum(exp(s - max(s))), by = grant_id]
  setorder(d, grant_id, -s)
  gs <- d[, .(s1 = s[1], gap = if (.N > 1) s[1] - s[2] else 5, share1 = sh[1],
              top_right = label[1], any_right = max(label)), by = grant_id]
  list(rows = d, gs = merge(gs, grp[, c("grant_id", ZN), with = FALSE], by = "grant_id"))
}
# ridge logistic via IRLS
ridge_logit <- function(X, y, lambda = 1) {
  s <- std_fit(X); Xs <- cbind(1, std_app(X, s)); b <- rep(0, ncol(Xs)); pen <- c(0, rep(lambda, ncol(Xs) - 1))
  for (it in 1:50) { eta <- drop(Xs %*% b); mu <- plogis(eta); w <- pmax(mu * (1 - mu), 1e-6)
    bn <- solve(crossprod(Xs, Xs * w) + diag(pen), crossprod(Xs, w * eta + (y - mu)))
    if (max(abs(bn - b)) < 1e-8) { b <- drop(bn); break }; b <- drop(bn) }
  list(b = b, s = s, terms = colnames(X))
}
ridge_pred <- function(f, X) plogis(drop(cbind(1, std_app(X[, f$terms, drop = FALSE], f$s)) %*% f$b))

AB_FULL  <- c("s1", "gap", "share1", ZN)
AB_NOGAP <- c("s1", ZN)
rank_abstain_cv <- function(obj = "rank:pairwise", ab_terms = AB_FULL, target = "top_right") {
  out <- list(); abco <- list()
  for (k in 1:5) {
    tr_idx <- which(cand$fold != k); te_idx <- which(cand$fold == k)
    # inner OOF ranker scores on the training folds -> abstain training data
    inner <- rbindlist(lapply(setdiff(1:5, k), function(j) {
      b <- rank_fit(which(cand$fold != k & cand$fold != j), obj)
      ii <- which(cand$fold == j); grp_summ(ii, rank_pred(b, ii))$gs }))
    ab <- ridge_logit(as.matrix(inner[, ..ab_terms]), inner[[target]], lambda = 1)
    bst <- rank_fit(tr_idx, obj)
    S <- grp_summ(te_idx, rank_pred(bst, te_idx))
    S$gs[, p_top := ridge_pred(ab, as.matrix(S$gs[, ..ab_terms]))]
    r <- merge(S$rows, S$gs[, .(grant_id, s1, p_top)], by = "grant_id")
    r[, p := p_top * exp(s - s1)]   # = p_top on the top row, smaller below
    out[[k]] <- r[, .(grant_id, ein, p, u = s, label, p_top)]
    abco[[k]] <- data.table(fold = k, term = c("(Intercept)", ab_terms), coef = ab$b)
  }
  list(oof = rbindlist(out), coefs = rbindlist(abco))
}

# ---------------------------------------------------------------- run
ev <- function(oof, v, nf, sec, notes = "", write = FALSE) {
  o <- oof[, .(grant_id, ein, p)]
  a <- pf_lab_evaluate(o, label = "02-choice", variant = v, mode = "free", n_features = nf,
                       fit_seconds = sec, notes = notes, write = write)
  b <- pf_lab_evaluate(o, label = "02-choice", variant = v, mode = "keep_pick", n_features = nf,
                       fit_seconds = sec, notes = notes, write = write)
  r <- rbind(a, b); attr(r, "grid_free") <- attr(a, "grid"); r
}
show <- function(r) print(r[sample == "all", .(variant, mode, operating_point, t = signif(t, 3), m,
  t_reject = signif(t_reject, 3), n_yes, n_no, recall_auto, precision, wrong_yes, top1_acc,
  reject_precision, reject_loss, specificity)])

if (exists("PF_DEFS_ONLY")) stop("defs loaded")
res <- list(); fits <- list()
t0 <- Sys.time(); fits$clogit_core <- cl_cv(XC_CORE); s1 <- as.numeric(Sys.time() - t0, units = "secs")
cat("clogit_core lambdas:", fits$clogit_core$lambda, "\n")
t0 <- Sys.time(); fits$clogit_rule <- cl_cv(XC_RULE); s2 <- as.numeric(Sys.time() - t0, units = "secs")
cat("clogit_rule lambdas:", fits$clogit_rule$lambda, "\n")
t0 <- Sys.time(); fits$rank_pw_abstain <- rank_abstain_cv("rank:pairwise", AB_FULL); s3 <- as.numeric(Sys.time() - t0, units = "secs")
t0 <- Sys.time(); fits$rank_pw_abstain_nogap <- rank_abstain_cv("rank:pairwise", AB_NOGAP); s4 <- as.numeric(Sys.time() - t0, units = "secs")
t0 <- Sys.time(); fits$rank_ndcg_abstain <- rank_abstain_cv("rank:ndcg", AB_FULL); s5 <- as.numeric(Sys.time() - t0, units = "secs")

# clogit -> reject score: top row carries 1 - P(NONE) scaled by its share among candidates
for (v in c("clogit_core", "clogit_rule")) {
  o <- copy(fits[[v]]$oof)
  o[, p_cand := p / sum(p), by = grant_id]
  o[, p := fifelse(p == max(p), 1 - pnone, p), by = grant_id]   # top row = P(some candidate)
  fits[[paste0(v, "_pany")]] <- list(oof = o)
}
secs <- c(clogit_core = s1, clogit_rule = s2, rank_pw_abstain = s3, rank_pw_abstain_nogap = s4,
          rank_ndcg_abstain = s5, clogit_core_pany = s1, clogit_rule_pany = s2)
nfs <- c(clogit_core = length(XC_CORE) + length(ZN), clogit_rule = length(XC_RULE) + length(ZN),
         rank_pw_abstain = ncol(MM) + length(AB_FULL), rank_pw_abstain_nogap = ncol(MM) + length(AB_NOGAP),
         rank_ndcg_abstain = ncol(MM) + length(AB_FULL),
         clogit_core_pany = length(XC_CORE) + length(ZN), clogit_rule_pany = length(XC_RULE) + length(ZN))
for (v in names(fits)) { res[[v]] <- ev(fits[[v]]$oof, v, nfs[[v]], round(secs[[v]], 1)); show(res[[v]]) }

# margin-gate question: recall at p95/p90 with m = 0 vs best m (free mode grid)
mg <- rbindlist(lapply(names(res), function(v) {
  G <- attr(res[[v]], "grid_free")[sample == "all"]
  rbindlist(lapply(c(95, 90), function(lev) G[!is.na(precision) & precision >= lev - 1e-9,
    .(best_recall = max(recall_auto)), by = m][, `:=`(variant = v, level = lev)]))
}))
cat("\nmargin gate (free mode, recall_auto at precision level by m):\n")
print(dcast(mg, variant + level ~ m, value.var = "best_recall"))

saveRDS(list(fits = fits, res = res, grp = grp, margin = mg, XC_CORE = XC_CORE, XC_RULE = XC_RULE, ZN = ZN,
             MMcols = colnames(MM)), file.path(OUT, "oof_all.rds"))
cat("done\n")
