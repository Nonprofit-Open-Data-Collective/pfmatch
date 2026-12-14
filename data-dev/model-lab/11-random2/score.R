# 11-random2/score.R -- a second simple random MAYBE draw, scored with BOTH frozen heads:
# round 3 (08-round3, old labels) and round 4 (10-round4, public bodies relabelled to support arms).
# Writes the union of every accepted case (either head, either mode) for blind labelling.
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(3); options(width = 200)
L <- "data-dev/model-lab"; HD <- file.path(L, "11-random2")
source(file.path(L, "05-detectors/detectors.R")); source(file.path(L, "08-round3/truncation.R"))
source(file.path(L, "05-detectors/common_xgb.R"), local = (E <- new.env())); design <- E$design
LOG <- file.path(HD, "CLEARANCE.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
ho <- readRDS(file.path(HD, "candidates.rds")); hof <- readRDS(file.path(HD, "candidates_full.rds"))
gh <- fread(file.path(HD, "groups.csv"), colClasses = list(character = "rule_pick"))
cases <- fread(file.path(HD, "holdout-cases.csv"), colClasses = "character")
nm <- unique(hof[, .(grant_id, name_x)])
pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
det <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
ho <- merge(ho, det[, .(grant_id, d_person_co_edu)], by = "grant_id", all.x = TRUE)
ho[is.na(d_person_co_edu), d_person_co_edu := 0]
ho <- merge(ho, pf_trunc_features(ho), by = c("grant_id", "ein_d"))
score_head <- function(OUT, trfile, tag) {
  tr <- readRDS(file.path(OUT, trfile)); v <- "noN_trunc"; k <- readRDS(file.path(OUT, "final-decision.rds"))[[v]]
  cols <- readRDS(file.path(OUT, sprintf("final-%s-cols.rds", v)))
  feats <- unique(sub("[.].*$", "", cols)); feats <- feats[feats %in% names(ho)]
  U <- rbind(tr[, ..feats], ho[, ..feats], fill = TRUE)
  for (f in feats) if (is.factor(tr[[f]]) || is.factor(ho[[f]])) set(U, j = f, value = factor(as.character(U[[f]])))
  X <- design(U, feats); X <- X[nrow(tr) + seq_len(nrow(ho)), , drop = FALSE]
  miss <- setdiff(cols, colnames(X)); if (length(miss)) X <- cbind(X, matrix(0, nrow(X), length(miss), dimnames = list(NULL, miss)))
  d <- copy(ho)[, p := predict(xgb.load(file.path(OUT, sprintf("final-%s.model", v))), xgb.DMatrix(X[, cols, drop = FALSE]))]
  setorder(d, grant_id, -p)
  G <- d[, .(top_ein = ein_d[1], top_name = name_y[1], top_p = p[1], top_is_rule = rule_pick[1], guard = d_person_co_edu[1] == 1), by = grant_id]
  G[, `:=`(yes = top_p >= k$t95 & !guard, yes_keep = top_p >= k$tk & top_is_rule == 1 & !guard)]
  say("%s thresholds: free %.4f, keep %.4f", tag, k$t95, k$tk)
  setnames(G, setdiff(names(G), "grant_id"), paste0(setdiff(names(G), "grant_id"), "_", tag)); G
}
G <- Reduce(function(a, b) merge(a, b, by = "grant_id", all.x = TRUE),
            list(cases[, .(grant_id, recip_name, recip_city, recip_state, cascade_pass)], gh[, .(grant_id, rule_tier, rule_pick)],
                 score_head(file.path(L, "08-round3"), "train3.rds", "r3"), score_head(file.path(L, "10-round4"), "train4.rds", "r4")))
for (j in grep("^yes", names(G), value = TRUE)) set(G, which(is.na(G[[j]])), j, FALSE)
N <- nrow(G); M <- G[rule_tier == "MAYBE"]
ci <- function(x) sprintf("%d = %.1f%% (95%% CI %.1f-%.1f)", x, 100 * x / N, 100 * qbeta(0.025, x, N - x + 1), 100 * qbeta(0.975, x + 1, N - x))
say("simple random draw 2: %d MAYBE identities, seed 20261217; re-matched tiers %s", N, paste(G[, .N, rule_tier][, sprintf("%s=%d", rule_tier, N)], collapse = " "))
for (h in c("r3", "r4")) for (md in c("yes", "yes_keep"))
  say("%s %-8s promotes on MAYBE: %s", h, md, ci(sum(M[[paste0(md, "_", h)]])))
saveRDS(G, file.path(HD, "random-scored.rds"))
G[, any_acc := yes_r3 | yes_keep_r3 | yes_r4 | yes_keep_r4]
A <- merge(cases, G[any_acc == TRUE, .(grant_id)], by = "grant_id")
set.seed(20261217); A[, batch := sample(rep(seq_len(ceiling(.N / 25)), length.out = .N))]
fwrite(A[, .(grant_id, batch)], file.path(HD, "accepted-batches.csv"))
for (b in sort(unique(A$batch))) fwrite(A[batch == b, !"batch"], file.path(HD, sprintf("accepted-%02d-cases.csv", b)))
say("wrote %d accepted cases (any head, any mode) in %d labelling batches", nrow(A), uniqueN(A$batch))
