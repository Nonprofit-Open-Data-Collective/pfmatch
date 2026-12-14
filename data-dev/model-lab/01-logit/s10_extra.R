source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
r <- readRDS(file.path(OUT, "fit_ridge_all.rds")); oof <- r$oof
cand <- readRDS(file.path(FD, "candidates.rds"))
sink(file.path(OUT, "map_extra_ridge_all.txt"))
d <- pf_lab_decisions(oof, mode = "free", t = 0.638954, m = 0.1)
cf <- cand[, .(grant_id, ein_d, name_x, name_y, kw_foundation, arm_state, label)]
d <- merge(d, cf[, .(grant_id, pick = ein_d, pick_name = name_y, pk = kw_foundation, pa = arm_state)], by = c("grant_id", "pick"), all.x = TRUE)
d <- merge(d, cf[, .(grant_id, rule_pick_d = ein_d, casc_name = name_y, ck = kw_foundation, ca = arm_state)], by = c("grant_id", "rule_pick_d"), all.x = TRUE)
d <- merge(d, cf[label == 1, .(grant_id, true_name = name_y, tk = kw_foundation, ta = arm_state)], by = "grant_id", all.x = TRUE)
d <- merge(d, cand[, .(gname = name_x[1]), by = grant_id], by = "grant_id", all.x = TRUE)
fy <- function(k) k %in% c("y_only", "both")
d[, casc_right := linkable & rule_pick_d == gt_d]
cat("-- wrong YES at p95 (t=0.639, m=0.1)\n")
print(d[tier == "YES" & !correct, .(grant_id, verdict, grant = substr(gname, 1, 38), pick = substr(pick_name, 1, 38), truth = substr(true_name, 1, 38), p1 = round(p1, 3))])
# arm/foundation swaps: competitor (cascade pick or model pick) differs from the truth in foundation word on the candidate side or arm state
rec <- d[!is.na(true_name)]
rec[, casc_swap := !casc_right & !is.na(ck) & (fy(ck) != fy(tk) | (ca %in% c("y_only","both")) != (ta %in% c("y_only","both")))]
rec[, model_swap := !correct & !is.na(pk) & (fy(pk) != fy(tk) | (pa %in% c("y_only","both")) != (ta %in% c("y_only","both")))]
cat("\n-- foundation/arm swaps among recoverable-in-shortlist groups\n")
cat(sprintf("cascade wrong with a foundation/arm swap: %d (model fixes %d of them)\n", rec[casc_swap == TRUE, .N], rec[casc_swap == TRUE & correct, .N]))
cat(sprintf("model wrong with a foundation/arm swap: %d (cascade right on %d)\n", rec[model_swap == TRUE, .N], rec[model_swap == TRUE & casc_right, .N]))
cat(sprintf("cascade wrong, no swap: %d (model fixes %d); model wrong, no swap: %d\n", rec[!casc_right & !casc_swap, .N], rec[!casc_right & !casc_swap & correct, .N], rec[!correct & !model_swap, .N]))
cat("\nswap direction among cascade errors (cascade pick has foundation word / truth has):\n")
print(rec[casc_swap == TRUE, .N, by = .(casc_found = fy(ck), true_found = fy(tk), casc_arm = ca, true_arm = ta)][order(-N)])
cat("
-- model errors on recoverable groups (all", sum(!rec$correct), ")
")
print(rec[correct == FALSE, .(grant_id, grant = substr(gname, 1, 38), model_pick = substr(pick_name, 1, 38), truth = substr(true_name, 1, 38), p1 = round(p1, 3), casc_right)])
sink()
