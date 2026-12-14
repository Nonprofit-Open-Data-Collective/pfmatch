setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
cand <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
source("data-dev/model-lab/00-foundation/eval.R")
g <- pf_lab_groups()
cat("rows per grant_id x ein dup:", cand[, .N, by=.(grant_id, ein_d)][N>1, .N], "\n")
g[, pick_right := linkable & rule_pick_d == gt_d & nzchar(rule_pick_d)]
print(g[, .N, by = .(verdict, linkable, recoverable, pick_right, has_pick = nzchar(rule_pick_d))][order(verdict)])
err <- g[!pick_right & (linkable | nzchar(rule_pick_d))]
cat("error groups:", nrow(err), "\n")
cols <- c("rule_score","zip5_eq","city_eq","state_eq","street_full_eq","stnum_state","arm_state","kw_foundation","kw_chapter","kw_booster","kw_friends","sib_added","ein_any_name_exact","tok_despaced_eq","q_n_exact_name_eins","fr_addr_anchor","fr_grantee_prior","fr_same_funder_any","veto_affiliate","veto_legal_form","arm_core_eq","q_core_arm_mix","bmf_foundation")
pk <- cand[rule_pick == 1, c("grant_id","ein_d","name_y", cols), with = FALSE]
pk <- pk[order(-rule_score)][, .SD[1], by = grant_id]
tr <- merge(cand[label == 1], g[, .(grant_id)], by = "grant_id")[, c("grant_id","ein_d","name_y","rank_in_group", cols), with = FALSE][order(-rule_score)][, .SD[1], by = grant_id]
gq <- cand[, .(name_x = name_x[1], n = .N, g_rtype = g_rtype[1], g_ind = g_flag_individual[1], g_gov = g_flag_government[1], g_pers = g_looks_personal[1], q_top = q_top_score[1], q_close = q_n_close[1], q_marg = q_rule_margin[1]), by = grant_id]
e <- merge(err[, .(grant_id, verdict, recoverable, correct_ein, rule_tier)], gq, by = "grant_id", all.x = TRUE)
e <- merge(e, pk, by = "grant_id", all.x = TRUE)
setnames(e, c("ein_d","name_y", cols), c("pick_ein","pick_name", paste0("p_", cols)))
e <- merge(e, tr, by = "grant_id", all.x = TRUE)
setnames(e, c("ein_d","name_y","rank_in_group", cols), c("true_ein","true_name","true_rank", paste0("t_", cols)))
saveRDS(e, "data-dev/model-lab/04-rules/err_frame.rds")
options(width = 250)
fm <- function(v) ifelse(is.na(v), "-", as.character(v))
for (i in seq_len(nrow(e))) { r <- e[i]
  cat(sprintf("%s %s rec=%s rt=%s n=%d rtype=%s ind=%d gov=%d close=%s marg=%.2f\n  X: %s\n  P: %s [%s] sc=%.2f z=%s c=%s st=%s str=%s num=%s arm=%s fdn=%s ch=%s bo=%s sib=%s anyex=%s nex=%s anc=%.1f gp=%.1f sf=%s aff=%s lf=%s core=%s mix=%s bf=%s\n  T: %s [%s] rank=%s sc=%s z=%s c=%s st=%s str=%s num=%s arm=%s fdn=%s anyex=%s anc=%s gp=%s sf=%s\n",
    r$grant_id, r$verdict, r$recoverable, r$rule_tier, r$n, r$g_rtype, r$g_ind, r$g_gov, fm(r$q_close), r$q_marg,
    r$name_x, fm(r$pick_name), fm(r$pick_ein), r$p_rule_score, fm(r$p_zip5_eq), fm(r$p_city_eq), fm(r$p_state_eq), fm(r$p_street_full_eq), fm(r$p_stnum_state), fm(r$p_arm_state), fm(r$p_kw_foundation), fm(r$p_kw_chapter), fm(r$p_kw_booster), fm(r$p_sib_added), fm(r$p_ein_any_name_exact), fm(r$p_q_n_exact_name_eins), r$p_fr_addr_anchor, r$p_fr_grantee_prior, fm(r$p_fr_same_funder_any), fm(r$p_veto_affiliate), fm(r$p_veto_legal_form), fm(r$p_arm_core_eq), fm(r$p_q_core_arm_mix), fm(r$p_bmf_foundation),
    fm(r$true_name), fm(r$true_ein), fm(r$true_rank), fm(r$t_rule_score), fm(r$t_zip5_eq), fm(r$t_city_eq), fm(r$t_state_eq), fm(r$t_street_full_eq), fm(r$t_stnum_state), fm(r$t_arm_state), fm(r$t_kw_foundation), fm(r$t_ein_any_name_exact), fm(round(r$t_fr_addr_anchor,1)), fm(round(r$t_fr_grantee_prior,1)), fm(r$t_fr_same_funder_any)))
}
