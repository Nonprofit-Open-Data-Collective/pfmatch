# 02-choice: analysis of the saved OOF (model.R -> oof_all.rds).
# Run: Rscript data-dev/model-lab/02-choice/analyse.R [write]
#   write -> appends the chosen variants to RESULTS.csv and writes oof_predictions.csv,
#            KEY-FEATURES.csv, analysis.txt
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
OUT <- "data-dev/model-lab/02-choice"
WRITE <- "write" %in% commandArgs(TRUE)
source("data-dev/model-lab/00-foundation/eval.R")
A <- readRDS(file.path(OUT, "oof_all.rds"))
fits <- A$fits; res <- A$res; grp <- A$grp
BEST <- Sys.getenv("PF_BEST", "clogit_core")
KEEP <- strsplit(Sys.getenv("PF_KEEP", "clogit_core,clogit_rule,clogit_core_pany,rank_pw_abstain,rank_pw_abstain_nogap,rank_ndcg_abstain"), ",")[[1]]
sink(file.path(OUT, "analysis.txt"), split = TRUE)

cand <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
names_x <- cand[, .(name_x = name_x[1]), by = grant_id]
g <- pf_lab_groups()
g <- merge(g, names_x, by = "grant_id", all.x = TRUE)
g <- merge(g, grp[, .(grant_id, g_flag_government, g_flag_individual, g_looks_personal, rt_individual,
                      rt_other_unknown, best_cmp_name, q_n_close)], by = "grant_id", all.x = TRUE)
rt <- cand[, .(g_rtype = as.character(g_rtype[1]), pass = as.character(pass[which.min(rank_in_group)])), by = grant_id]
g <- merge(g, rt, by = "grant_id", all.x = TRUE)
g[, cls := fifelse(recoverable, "recoverable", fifelse(linkable, "linkable_not_retrieved", "NONE"))]
# true-EIN rank by rule score
tr <- cand[label == 1, .(true_rank = rank_in_group), by = grant_id]
g <- merge(g, tr, by = "grant_id", all.x = TRUE)

cat("==== headline table (sample = all) ====\n")
H <- rbindlist(lapply(names(res), function(v) res[[v]][sample == "all"]))
print(H[, .(variant, mode, op = operating_point, t = signif(t, 3), m, tr = signif(t_reject, 3), n_yes, n_no,
            recall_auto, precision, precision_lo, wrong_yes, top1_acc, reject_precision, reject_loss, specificity)], nrows = 200)
cat("\nmargin gate grid (recall_auto at precision >= level, by m):\n")
print(dcast(A$margin, variant + level ~ m, value.var = "best_recall"))

# ---------------------------------------------------------------- best variant: decisions
o <- fits[[BEST]]$oof
rb <- res[[BEST]][sample == "all" & mode == "free"]
opv <- function(op) rb[operating_point == op]
dec <- function(op) { r <- opv(op); pf_lab_decisions(o[, .(grant_id, ein, p)], "free",
  t = r$t, m = r$m, t_reject = r$t_reject) }
d95 <- dec("p95"); d90 <- dec("p90"); drj <- dec("reject95")
lab <- function(d) merge(d[, .(grant_id, tier, pick, correct, p1, margin)], g, by = "grant_id")
d95 <- lab(d95); d90 <- lab(d90); drj <- lab(drj)

cat("\n==== REJECT side (", BEST, ") ====\n")
cat("reject95 t_reject =", opv("reject95")$t_reject, "\n")
print(drj[tier == "NO", .N, by = .(cls, verdict)][order(-N)])
cat("NONE groups:", sum(g$cls == "NONE"), "; unrecoverable (NONE + never retrieved):", sum(!g$recoverable), "\n")
cat("Groups sent to NO, with cues:\n")
print(drj[tier == "NO", .(grant_id, name_x, verdict, cls, g_rtype, gov = g_flag_government, ind = g_flag_individual,
                         best_cmp_name = round(best_cmp_name, 2), p1 = signif(p1, 3))][order(p1)])
# reject curve: as t_reject rises
o1 <- o[, .(p1 = max(p)), by = grant_id]
rc <- merge(g[, .(grant_id, cls, recoverable)], o1, by = "grant_id", all.x = TRUE)
rc[is.na(p1), p1 := -Inf]; setorder(rc, p1)
rc[, `:=`(k = seq_len(.N), safe = cumsum(!recoverable), lost = cumsum(recoverable), none = cumsum(cls == "NONE"))]
cat("\nreject curve (first k groups by lowest top p):\n")
print(rc[k %in% c(5, 10, 15, 20, 25, 30, 40, 50, 60, 80, 100), .(k, p1 = signif(p1, 3), safe, lost, none, prec = round(100 * safe / k, 1))])

cat("\nNONE cue table (all 435 groups): rate of unrecoverable / NONE by cue, and how the model scores them\n")
cues <- list(flag_government = g$g_flag_government == 1, flag_individual = g$g_flag_individual == 1,
             declared_individual = g$g_rtype %in% "individual", other_unknown = g$g_rtype %in% "other_unknown",
             weak_best_cand = !is.na(g$best_cmp_name) & g$best_cmp_name < 0.8,
             no_candidates = is.na(g$best_cmp_name))
