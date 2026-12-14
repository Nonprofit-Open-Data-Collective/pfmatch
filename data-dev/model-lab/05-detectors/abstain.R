# Group-level abstain head on top of round-1 out-of-fold pair scores:
# P(top candidate is right | group summary [+ detectors]), fitted out of fold on the same 5 folds.
# usage: Rscript abstain.R <base: 03 | 01 | 05x | 05r> [write]
suppressPackageStartupMessages(library(data.table)); setDTthreads(3); options(width = 220)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
FD <- "data-dev/model-lab/00-foundation"; OUT <- "data-dev/model-lab/05-detectors"
source(file.path(FD, "eval.R"))
a <- commandArgs(TRUE); base <- a[1]; WRITE <- length(a) > 1 && a[2] == "write"

oof <- switch(base,
  "03" = fread("data-dev/model-lab/03-boosting/oof_predictions.csv", colClasses = list(character = "ein"))[, .(grant_id, ein, p)],
  "01" = fread("data-dev/model-lab/01-logit/oof_predictions.csv", colClasses = list(character = "ein"))[, .(grant_id, ein, p)],
  "05x" = { f <- readRDS(file.path(OUT, "fit_noN_det.rds")); cc <- readRDS(file.path(OUT, "candidates_r2.rds"))
            cc <- merge(cc, fread(file.path(FD, "folds.csv")), by = "grant_id"); setorder(cc, grant_id, -rule_score)
            cc[, .(grant_id, ein = ein_d, p = f$p)] },
  "05r" = readRDS(file.path(OUT, "fit_ridge_det.rds"))$oof)
oof[, ein := sprintf("%09s", ein)]; oof[, ein := gsub(" ", "0", ein)]
cand <- readRDS(file.path(FD, "candidates.rds"))[, .(grant_id, ein = ein_d, label, g_looks_personal, g_flag_individual, g_flag_government, g_rtype)]
oof <- merge(oof, cand, by = c("grant_id", "ein"))
folds <- fread(file.path(FD, "folds.csv")); det <- fread(file.path(OUT, "detectors.csv"))
setorder(oof, grant_id, -p)
G <- oof[, .(top_p = p[1], p2 = if (.N > 1) p[2] else 0, top_right = label[1], n = .N,
             old_person = max(g_looks_personal), old_indiv = max(g_flag_individual), old_gov = max(g_flag_government),
             rt_unknown = as.integer(g_rtype[1] == "other_unknown")), by = grant_id]
G[, `:=`(lg_top = qlogis(pmin(pmax(top_p, 1e-4), 1 - 1e-4)), gap = top_p - p2, ln = log(n))]
G <- merge(merge(G, folds, by = "grant_id"), det, by = "grant_id")

CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ",
          "d_library", "d_gov_agency", "d_public_body", "d_church", "d_pta_state", "d_team_no_booster",
          "d_private_school", "d_support_word", "d_n_hi90", "d_best_cmp")

ridge <- function(X, y, lam = 1) {
  mu <- colMeans(X); sd <- apply(X, 2, sd); sd[sd == 0] <- 1; Z <- cbind(1, sweep(sweep(X, 2, mu), 2, sd, "/"))
  b <- rep(0, ncol(Z)); P <- diag(c(0, rep(lam, ncol(Z) - 1)))
  for (i in 1:50) { p <- plogis(drop(Z %*% b)); W <- p * (1 - p)
    bn <- solve(crossprod(Z, Z * W) + P, crossprod(Z, W * drop(Z %*% b) + y - p)); if (max(abs(bn - b)) < 1e-8) { b <- drop(bn); break }; b <- drop(bn) }
  list(b = b, mu = mu, sd = sd)
}
rpred <- function(m, X) plogis(drop(cbind(1, sweep(sweep(X, 2, m$mu), 2, m$sd, "/")) %*% m$b))

head_oof <- function(feats, lam = 2) {
  P <- numeric(nrow(G)); co <- list()
  for (k in 1:5) { tr <- G$fold != k
    m <- ridge(as.matrix(G[tr, ..feats]), G$top_right[tr], lam); P[!tr] <- rpred(m, as.matrix(G[!tr, ..feats]))
    co[[k]] <- data.table(fold = k, term = c("(Intercept)", feats), beta = m$b) }
  list(P = P, coef = rbindlist(co))
}
to_pairs <- function(P) {               # top row carries P(top right); others keep their order below it
  o <- merge(oof[, .(grant_id, ein, p)], data.table(grant_id = G$grant_id, P = P, top_p = G$top_p), by = "grant_id")
  o[, p2 := ifelse(p >= top_p, P, pmin(p, P) * 0.999)][, .(grant_id, ein, p = p2)]
}
qe <- function(o, v) {
  a <- pf_lab_evaluate(o, label = "05-detectors", variant = v, mode = "free", samples = "all", write = FALSE, B = 50)
  k <- pf_lab_evaluate(o, label = "05-detectors", variant = v, mode = "keep_pick", samples = "all", write = FALSE, B = 50)
  data.table(variant = v, top1 = a$top1_acc[1],
    p95_yes = a[operating_point == "p95", n_yes], p95_wrong = a[operating_point == "p95", wrong_yes], p95_rec = a[operating_point == "p95", recall_auto],
    p90_rec = a[operating_point == "p90", recall_auto],
    util_yes = a[operating_point == "utility", n_yes], util_wrong = a[operating_point == "utility", wrong_yes],
    rej95_no = a[operating_point == "reject95", n_no], rej95_prec = a[operating_point == "reject95", reject_precision],
    keep_p95_yes = k[operating_point == "p95", n_yes], keep_rej95_no = k[operating_point == "reject95", n_no])
}
h0 <- head_oof(CORE); h1 <- head_oof(c(CORE, DETF))
auc <- function(s, y) { r <- rank(s); (sum(r[y == 1]) - sum(y == 1) * (sum(y == 1) + 1) / 2) / (sum(y == 1) * sum(y == 0)) }
cat(sprintf("base %s: AUC(top right) raw top_p %.3f | head core %.3f | head core+detectors %.3f\n", base,
            auc(G$top_p, G$top_right), auc(h0$P, G$top_right), auc(h1$P, G$top_right)))
res <- rbind(qe(oof[, .(grant_id, ein, p)], paste0("base_", base)), qe(to_pairs(h0$P), paste0("abstain_core_", base)),
             qe(to_pairs(h1$P), paste0("abstain_det_", base)))
print(res)
cm <- h1$coef[, .(beta = mean(beta), sd = sd(beta), same_sign = sum(sign(beta) == sign(mean(beta)))), by = term][order(-abs(beta))]
print(cm)
fwrite(cm, file.path(OUT, sprintf("abstain-coef-%s.csv", base)))
G[, `:=`(P_core = h0$P, P_det = h1$P)]; saveRDS(G, file.path(OUT, sprintf("abstain-groups-%s.rds", base)))
if (WRITE) for (v in list(list(h1$P, "abstain_det_"), list(h0$P, "abstain_core_"))) for (md in c("free", "keep_pick"))
  pf_lab_evaluate(to_pairs(v[[1]]), label = "05-detectors", variant = paste0(v[[2]], base), mode = md,
                  n_features = length(if (grepl("det", v[[2]])) c(CORE, DETF) else CORE),
                  notes = sprintf("group abstain head (ridge logit, OOF) on round-1 %s pair scores; %s", base,
                                  if (grepl("det", v[[2]])) "with round-2 detectors (patterns tuned in-sample)" else "no detectors"), write = TRUE)
