# Problem map, case lists, key features for the chosen best variant. Usage: s6_map.R <fit-file> <variant-name>
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
a <- commandArgs(TRUE); fitf <- a[1]; vname <- a[2]
r <- readRDS(file.path(OUT, fitf)); oof <- r$oof
cand <- readRDS(file.path(FD, "candidates.rds"))
g <- pf_lab_groups()
sink(file.path(OUT, sprintf("map_%s.txt", vname)))
cat("=== problem map for", vname, "===\n")
# operating points from the evaluator (all sample)
ev <- pf_lab_evaluate(oof, label = "01-logit", variant = vname, mode = "free", samples = "all", write = FALSE, B = 200)
evk <- pf_lab_evaluate(oof, label = "01-logit", variant = vname, mode = "keep_pick", samples = "all", write = FALSE, B = 200)
print(ev[, .(operating_point, t, m, t_reject, n_yes, n_no, recall_auto, precision, precision_lo, wrong_yes, top1_acc, reject_precision, reject_loss)])
print(evk[, .(operating_point, t, t_reject, n_yes, n_no, recall_auto, precision, wrong_yes, reject_precision, reject_loss)])
op <- ev[operating_point == "p90"]; opr <- ev[operating_point == "reject95"]
d <- pf_lab_decisions(oof, mode = "free", t = op$t, m = op$m, t_reject = opr$t_reject)
d[, cls := fifelse(!linkable, "NONE", fifelse(!recoverable, "never_retrieved", "recoverable"))]
inshort <- unique(cand[label == 1, grant_id])
d[cls == "recoverable" & !grant_id %in% inshort, cls := "recoverable_outside_shortlist"]
d[, casc_right := linkable & rule_pick_d == gt_d]
cat("\n-- by problem region (free mode; YES at p90 point t=", op$t, " m=", op$m, "; NO at reject95 t_reject=", opr$t_reject, ")\n")
print(d[, .(n = .N, model_top1 = sum(correct), cascade_top1 = sum(casc_right),
            model_only = sum(correct & !casc_right), cascade_only = sum(!correct & casc_right),
            YES = sum(tier == "YES"), YES_wrong = sum(tier == "YES" & !correct), NO = sum(tier == "NO"),
            p1_median = round(median(p1, na.rm = TRUE), 3), p1_q90 = round(quantile(p1, .9, na.rm = TRUE), 3)), by = cls])
# NONE separability: AUC of p1 for NONE vs linkable
auc <- function(s, pos) { r <- rank(s); n1 <- sum(pos); n0 <- sum(!pos); (sum(r[pos]) - n1 * (n1 + 1) / 2) / (n1 * n0) }
dd <- d[!is.na(p1)]
cat(sprintf("\nAUC of p1: recoverable vs not-recoverable (NONE + never retrieved) = %.3f; NONE vs linkable = %.3f\n",
            auc(dd$p1, dd$cls %like% "recoverable$"), auc(dd$p1, dd$linkable)))
# pair features of the pick and the truth
cf <- cand[, .(grant_id, ein_d, name_x, name_y, kw_foundation, arm_state, sib_added, cmp_name, rule_score,
               q_n_exact_name_eins, q_n_close, fr_addr_anchor, label)]
d <- merge(d, cf[, .(grant_id, pick = ein_d, pick_name = name_y, grant_name = name_x, pick_kwf = kw_foundation,
                     pick_arm = arm_state, pick_sib = sib_added, q_exact = q_n_exact_name_eins, q_close = q_n_close)],
           by = c("grant_id", "pick"), all.x = TRUE)
d <- merge(d, cf[, .(grant_id, rule_pick_d = ein_d, casc_name = name_y, casc_kwf = kw_foundation, casc_arm = arm_state)],
           by = c("grant_id", "rule_pick_d"), all.x = TRUE)
d <- merge(d, cf[label == 1, .(grant_id, true_name = name_y, true_kwf = kw_foundation, true_arm = arm_state, true_rank_score = rule_score)],
           by = "grant_id", all.x = TRUE)
gq <- cand[, .(q_exact_g = max(q_n_exact_name_eins), q_close_g = max(q_n_close), gname = name_x[1]), by = grant_id]
d <- merge(d, gq, by = "grant_id", all.x = TRUE)
# arm / foundation confusion: truth and a competitor differ in arm/foundation word
d[, fnd_conf := cls == "recoverable" & ((!is.na(pick_kwf) & pick_kwf != true_kwf) | (!is.na(casc_kwf) & casc_kwf != true_kwf) |
                                       (!is.na(pick_arm) & pick_arm != true_arm) | (!is.na(casc_arm) & casc_arm != true_arm))]
cat("\n-- arm / foundation confusions (recoverable groups where the model or cascade pick differs from the truth in foundation word or arm state)\n")
print(d[fnd_conf == TRUE, .(n = .N, model_right = sum(correct), cascade_right = sum(casc_right))])
print(d[cls == "recoverable" & !correct, .N, by = .(pick_kwf_vs_true = paste(pick_kwf, "->", true_kwf))][order(-N)][1:8])
print(d[cls == "recoverable" & !correct, .N, by = .(pick_arm_vs_true = paste(pick_arm, "->", true_arm))][order(-N)][1:8])
cat("\n-- exact-name collisions (>= 2 EINs carry the exact grant name)\n")
d[, collide := !is.na(q_exact_g) & q_exact_g >= log1p(2) - 1e-9]
print(d[, .(n = .N, linkable = sum(linkable), model_top1 = sum(correct), cascade_top1 = sum(casc_right),
            YES = sum(tier == "YES"), YES_wrong = sum(tier == "YES" & !correct)), by = .(collide)])
cat("\n-- close competitors (q_n_close of the group, 0.05 tie band)\n")
print(d[, .(n = .N, model_top1 = sum(correct), cascade_top1 = sum(casc_right)), keyby = .(close = pmin(round(q_close_g), 3))])
cat("\n-- model right, cascade wrong (", d[correct & !casc_right, .N], ")\n")
print(d[correct & !casc_right, .(grant_id, grant = substr(gname, 1, 40), model_pick = substr(pick_name, 1, 40), cascade_pick = substr(casc_name, 1, 40), p1 = round(p1, 3), tier)], nrows = 200)
cat("\n-- cascade right, model wrong (", d[!correct & casc_right, .N], ")\n")
print(d[!correct & casc_right, .(grant_id, grant = substr(gname, 1, 40), model_pick = substr(pick_name, 1, 40), truth = substr(true_name, 1, 40), p1 = round(p1, 3))], nrows = 200)
cat("\n-- wrong YES at p90\n")
print(d[tier == "YES" & !correct, .(grant_id, verdict, grant = substr(gname, 1, 40), pick = substr(pick_name, 1, 40), truth = substr(true_name, 1, 40), p1 = round(p1, 3))])
cat("\n-- NO at reject95\n")
print(d[tier == "NO", .(grant_id, verdict, cls, grant = substr(gname, 1, 40), p1 = round(p1, 4))])
sink()
fwrite(d[, .(grant_id, cls, verdict, grant = gname, model_pick = pick, model_pick_name = pick_name, p1, p2, tier, correct,
             cascade_pick = rule_pick_d, cascade_pick_name = casc_name, casc_right, true_name)],
       file.path(OUT, sprintf("groups_%s.csv", vname)))