pn <- if ("pnone" %in% names(o)) o[, .(pnone = pnone[1]), by = grant_id] else o[, .(pnone = 1 - max(p)), by = grant_id]
gg <- merge(g, pn, by = "grant_id", all.x = TRUE)
CT <- rbindlist(lapply(names(cues), function(cn) { w <- cues[[cn]] %in% TRUE
  data.table(cue = cn, fires = sum(w), none = sum(w & gg$cls == "NONE"), unrecov = sum(w & !gg$recoverable),
             none_rate = round(mean(gg$cls[w] == "NONE"), 3), unrecov_rate = round(mean(!gg$recoverable[w]), 3),
             mean_pnone = round(mean(gg$pnone[w], na.rm = TRUE), 3), sent_NO = sum(w & gg$grant_id %in% drj[tier == "NO", grant_id])) }))
print(CT)
cat("mean P(NONE) by class:\n"); print(gg[, .(n = .N, mean_pnone = round(mean(pnone, na.rm = TRUE), 3)), by = cls])

# ---------------------------------------------------------------- problem map
cat("\n==== problem map (", BEST, ", free mode) ====\n")
d0 <- lab(pf_lab_decisions(o[, .(grant_id, ein, p)], "free"))
d0 <- merge(d0, d90[, .(grant_id, tier90 = tier)], by = "grant_id")
d0[, cascade_right := linkable & rule_pick_d == gt_d]
slice <- function(by) d0[, .(n = .N, linkable = sum(linkable), model_top1 = sum(correct),
  cascade_top1 = sum(cascade_right), yes90 = sum(tier90 == "YES"), yes90_wrong = sum(tier90 == "YES" & !correct),
  sent_NO_rej95 = sum(grant_id %in% drj[tier == "NO", grant_id]),
  NO_safe = sum(grant_id %in% drj[tier == "NO", grant_id] & !recoverable)), by = by][order(-n)]
d0[, true_rank_b := fifelse(is.na(true_rank), "absent", fifelse(true_rank == 1, "1", fifelse(true_rank <= 3, "2-3", "4+")))]
d0[, close_b := fifelse(is.na(q_n_close), "none", fifelse(q_n_close <= log1p(1), "1", "2+"))]
for (b in c("cls", "true_rank_b", "pass", "g_rtype", "purpose_band", "close_b", "sample")) { cat("\nby", b, "\n"); print(slice(b)) }

# ---------------------------------------------------------------- vs the cascade, by grant_id
cat("\n==== top-1 pick vs the current cascade pick (linkable groups) ====\n")
win <- d0[linkable & correct & !cascade_right]; loss <- d0[linkable & !correct & cascade_right]
cat("model right, cascade wrong:", nrow(win), "\n"); print(win[, .(grant_id, name_x, model_pick = pick, cascade_pick = rule_pick_d, true_rank)])
cat("cascade right, model wrong:", nrow(loss), "\n"); print(loss[, .(grant_id, name_x, model_pick = pick, cascade_pick = rule_pick_d, true_rank)])
cat("\np90 YES that are wrong:\n"); print(d90[tier == "YES" & !correct, .(grant_id, name_x, verdict, pick, gt_d, p1 = signif(p1, 3))])
cat("p95 YES:", d95[tier == "YES", .N], " wrong:", d95[tier == "YES" & !correct, .N], "\n")
print(d95[tier == "YES" & !correct, .(grant_id, name_x, verdict, pick, gt_d)])

# ---------------------------------------------------------------- coefficients
cat("\n==== clogit coefficients (standardized; mean over 5 folds) ====\n")
for (v in c("clogit_core", "clogit_rule")) {
  co <- fits[[v]]$coefs[, .(mean = mean(coef), sd = sd(coef), sign_stable = abs(sum(sign(coef))) == 5), by = term]
  cat(v, "lambda by fold:", fits[[v]]$lambda, "\n"); print(co[order(-abs(mean))], nrows = 100)
}
cat("\nabstain (top-1 right) logit coefficients, rank_pw_abstain:\n")
print(fits$rank_pw_abstain$coefs[, .(mean = mean(coef), sd = sd(coef)), by = term][order(-abs(mean))])
sink()

if (WRITE) {
  for (v in KEEP) {
    oo <- fits[[v]]$oof[, .(grant_id, ein, p)]
    nf <- res[[v]]$n_features[1]; fs <- res[[v]]$fit_seconds[1]
    nt <- switch(v, clogit_core = "hand-rolled ridge softmax over candidates + NONE; p = choice share",
                 clogit_rule = "clogit_core + rule_score, q_rule_gap_top (echoes the rule score the labelers saw)",
                 clogit_core_pany = "clogit_core; top row p = 1 - P(NONE) (reject-oriented)",
                 rank_pw_abstain = "xgb rank:pairwise (all built features incl rule_score) + ridge-logit abstain on s1/gap/share + NONE cues; nested OOF",
                 rank_pw_abstain_nogap = "as rank_pw_abstain without gap/share (margin ablation)",
                 rank_ndcg_abstain = "xgb rank:ndcg + abstain", "")
    pf_lab_evaluate(oo, label = "02-choice", variant = v, mode = "free", n_features = nf, fit_seconds = fs, notes = nt, write = TRUE)
    pf_lab_evaluate(oo, label = "02-choice", variant = v, mode = "keep_pick", n_features = nf, fit_seconds = fs, notes = nt, write = TRUE)
  }
  fwrite(o[, .(grant_id, ein, p)], file.path(OUT, "oof_predictions.csv"))
}
