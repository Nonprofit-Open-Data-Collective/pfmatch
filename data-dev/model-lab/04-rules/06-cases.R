setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
OUT <- "data-dev/model-lab/04-rules"
source("data-dev/model-lab/00-foundation/eval.R")
sc <- readRDS(file.path(OUT, "scores.rds")); cand <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
nm <- unique(cand[, .(grant_id, ein_d, name_x, name_y)])
v <- sc$variants$rules_full_fixed
d <- pf_lab_decisions(v, mode = "free", t = 0.437945, m = 0.05, t_reject = -Inf)
d <- merge(d, unique(nm[, .(grant_id, name_x)]), by = "grant_id", all.x = TRUE)
d <- merge(d, nm[, .(grant_id, pick = ein_d, new_name = name_y)], by = c("grant_id","pick"), all.x = TRUE)
d <- merge(d, nm[, .(grant_id, rule_pick_d = ein_d, cascade_name = name_y)], by = c("grant_id","rule_pick_d"), all.x = TRUE)
d[, casc_right := linkable & nzchar(rule_pick_d) & rule_pick_d == gt_d]
options(width = 250)
cat("== re-picks: rules right, cascade wrong\n"); print(d[correct & !casc_right, .(grant_id, name_x, cascade_name, new_name)])
cat("== re-picks: cascade right, rules wrong\n"); print(d[!correct & casc_right, .(grant_id, name_x, cascade_name, new_name)])
cat("== wrong YES at p95 (free)\n"); print(d[tier == "YES" & !correct, .(grant_id, verdict, name_x, new_name, p1)])
pr <- v[prom == TRUE]; pr <- merge(pr, d[, .(grant_id, correct, verdict, name_x, new_name)], by = "grant_id")
cat("== promoted (P4) groups that are wrong\n"); print(pr[correct == FALSE, .(grant_id, verdict, name_x, new_name)])
cat("promoted:", nrow(pr), " right:", sum(pr$correct), "\n")
rj <- unique(v[rej == TRUE, .(grant_id)]); rj <- merge(rj, d[, .(grant_id, verdict, recoverable, name_x, cascade_name)], by = "grant_id")
cat("== J6 rejected groups\n"); print(rj)
# problem map: by error shape, how the best variant does
e <- fread(file.path(OUT, "errors.csv"))
m <- merge(d[, .(grant_id, correct, casc_right, tier)], e[, .(grant_id, shape)], by = "grant_id", all.x = TRUE)
m[is.na(shape), shape := "cascade pick right"]
cat("== problem map\n"); print(m[, .(n = .N, now_right = sum(correct), yes = sum(tier == "YES"), wrong_yes = sum(tier == "YES" & !correct)), by = shape][order(-n)])
