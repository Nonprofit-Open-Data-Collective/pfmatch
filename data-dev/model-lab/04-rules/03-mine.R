# 04-rules: rule mining, out of fold (mine on 4 folds, check on the 5th).
#   (a) re-rank : prefer alternative B over the rule pick when cond(B, pick)
#   (b) promote : the rule pick is right when cond          (target precision >= 95%)
#   (c) reject  : no candidate is right when cond           (target precision >= 95%)
# plus shallow rpart trees (cp tuned by rpart's internal 10-fold xval inside the training folds).
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages({library(data.table); library(rpart)}); setDTthreads(3)
OUT <- "data-dev/model-lab/04-rules"
fr <- readRDS(file.path(OUT, "frames.rds")); P <- fr$P; R <- fr$R
set.seed(20261213)
CURATED <- Sys.getenv("CURATED") == "1"
MINSUP_TR <- if (CURATED) 16 else 12   # ~15-20 groups scaled to 4/5 of the data
CUR_RX <- "^(tok_despaced_eq|ein_any_name_exact|ein_legal_eq_x|tok_subset_x|tok_subset_y|zip5_eq|city_eq|state_eq|street_full_eq|stnum_state=equal|stnum_state=conflict|arm_state=.*|kw_foundation=.*|kw_booster=y_only|kw_chapter=y_only|kw_friends=y_only|sib_added|veto_affiliate|veto_legal_form|veto_government|q_core_arm_mix|arm_core_eq|q_core_twin|fr_addr_anchor>0|fr_grantee_prior>0|fr_same_funder_any|fr_same_funder_yes>0|pur_cov>0|txt_has_program|txt_found|q_n_close>=.*|q_rule_margin>=.*|q_top_score>=.*|rule_score>=.*|q_n_exact_name_eins>.*|q_other_exact_while_not|g_flag_individual|g_flag_government|g_looks_personal|g_rtype=.*|bmf_foundation=.*|bmf_log_revenue>=.*|tok_jaccard>=.*|sim_tsort>=.*|tok_idf_cov_min>=.*|pass=.*|q_n_cand_eins>=.*)$"
keep_cur <- function(nm) !CURATED | grepl("^[od]_", nm) | grepl(CUR_RX, sub("^[pc]_", "", nm))

# ---------- exhaustive 1-2 condition rules over binaries (group level) ----------
mine_pairs <- function(X, y, minsup, minprec) {
  X <- X * 1; Xy <- X * y
  F <- crossprod(X); Pp <- crossprod(Xy, X)
  ut <- which(upper.tri(F, diag = TRUE), arr.ind = TRUE)
  d <- data.table(i = ut[, 1], j = ut[, 2], fires = F[ut], pos = Pp[ut])
  d <- d[fires >= minsup]; d[, prec := pos / fires]
  d <- d[prec >= minprec]
  d[, rule := ifelse(i == j, colnames(X)[i], paste(colnames(X)[i], "&", colnames(X)[j]))]
  d[order(-pos, -prec)]
}
fires_of <- function(X, i, j) X[, i] & X[, j]
greedy_set <- function(X, y, cands, target, maxk = 4, min_new = 3) {
  cov <- rep(FALSE, nrow(X)); sel <- list()
  for (r in seq_len(nrow(cands))) {
    f <- fires_of(X, cands$i[r], cands$j[r]); nw <- f & !cov
    if (sum(nw & y) < min_new) next
    u <- cov | f
    if (sum(u & y) / sum(u) < target) next
    cov <- u; sel[[length(sel) + 1]] <- cands[r]
    if (length(sel) >= maxk) break
  }
  rbindlist(sel)
}

