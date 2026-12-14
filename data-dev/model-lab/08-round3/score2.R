# Score the second holdout (07-holdout2) once, with models, heads and thresholds fixed by train3.R.
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(3); options(width = 220)
L <- "data-dev/model-lab"; OUT <- file.path(L, "08-round3"); HD <- file.path(L, "07-holdout2")
source(file.path(L, "05-detectors/detectors.R")); source(file.path(OUT, "truncation.R"))
source(file.path(L, "05-detectors/common_xgb.R"), local = (E <- new.env())); design <- E$design
LOG <- file.path(HD, "HOLDOUT2-RESULTS.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")

tr <- readRDS(file.path(OUT, "train3.rds"))
ho <- readRDS(file.path(HD, "candidates.rds")); hof <- readRDS(file.path(HD, "candidates_full.rds"))
gh <- fread(file.path(HD, "groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
nm <- unique(hof[, .(grant_id, name_x)])
pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
det <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
det <- merge(det, pf_detect_crowding(hof), by = "grant_id", all.x = TRUE)
det <- merge(gh[, .(grant_id)], det, by = "grant_id", all.x = TRUE)
for (j in setdiff(names(det), "grant_id")) set(det, which(is.na(det[[j]])), j, 0)
ho <- merge(ho, det, by = "grant_id", all.x = TRUE)
ho <- merge(ho, pf_trunc_features(ho), by = c("grant_id", "ein_d"))
say("holdout 2: %d groups (%s); linkable %d, recoverable %d; truncation-extender groups %d",
    nrow(gh), paste(gh[, .N, verdict][, sprintf("%s=%d", verdict, N)], collapse = " "), sum(gh$linkable), sum(gh$recoverable),
    ho[tr_extends == 1, uniqueN(grant_id)])

D <- readRDS(file.path(OUT, "final-decision.rds"))
CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ", "d_library",
          "d_gov_agency", "d_public_body", "d_church", "d_pta_state", "d_team_no_booster", "d_private_school",
          "d_support_word", "d_n_hi90", "d_best_cmp")
rpred <- function(m, X) plogis(drop(cbind(1, sweep(sweep(X, 2, m$mu), 2, m$sd, "/")) %*% m$b))
score_variant <- function(v, rule) {
  cols <- readRDS(file.path(OUT, sprintf("final-%s-cols.rds", v)))
  feats <- unique(sub("[.].*$", "", cols)); feats <- feats[feats %in% names(ho)]
  U <- rbind(tr[, ..feats], ho[, ..feats], fill = TRUE)
  for (f in feats) if (is.factor(tr[[f]]) || is.factor(ho[[f]])) set(U, j = f, value = factor(as.character(U[[f]])))
  X <- design(U, feats); X <- X[nrow(tr) + seq_len(nrow(ho)), , drop = FALSE]
  miss <- setdiff(cols, colnames(X)); if (length(miss)) X <- cbind(X, matrix(0, nrow(X), length(miss), dimnames = list(NULL, miss)))
  X <- X[, cols, drop = FALSE]
  b <- xgb.load(file.path(OUT, sprintf("final-%s.model", v)))
  d <- copy(ho)[, p := predict(b, xgb.DMatrix(X))]
  d[, p_eff := if (rule) fifelse(tr_q_any_extends == 1L & tr_extends == 0L, p * 0.5, p) else p]
  setorder(d, grant_id, -p_eff)
  G <- d[, .(top_ein = ein_d[1], top_p = p[1], p2 = if (.N > 1) p_eff[2] else 0, n = .N, top_is_rule = rule_pick[1],
             old_person = max(g_looks_personal), old_indiv = max(g_flag_individual), old_gov = max(g_flag_government),
             rt_unknown = as.integer(as.character(g_rtype[1]) == "other_unknown")), by = grant_id]
  G[, `:=`(lg_top = qlogis(pmin(pmax(top_p, 1e-4), 1 - 1e-4)), gap = top_p - p2, ln = log(n))]
  G <- merge(G, det, by = "grant_id")
  nmv <- paste0(v, if (rule) "+truncrule" else ""); k <- D[[nmv]]
  G[, P := rpred(k$head, as.matrix(G[, c(CORE, DETF), with = FALSE]))]
  G <- merge(gh[, .(grant_id, verdict, linkable, recoverable, correct_ein, rule_tier, rule_pick)], G, by = "grant_id", all.x = TRUE)
  G[, ok := linkable & !is.na(top_ein) & top_ein == correct_ein]
  G[, guard := d_person_co_edu %in% 1]
  G[, `:=`(yes = top_p >= k$t95 & !guard, yes_keep = top_p >= k$tk & top_is_rule == 1 & !guard, no = P <= k$tno)]
  G[is.na(yes), `:=`(yes = FALSE, yes_keep = FALSE, no = TRUE)]       # no candidates at all
  G[, variant := nmv]; G
}
GS <- list(score_variant("noN", FALSE), score_variant("noN_trunc", FALSE), score_variant("noN_trunc", TRUE))
bu <- function(w, n) if (n) round(100 * qbeta(0.95, w + 1, n - w), 1) else NA_real_
row <- function(G, name, yes, ok, no) { no <- no & !yes
  data.table(system = name, top1 = round(100 * sum(ok & G$linkable) / sum(G$linkable), 1), yes = sum(yes), wrong = sum(yes & !ok),
             prec = round(100 * mean(ok[yes]), 1), err_upper95 = bu(sum(yes & !ok), sum(yes)),
             no = sum(no), no_lost = sum(no & G$recoverable), no_prec = round(100 * mean(!G$recoverable[no]), 1), auto = sum(yes) + sum(no)) }
G0 <- GS[[1]]
cas_ok <- G0$linkable & !is.na(G0$rule_pick) & G0$rule_pick == G0$correct_ein
R <- rbind(row(G0, "cascade (current replay)", G0$rule_tier == "YES", cas_ok, G0$rule_tier == "NO"),
  rbindlist(lapply(GS, function(G) rbind(
    row(G, paste(G$variant[1], "| YES p95 (free)"), G$yes, G$ok, rep(FALSE, nrow(G))),
    row(G, paste(G$variant[1], "| YES p95 keep pick"), G$yes_keep, G$linkable & G$rule_pick == G$correct_ein, rep(FALSE, nrow(G))),
    row(G, paste(G$variant[1], "| two heads (free)"), G$yes, G$ok, G$no)))))
say("== HOLDOUT 2 (%d groups; models and thresholds fixed on 621 training groups) ==\n%s", nrow(G0), dump(R))
fwrite(R, file.path(HD, "HOLDOUT2-RESULTS.csv"))
best <- GS[[3]]
ws <- best[yes == TRUE & !ok]
say("wrong YES of the final variant:\n%s", dump(merge(ws[, .(grant_id, verdict, top_ein, correct_ein, top_p = round(top_p, 2))],
    unique(ho[, .(grant_id, name_x)])[, .SD[1], by = grant_id], by = "grant_id")))
saveRDS(GS, file.path(HD, "holdout2-scored.rds"))
