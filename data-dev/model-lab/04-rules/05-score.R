# 04-rules: rule-based scorer ON TOP OF THE CASCADE (starts from rule_score and rule_pick: rule imitation + edits).
# p = tiered: promoted top 0.6 + 0.4*s ; ordinary 0.5*s ; rejected group 0.05*s.  s = rule_score after re-rank edits.
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
OUT <- "data-dev/model-lab/04-rules"
WRITE <- Sys.getenv("WRITE") == "1"
source("data-dev/model-lab/00-foundation/eval.R")
cand <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
fr <- readRDS(file.path(OUT, "frames.rds")); P <- fr$P; R <- fr$R
mc <- readRDS(file.path(OUT, "mined_curated.rds"))
cand[, s := rule_score + 1e-4 * rule_pick]   # ties go to the cascade's own pick
cand[, any_anchor_other := (sum(fr_addr_anchor > 0) - (fr_addr_anchor > 0)) > 0, by = grant_id]
# ---- re-rank edits ----
fixed_rr <- list(
  R1 = R[["c_fr_addr_anchor>0"]] & R[["c_txt_found"]],
  R2 = R[["c_stnum_state=equal"]] & R[["p_stnum_state=conflict"]],
  R3 = R[["c_stnum_state=equal"]] & R[["p_kw_foundation=y_only"]])
apply_fixed <- function(rules) {
  done <- character(); out <- list()
  for (nm in names(rules)) {
    d <- R[rules[[nm]] & !(R$grant_id %in% done)]
    if (!nrow(d)) next
    ch <- d[d[, .I[which.max(alt_score)], by = grant_id]$V1][, rule := nm]
    out[[nm]] <- ch; done <- c(done, ch$grant_id)
  }
  rbindlist(out)
}
rrF <- apply_fixed(fixed_rr)
cat("fixed re-rank rules, per fold (switched groups: alt right / right pick lost):\n")
print(rrF[, .(switched = .N, alt_right = sum(label == 1), pick_lost = sum(pick_right)), by = .(rule, fold)][order(rule, fold)])
print(rrF[, .(switched = .N, alt_right = sum(label == 1), pick_lost = sum(pick_right), net = sum(label == 1) - sum(pick_right)), by = rule])
rrO <- mc$RRoof
build <- function(rr, promote = TRUE, reject = TRUE) {
  c2 <- copy(cand)
  if (!is.null(rr) && nrow(rr)) {
    ps <- c2[rule_pick == 1, .(grant_id, ps = rule_score)]
    sw <- merge(rr[, .(grant_id, ein_d)], ps, by = "grant_id")  # switched alt placed just above the pick
    c2[sw, on = .(grant_id, ein_d), s := i.ps + 0.002]
  }
  c2[, top := seq_len(.N) == which.max(s), by = grant_id]
  # promote P4 on the final top: house number equal, candidate files ORG-TEXT program text, no other candidate anchored
  c2[, prom := promote & top & rule_pick == 1 & stnum_state == "equal" & txt_has_program == 1 & !any_anchor_other]
  # reject J6 (group): >=4 candidates in the tie band, pick revenue < e^11.5, no anchor anywhere
  rj <- c2[rule_pick == 1, .(grant_id, rej = reject & q_n_close >= 4 & bmf_log_revenue < 11.5)]
  anc <- c2[, .(anyanc = any(fr_addr_anchor > 0)), by = grant_id]
  rj <- merge(rj, anc, by = "grant_id"); rj[, rej := rej & !anyanc]
  c2 <- merge(c2, rj[, .(grant_id, rej)], by = "grant_id")
  c2[, p := fifelse(prom, 0.6 + 0.4 * s, fifelse(rej, 0.05 * s, 0.5 * s))]
  c2[, .(grant_id, ein = ein_d, p, prom, rej)]
}
variants <- list(
  rules_rerank_oof      = build(rrO, FALSE, FALSE),
  rules_rerank_fixed    = build(rrF, FALSE, FALSE),
  rules_full_oof        = build(rrO, TRUE, TRUE),
  rules_full_fixed      = build(rrF, TRUE, TRUE),
  rules_promote_only    = build(NULL, TRUE, FALSE))
# rpart promote tree, OOF leaf probability as p of the rule pick (others 0.5*rule_score*0.1)
tp <- mc$tp$oofp; pp <- data.table(grant_id = P$grant_id, tprob = tp)
rp <- merge(cand[, .(grant_id, ein = ein_d, rule_pick, rule_score)], pp, by = "grant_id")
rp[, p := fifelse(rule_pick == 1, tprob, 0.05 * rule_score)]
variants$rpart_promote_tree <- rp[, .(grant_id, ein, p)]
res <- list()
for (v in names(variants)) for (md in c("free", "keep_pick")) {
  r <- pf_lab_evaluate(variants[[v]], label = "04-rules", variant = v, mode = md, write = WRITE,
                       notes = "rule-based on top of the cascade (uses rule_score / rule_pick)")
  res[[paste(v, md)]] <- r
}
RES <- rbindlist(res)
options(width = 250)
print(RES[sample == "all", .(variant, mode, operating_point, t, m, n_yes, wrong_yes, recall_auto, precision, top1_acc, n_no, reject_precision, reject_loss)])
fwrite(variants$rules_full_fixed[, .(grant_id, ein, p)], file.path(OUT, "oof_predictions.csv"))
saveRDS(list(variants = variants, RES = RES, rrF = rrF, rrO = rrO), file.path(OUT, "scores.rds"))