gcols <- setdiff(names(P), c("grant_id","fold","linkable","recoverable","pick_right","verdict")); gcols <- gcols[keep_cur(gcols)]; cat("group binaries:", length(gcols), "
")
XP <- as.matrix(P[, ..gcols]); storage.mode(XP) <- "logical"
yPromote <- P$pick_right; yReject <- !P$recoverable

run_group_task <- function(y, minprec, target, task) {
  rows <- list(); setrules <- list(); oof <- rep(FALSE, nrow(P))
  for (k in 1:5) {
    tr <- P$fold != k; te <- P$fold == k
    c1 <- mine_pairs(XP[tr, ], y[tr], MINSUP_TR, minprec)
    s <- greedy_set(XP[tr, ], y[tr], c1, target)
    if (!nrow(s)) { cat(task, "fold", k, ": no rule\n"); next }
    s[, fold := k]
    s[, `:=`(te_fires = sapply(seq_len(.N), function(r) sum(fires_of(XP[te, , drop = FALSE], i[r], j[r]))),
             te_pos   = sapply(seq_len(.N), function(r) sum(fires_of(XP[te, , drop = FALSE], i[r], j[r]) & y[te])))]
    u <- Reduce(`|`, lapply(seq_len(nrow(s)), function(r) fires_of(XP, s$i[r], s$j[r])))
    oof[te] <- u[te]
    setrules[[k]] <- s
  }
  S <- rbindlist(setrules)
  cat(sprintf("\n== %s: OOF union fires %d, right %d, precision %.1f%%\n", task, sum(oof), sum(oof & y), 100 * mean(y[oof])))
  if (nrow(S)) print(S[, .(fold, rule, tr_fires = fires, tr_prec = round(prec, 3), te_fires, te_pos)])
  list(S = S, oof = oof)
}
promote <- run_group_task(yPromote, 0.97, 0.96, "PROMOTE (pick right)")
reject  <- run_group_task(yReject,  0.97, 0.96, "REJECT (nothing right)")

# full-data view of the best promote / reject rules (for the report: per-fold stats of the recurring rules)
full_rule_stats <- function(y, rules) {
  if (!length(rules)) return(NULL)
  rbindlist(lapply(rules, function(rl) {
    parts <- strsplit(rl, " & ", fixed = TRUE)[[1]]
    f <- Reduce(`&`, lapply(parts, function(p) XP[, p]))
    data.table(rule = rl, fold = c(1:5, 0), fires = c(sapply(1:5, function(k) sum(f[P$fold == k])), sum(f)),
               pos = c(sapply(1:5, function(k) sum(f[P$fold == k] & y[P$fold == k])), sum(f & y)))
  }))
}
# ---------- re-rank ----------
rcols <- setdiff(names(R), c("grant_id","fold","pick_right","ein_d","label","alt_score","pick_score","nprank")); rcols <- rcols[keep_cur(rcols)]; cat("rerank binaries:", length(rcols), "
")
XR <- as.matrix(R[, ..rcols]); storage.mode(XR) <- "logical"
yR <- R$label == 1
rr_eval <- function(f, idx) {      # f: logical over rows idx; group-level switch to the best firing alternative
  d <- R[idx][f]
  if (!nrow(d)) return(c(groups = 0, alt_right = 0, pick_lost = 0))
  ch <- d[d[, .I[which.max(alt_score)], by = grant_id]$V1]
  c(groups = nrow(ch), alt_right = sum(ch$label == 1), pick_lost = sum(ch$pick_right))
}
mine_rerank <- function(tr_idx) {
  X <- XR[tr_idx, ] * 1; y <- yR[tr_idx]
  F <- crossprod(X); Pp <- crossprod(X * y, X)
  ut <- which(upper.tri(F, diag = TRUE), arr.ind = TRUE)
  d <- data.table(i = ut[, 1], j = ut[, 2], fires = F[ut], pos = Pp[ut])
  d <- d[pos >= 6 & fires >= MINSUP_TR]; d[, rp := pos / fires]
  d <- d[order(-rp, -pos)][1:min(.N, 400)]
  ev <- t(sapply(seq_len(nrow(d)), function(r) rr_eval(XR[tr_idx, d$i[r]] & XR[tr_idx, d$j[r]], tr_idx)))
  d <- cbind(d, ev); d[, net := alt_right - pick_lost]
  d[, rule := ifelse(i == j, colnames(XR)[i], paste(colnames(XR)[i], "&", colnames(XR)[j]))]
  d[groups >= MINSUP_TR & net >= 3 & alt_right / groups >= 0.5][order(-net, -alt_right)]
}
rr_rules <- list(); rr_oof <- list()
for (k in 1:5) {
  tr_idx <- which(R$fold != k); te_idx <- which(R$fold == k)
  d <- mine_rerank(tr_idx)
  # greedy: sequential application, first firing rule decides
  sel <- list(); done <- character()
  for (r in seq_len(nrow(d))) {
    f <- XR[tr_idx, d$i[r]] & XR[tr_idx, d$j[r]] & !(R$grant_id[tr_idx] %in% done)
    ev <- rr_eval(f, tr_idx)
    if (ev[["alt_right"]] - ev[["pick_lost"]] < 3 || ev[["groups"]] < 8) next
    sel[[length(sel) + 1]] <- d[r]; done <- c(done, unique(R$grant_id[tr_idx][f]))
    if (length(sel) >= 4) break
  }
  s <- rbindlist(sel)
  if (!nrow(s)) { cat("rerank fold", k, ": no rule\n"); next }
  s[, fold := k]
  done <- character(); te_stats <- list()
  for (r in seq_len(nrow(s))) {
    f <- XR[te_idx, s$i[r]] & XR[te_idx, s$j[r]] & !(R$grant_id[te_idx] %in% done)
    ev <- rr_eval(f, te_idx); te_stats[[r]] <- ev
    dd <- R[te_idx][f]
    if (nrow(dd)) { ch <- dd[dd[, .I[which.max(alt_score)], by = grant_id]$V1]
      rr_oof[[length(rr_oof) + 1]] <- ch[, .(grant_id, ein_d, label, pick_right, rule = s$rule[r], fold = k)]
      done <- c(done, ch$grant_id) }
  }
  s <- cbind(s, setnames(as.data.table(do.call(rbind, te_stats)), c("te_groups","te_alt_right","te_pick_lost")))
  rr_rules[[k]] <- s
}
RR <- rbindlist(rr_rules); RRoof <- rbindlist(rr_oof)
cat("\n== RE-RANK rules per fold (train: groups/alt_right/pick_lost; test: same)\n")
print(RR[, .(fold, rule, groups, alt_right, pick_lost, net, te_groups, te_alt_right, te_pick_lost)])
cat(sprintf("OOF re-rank: %d groups switched, %d to the right EIN, %d right picks lost, net %+d\n",
            nrow(RRoof), sum(RRoof$label == 1), sum(RRoof$pick_right), sum(RRoof$label == 1) - sum(RRoof$pick_right)))

# ---------- rpart (shallow, cp tuned inside the training folds) ----------
run_tree <- function(y, task) {
  df <- as.data.frame(XP * 1); names(df) <- make.names(names(df), unique = TRUE)
  oofp <- rep(NA_real_, nrow(P)); trees <- list()
  for (k in 1:5) {
    tr <- P$fold != k
    d <- cbind(y = factor(y[tr]), df[tr, ])
    fit <- rpart(y ~ ., data = d, method = "class",
                 control = rpart.control(maxdepth = 3, minbucket = 15, cp = 0.001, xval = 10))
    ct <- fit$cptable; best <- ct[which.min(ct[, "xerror"]), "CP"]
    fit <- prune(fit, cp = best); trees[[k]] <- fit
    oofp[!tr] <- predict(fit, df[!tr, ], type = "prob")[, "TRUE"]
  }
  cat(sprintf("\n== rpart %s: OOF AUC-ish ranks; leaves by OOF p:\n", task))
  print(data.table(p = round(oofp, 3), y = y)[, .(n = .N, rate = round(mean(y), 3)), by = p][order(-p)])
  list(oofp = oofp, trees = trees)
}
tp <- run_tree(yPromote, "promote")
tj <- run_tree(yReject, "reject")
for (k in 1:5) { cat("\n-- promote tree fold", k, "\n"); print(tp$trees[[k]]) }
for (k in 1:5) { cat("\n-- reject tree fold", k, "\n"); print(tj$trees[[k]]) }

saveRDS(list(promote = promote, reject = reject, RR = RR, RRoof = RRoof, tp = tp, tj = tj,
             promote_full = full_rule_stats(yPromote, unique(promote$S$rule)),
             reject_full = full_rule_stats(yReject, unique(reject$S$rule))), file.path(OUT, if (CURATED) "mined_curated.rds" else "mined.rds"))
