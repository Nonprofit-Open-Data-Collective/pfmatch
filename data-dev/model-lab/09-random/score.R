# 09-random/score.R -- clearance of the frozen promote head (xgb_noN_trunc + person c/o guard,
# thresholds from 08-round3/train3.R) on a SIMPLE RANDOM draw of MAYBE identities. No labels are
# read: clearance is the share of the draw the head moves to YES. The accepted cases are written
# out (labelling batches) so their precision can be measured on this population afterwards.
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(3); options(width = 200)
L <- "data-dev/model-lab"; OUT <- file.path(L, "08-round3"); HD <- file.path(L, "09-random")
source(file.path(L, "05-detectors/detectors.R")); source(file.path(OUT, "truncation.R"))
source(file.path(L, "05-detectors/common_xgb.R"), local = (E <- new.env())); design <- E$design
LOG <- file.path(HD, "CLEARANCE.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }

tr <- readRDS(file.path(OUT, "train3.rds"))
ho <- readRDS(file.path(HD, "candidates.rds")); hof <- readRDS(file.path(HD, "candidates_full.rds"))
gh <- fread(file.path(HD, "groups.csv"), colClasses = list(character = "rule_pick"))
cases <- fread(file.path(HD, "holdout-cases.csv"), colClasses = "character")
nm <- unique(hof[, .(grant_id, name_x)])
pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
det <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
ho <- merge(ho, det[, .(grant_id, d_person_co_edu)], by = "grant_id", all.x = TRUE)
ho[is.na(d_person_co_edu), d_person_co_edu := 0]
ho <- merge(ho, pf_trunc_features(ho), by = c("grant_id", "ein_d"))

v <- "noN_trunc"; k <- readRDS(file.path(OUT, "final-decision.rds"))[[v]]
cols <- readRDS(file.path(OUT, sprintf("final-%s-cols.rds", v)))
feats <- unique(sub("[.].*$", "", cols)); feats <- feats[feats %in% names(ho)]
U <- rbind(tr[, ..feats], ho[, ..feats], fill = TRUE)
for (f in feats) if (is.factor(tr[[f]]) || is.factor(ho[[f]])) set(U, j = f, value = factor(as.character(U[[f]])))
X <- design(U, feats); X <- X[nrow(tr) + seq_len(nrow(ho)), , drop = FALSE]
miss <- setdiff(cols, colnames(X)); if (length(miss)) X <- cbind(X, matrix(0, nrow(X), length(miss), dimnames = list(NULL, miss)))
ho[, p := predict(xgb.load(file.path(OUT, sprintf("final-%s.model", v))), xgb.DMatrix(X[, cols, drop = FALSE]))]
setorder(ho, grant_id, -p)
G <- ho[, .(top_ein = ein_d[1], top_name = name_y[1], top_p = p[1], top_is_rule = rule_pick[1],
            guard = d_person_co_edu[1] == 1, n = .N), by = grant_id]
G <- merge(cases[, .(grant_id, recip_name, recip_city, recip_state, cascade_pass, cascade_ein)], G, by = "grant_id", all.x = TRUE)
G <- merge(G, gh[, .(grant_id, rule_tier, rule_pick)], by = "grant_id", all.x = TRUE)
G[, `:=`(yes = !is.na(top_p) & top_p >= k$t95 & !guard,
         yes_keep = !is.na(top_p) & top_p >= k$tk & top_is_rule == 1 & !guard)]
G[is.na(yes), `:=`(yes = FALSE, yes_keep = FALSE)]
N <- nrow(G); ci <- function(x) sprintf("%.1f%% (95%% CI %.1f-%.1f)", 100 * x / N, 100 * qbeta(0.025, x, N - x + 1), 100 * qbeta(0.975, x + 1, N - x))
say("simple random draw: %d of 22,490 MAYBE identities (TRI-V2 frame); seed 20261216", N)
say("re-matched tiers now: %s; no candidates: %d; person c/o guard: %d",
    paste(G[, .N, rule_tier][, sprintf("%s=%d", rule_tier, N)], collapse = " "), G[is.na(top_p), .N], G[guard %in% TRUE, .N])
say("thresholds (fixed on 621 training groups): free %.4f, keep pick %.4f", k$t95, k$tk)
say("clearance, re-pick allowed: %d = %s", G[, sum(yes)], ci(G[, sum(yes)]))
say("clearance, keep pick:       %d = %s", G[, sum(yes_keep)], ci(G[, sum(yes_keep)]))
say("accepted with a pick that differs from the cascade's: %d", G[yes == TRUE & top_is_rule != 1, .N])
say("by cascade pass:\n%s", paste(capture.output(print(G[, .(n = .N, cleared = sum(yes), share = round(100 * mean(yes), 1)), by = cascade_pass][order(-n)])), collapse = "\n"))
say("tier-level projection: %s of 22,490 MAYBE = %s identities (from %.0f to %.0f at the CI)",
    ci(G[, sum(yes)]), format(round(22490 * G[, mean(yes)]), big.mark = ","),
    22490 * qbeta(0.025, G[, sum(yes)], N - G[, sum(yes)] + 1), 22490 * qbeta(0.975, G[, sum(yes)] + 1, N - G[, sum(yes)]))
saveRDS(G, file.path(HD, "random-scored.rds"))
# labelling batches for the accepted cases (precision on this population)
A <- merge(cases, G[yes == TRUE, .(grant_id, model_ein = top_ein, model_name = top_name, model_p = round(top_p, 3))], by = "grant_id")
set.seed(20261216); A[, batch := sample(rep(seq_len(ceiling(.N / 25)), length.out = .N))]
# labellers see what the holdout labellers saw (the cascade's pick), never the model's
fwrite(A[, .(grant_id, batch, model_ein, model_name, model_p)], file.path(HD, "accepted-model-picks.csv"))
for (b in sort(unique(A$batch))) fwrite(A[batch == b, !c("batch", "model_ein", "model_name", "model_p")],
                                        file.path(HD, sprintf("accepted-%02d-cases.csv", b)))
say("wrote %d accepted cases in %d labelling batches", nrow(A), uniqueN(A$batch))
