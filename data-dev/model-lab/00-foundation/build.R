# =============================================================================
# pfmatch model lab, 00-foundation, step 2: build the shared inputs.
#   Rscript "data-dev/model-lab/00-foundation/build.R"      (from the project root)
# Needs cache/match.rds and cache/ref-slim.rds from 01-match.R.
#
# Writes into data-dev/model-lab/00-foundation/:
#   candidates.rds        shortlist (top 30 by rule score + cmp_name >= 0.5 + rule pick)
#   candidates_full.rds   every candidate pair, same columns + in_shortlist
#   features.csv          feature dictionary
#   groups.csv            one row per gold identity: truth + current and frozen decisions
#   folds.csv             grant_id, fold (5 folds by group, stratified)
#   RULE-RELIABILITY.csv  vetoes and candidate rules: fires, fires on the true EIN, precision
#   SILVER-AUDIT.csv      triangulated (silver) labels against gold, per identity
#   build-log.txt         every number quoted in README.md
# and starts data-dev/model-lab/RESULTS.csv with the baseline rows.
# =============================================================================
t_start <- Sys.time()
suppressPackageStartupMessages(library(data.table))
setDTthreads(4)
if (!file.exists("DESCRIPTION")) setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressMessages(devtools::load_all(".", quiet = TRUE))
FD <- "data-dev/model-lab/00-foundation"
HOLD <- identical(Sys.getenv("LAB_SET"), "holdout")   # LAB_SET=holdout: build the 06-holdout frame
OUT <- if (HOLD) Sys.getenv("LAB_DIR", "data-dev/model-lab/06-holdout") else FD
source(file.path(FD, "features.R"))
IN <- OUT; OUT <- Sys.getenv("LAB_OUT", OUT); ALT <- nzchar(Sys.getenv("LAB_OUT"))   # LAB_OUT: outputs elsewhere, truth read from IN
if (HOLD || ALT) { PF_F_PATHS$match <- file.path(OUT, "cache/match.rds"); PF_F_PATHS$refslim <- file.path(OUT, "cache/ref-slim.rds") }
LOG <- file.path(OUT, "build-log.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); message(m); cat(m, "\n", file = LOG, append = TRUE, sep = "") }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
say("build started %s", format(t_start))

## ---- inputs ------------------------------------------------------------------
M <- readRDS(PF_F_PATHS$match)
say("match cache: built %s, normalizer %s, npmatch %s, pfmatch HEAD %s", M$stamp$built, M$stamp$normalizer,
    M$stamp$npmatch, M$stamp$pfmatch_head)
P <- pf_f_prepare(M$pairs)
stopifnot(!anyDuplicated(P[, .(grant_id, ein_d)]))
say("pairs: %d rows, %d identities, %d distinct EINs", nrow(P), uniqueN(P$grant_id), uniqueN(P$ein_d))

## ---- frame lookups (other identities' YES picks) ---------------------------------
x <- readRDS(PF_F_PATHS$frame); st <- as.data.table(x$status); fg <- as.data.table(x$grants); rm(x); invisible(gc())
yes <- st[status == "YES" & .mf_nz(ein), .(recipient_uid, ein = .mf_digits(ein))]
yes <- yes[!recipient_uid %in% M$frozen$recipient_uid]
fy <- unique(fg[recipient_uid %in% yes$recipient_uid, .(recipient_uid, funder = .mf_digits(EIN2), key)])
fy[yes, on = "recipient_uid", ein := i.ein]
frame_tabs <- list(
  funder_yes = fy[nzchar(funder), .(n_ids = uniqueN(recipient_uid)), by = .(funder, ein)],
  grantee_prior = fy[nzchar(funder), .(n_funders = uniqueN(funder)), by = ein],
  addr_yes = fy[.mf_nz(key), .(n_ids = uniqueN(recipient_uid)), by = .(key, ein)])
say("frame lookups from %d YES identities: %d funder-EIN pairs, %d EINs with a grantee prior, %d address-EIN anchors",
    nrow(yes), nrow(frame_tabs$funder_yes), nrow(frame_tabs$grantee_prior), nrow(frame_tabs$addr_yes))
rm(st, fg, fy, yes); invisible(gc())

## ---- features -----------------------------------------------------------------
t0 <- Sys.time()
ctx <- pf_f_context(P, M, frame_tabs, cache_dir = file.path(OUT, "cache"))
FE <- pf_f_build(P, ctx)
dict <- attr(FE, "dict"); timing <- attr(FE, "timing")
say("features built in %.0fs (%s)", as.numeric(difftime(Sys.time(), t0, units = "secs")),
    paste(sprintf("%s=%.0fs", names(timing), timing), collapse = " "))

## ---- veto cross-check against npmatch R/veto.R ------------------------------------
venv <- new.env(); ok <- tryCatch({ sys.source(PF_F_PATHS$veto_src, envir = venv); TRUE }, error = function(e) FALSE)
if (ok) {
  chk <- list(veto_number = venv$.np_rule_number, veto_ordinal = venv$.np_rule_ordinal, veto_direction = venv$.np_rule_direction,
              veto_forprofit = venv$.np_rule_forprofit, veto_legal_form = venv$.np_rule_legal_form,
              veto_affiliate = venv$.np_rule_affiliate_suffix, veto_government = venv$.np_rule_government)
  pdf <- as.data.frame(P)
  for (v in names(chk)) if (is.function(chk[[v]])) {
    rr <- tryCatch(as.integer(chk[[v]](pdf) %in% TRUE), error = function(e) rep(NA_integer_, nrow(P)))
    say("veto cross-check %-16s npmatch R/veto.R fires %5s, feature fires %5d, disagree %s", v,
        if (anyNA(rr)) "error" else sum(rr), sum(FE[[v]]), if (anyNA(rr)) "n/a" else sum(rr != FE[[v]]))
  }
  rm(pdf)
} else say("veto cross-check skipped: could not source %s", PF_F_PATHS$veto_src)

## ---- labels and groups ----------------------------------------------------------
L <- M$labels
if (HOLD) {   # holdout labels: the 8 labelled batches
  HL <- rbindlist(lapply(Sys.glob(file.path(IN, "batch-*-truth.csv")), fread, colClasses = "character"), fill = TRUE)
  L[, c("verdict", "correct_ein", "wrong_ein", "basis", "confidence") := NULL]
  L <- merge(L, HL[, .(grant_id, verdict, correct_ein, wrong_ein, basis, confidence)], by = "grant_id")
  L[, `:=`(model = "opus-5-5-subagent", stratum = NA_character_)]
  say("holdout labels: %d of %d identities", nrow(L), nrow(M$labels))
}
L[, correct_d := .mf_digits(correct_ein)]
L[, linkable := verdict == "ORG_FOUND" & nzchar(correct_d)]
cur <- M$status[, .(grant_id, rule_tier = as.character(status), rule_pick = .mf_digits(ein), cur_pass = match_pass)]
fro <- M$frozen[, .(grant_id, frozen_tier = as.character(status), frozen_pick = .mf_digits(ein), frozen_pass = match_pass,
                    frozen_score = score, frozen_margin = margin, n_close)]
Gr <- merge(L[, .(grant_id, sample, stratum, purpose_band, verdict, linkable, correct_ein = correct_d,
                  wrong_ein = .mf_digits(wrong_ein), basis, confidence, model)],
            fro, by = "grant_id", all.x = TRUE)
Gr <- merge(Gr, cur, by = "grant_id", all.x = TRUE)
Gr[is.na(rule_tier), `:=`(rule_tier = "NO", rule_pick = "")]
FE[L, on = .(grant_id), `:=`(correct_d = i.correct_d, linkable = i.linkable)]
FE[, label := as.integer(linkable %in% TRUE & ein_d == correct_d)]
Gr[, n_cand := FE[, .N, grant_id][Gr, on = "grant_id", N]]; Gr[is.na(n_cand), n_cand := 0L]
Gr[, recoverable := grant_id %in% FE[label == 1, grant_id]]
say("gold: %d identities; verdicts: %s", nrow(Gr), paste(Gr[, .N, verdict][order(-N), sprintf("%s=%d", verdict, N)], collapse = ", "))
say("  labeler confidence: %s; basis: %s", paste(Gr[, .N, confidence][, sprintf("%s=%d", confidence, N)], collapse = " "),
    paste(Gr[, .N, basis][, sprintf("%s=%d", basis, N)], collapse = " "))
say("  linkable %d; true EIN among the candidates (recoverable) %d; linkable but never retrieved %d; no candidates %d",
    sum(Gr$linkable), sum(Gr$recoverable), sum(Gr$linkable & !Gr$recoverable), sum(Gr$n_cand == 0))
say("  frozen tiers: %s | current tiers: %s", paste(Gr[, .N, frozen_tier][, sprintf("%s=%d", frozen_tier, N)], collapse = " "),
    paste(Gr[, .N, rule_tier][, sprintf("%s=%d", rule_tier, N)], collapse = " "))
say("  current vs frozen pick: same %d, different %d, no current pick %d",
    Gr[nzchar(rule_pick) & rule_pick == frozen_pick, .N], Gr[nzchar(rule_pick) & rule_pick != frozen_pick, .N], Gr[!nzchar(rule_pick), .N])
unres <- Gr[verdict == "UNRESOLVED"]
say("UNRESOLVED dropped from the frame: %d (%s)", nrow(unres), paste(unres$grant_id, collapse = " "))
Gr <- Gr[verdict != "UNRESOLVED"]
FE <- FE[grant_id %in% Gr$grant_id]
fwrite(Gr, file.path(OUT, "groups.csv"))

## ---- shortlist ---------------------------------------------------------------------
FE[Gr, on = .(grant_id), `:=`(rule_tier = i.rule_tier, rule_pick_d = i.rule_pick, sample = i.sample, verdict = i.verdict)]
FE[, rule_pick := as.integer(nzchar(rule_pick_d) & ein_d == rule_pick_d)]
FE[, rule_score := score]
FE[, `:=`(ref_row = .y, name_x = P$name_raw_x[.r], name_y = P$name_raw_y[.r])]
setorder(FE, grant_id, -score, -cmp_name, ein_d)
FE[, rank_in_group := rowid(grant_id)]
FE[, in_shortlist := rank_in_group <= 30L | cmp_name >= 0.5 | rule_pick == 1L]
say("shortlist: %d of %d rows (%.1f%%), %.1f rows/identity (max %d)", sum(FE$in_shortlist), nrow(FE),
    100 * mean(FE$in_shortlist), FE[in_shortlist == TRUE, .N, grant_id][, mean(N)], FE[in_shortlist == TRUE, .N, grant_id][, max(N)])
miss <- setdiff(FE[label == 1, grant_id], FE[label == 1 & in_shortlist == TRUE, grant_id])
say("true EIN among candidates: %d identities; outside the shortlist: %d (%s)", uniqueN(FE[label == 1, grant_id]),
    length(miss), paste(miss, collapse = " "))
say("rank of the true EIN by rule score: %s", paste(FE[label == 1, .N, .(r = pmin(rank_in_group, 6L))][order(r), sprintf("%s:%d", ifelse(r == 6, "6+", r), N)], collapse = " "))

base_cols <- c("grant_id", "ein", "ein_d", "label", "sample", "verdict", "rule_score", "rule_pick", "rule_tier", "pass")
info_cols <- c("ref_row", "name_x", "name_y", "rank_in_group")
feat_cols <- setdiff(dict[!grepl("^not built", source), feature], c("rule_score", "pass"))
stopifnot(all(feat_cols %in% names(FE)))
FE <- FE[, c(base_cols, info_cols, feat_cols, "in_shortlist"), with = FALSE]
FE[, pass := factor(pass)]
for (v in feat_cols) if (anyNA(FE[[v]])) stop("NA in ", v)
# constant features are reported, not dropped
const <- feat_cols[vapply(feat_cols, function(v) uniqueN(FE[[v]]) <= 1L, TRUE)]
say("constant on this frame (kept, but carry no signal here): %s", if (length(const)) paste(const, collapse = ", ") else "none")

## ---- rule reliability ------------------------------------------------------------------
lk <- FE[verdict == "ORG_FOUND"]
rule_defs <- list(
  veto_number = "veto_number == 1", veto_ordinal = "veto_ordinal == 1", veto_direction = "veto_direction == 1",
  veto_forprofit = "veto_forprofit == 1", veto_legal_form = "veto_legal_form == 1", veto_affiliate = "veto_affiliate == 1",
  veto_government = "veto_government == 1", veto_roman = "veto_roman == 1",
  kw_foundation_y_only = "kw_foundation == 'y_only'", kw_friends_y_only = "kw_friends == 'y_only'",
  kw_booster_y_only = "kw_booster == 'y_only'", kw_chapter_y_only = "kw_chapter == 'y_only'",
  arm_y_only = "arm_state == 'y_only'", arm_x_only = "arm_state == 'x_only'",
  arm_mix_and_arm_y = "q_core_arm_mix == 1 & arm_state == 'y_only'",
  sib_added = "sib_added == 1", state_conflict = "state_eq == 0", other_exact_while_not = "q_other_exact_while_not == 1",
  fd_cand_at_funder_street = "fd_cand_at_funder_street == 1", fd_funder_linked = "fd_funder_linked == 1",
  # positive (support) rules
  fr_same_funder_any = "fr_same_funder_any == 1", fr_addr_anchor = "fr_addr_anchor > 0", fr_grantee_prior = "fr_grantee_prior > 0",
  exact_name_zip = "q_n_exact_name_eins >= 1 & tok_despaced_eq == 1 & zip5_eq == 1",
  legal_eq_x = "ein_legal_eq_x == 1", pur_cov_high = "pur_cov >= 0.5")
RR <- rbindlist(lapply(names(rule_defs), function(id) {
  x <- FE[eval(parse(text = rule_defs[[id]]))]
  xl <- x[verdict == "ORG_FOUND"]
  data.table(rule = id, condition = rule_defs[[id]], fires_rows = nrow(x), fires_groups = uniqueN(x$grant_id),
             fires_rows_linkable = nrow(xl), fires_true_ein = sum(x$label), fires_rule_pick = sum(x$rule_pick),
             veto_precision = if (nrow(xl)) round(1 - sum(xl$label) / nrow(xl), 4) else NA_real_,
             support_precision = if (nrow(xl)) round(sum(xl$label) / nrow(xl), 4) else NA_real_,
             base_rate_linkable = round(mean(lk$label), 4),
             true_ein_groups = paste(head(unique(x[label == 1, grant_id]), 25), collapse = ";"))
}))
fwrite(RR, file.path(OUT, "RULE-RELIABILITY.csv"))
say("rule reliability (pair level, all candidates in the shortlist frame):\n%s", dump(RR[, !c("condition", "true_ein_groups")]))
# group-level NONE cues
GQ <- unique(FE[, .(grant_id, verdict, g_looks_personal, g_flag_individual, g_flag_government, g_is_foreign, g_rtype)])
GQ[, none := verdict != "ORG_FOUND"]
NQ <- rbindlist(lapply(c("g_looks_personal", "g_flag_individual", "g_flag_government", "g_is_foreign"), function(v) {
  x <- GQ[get(v) == 1L]; data.table(cue = v, fires = nrow(x), none = sum(x$none), none_rate = round(mean(x$none), 3))
}))
say("group-level NONE cues (base NONE rate %.3f over %d groups):\n%s", mean(GQ$none), nrow(GQ), dump(NQ))
say("NONE rate by declared recipient type:\n%s", dump(GQ[, .(n = .N, none = sum(none), rate = round(mean(none), 3)), g_rtype][order(-n)]))

## ---- silver audit: triangulated labels vs gold -------------------------------------------
if (!HOLD) {
tri <- fread("data-dev/PF-TRUTH-V2-TRIANGULATED.csv", colClasses = "character")
gc_ <- M$grant_ctx[, .(grant_row_id, identity)]
tri[gc_, on = .(grant_id = grant_row_id), identity := i.identity]
SA <- unique(tri[!is.na(identity), .(grant_id = identity, silver_ein = correct_ein)])
SA <- SA[, .(silver_ein = paste(sort(unique(silver_ein)), collapse = ";"), n_silver = uniqueN(silver_ein)), by = grant_id]
SA <- merge(SA, Gr[, .(grant_id, verdict, correct_ein, rule_tier, rule_pick, frozen_pick)], by = "grant_id")
SA[, agree := verdict == "ORG_FOUND" & n_silver == 1L & silver_ein == correct_ein]
fwrite(SA, file.path(OUT, "SILVER-AUDIT.csv"))
say("silver audit: %d gold identities carry a triangulated label; silver = gold EIN on %d (%.1f%%); gold says NO_ORG on %d; gold names another EIN on %d",
    nrow(SA), sum(SA$agree), 100 * mean(SA$agree), sum(SA$verdict != "ORG_FOUND"),
    sum(SA$verdict == "ORG_FOUND" & !SA$agree))

## ---- folds ---------------------------------------------------------------------------------
set.seed(20261213)
FO <- Gr[, .(grant_id, strat = paste(sample, fifelse(recoverable, "recov", fifelse(linkable, "link_noret", "none"))))][order(grant_id)]
FO[, fold := sample(rep_len(1:5, .N)), by = strat]
fwrite(FO[, .(grant_id, fold)], file.path(OUT, "folds.csv"))
say("folds:\n%s", dump(dcast(FO[, .N, .(strat, fold)], strat ~ fold, value.var = "N")))

}  # end !HOLD (silver audit, folds)
## ---- outputs -------------------------------------------------------------------------------
if (!HOLD) fwrite(dict[, .(feature, family, type, description, source)], file.path(OUT, "features.csv"))
say("features.csv: %d built, %d not built; by family: %s", length(feat_cols), dict[grepl("^not built", source), .N],
    paste(dict[!grepl("^not built", source) & !feature %in% c("rule_score", "pass"), .N, family][, sprintf("%s=%d", family, N)], collapse = " "))
saveRDS(FE[in_shortlist == TRUE, !"in_shortlist"], file.path(OUT, "candidates.rds"))
saveRDS(FE, file.path(OUT, "candidates_full.rds"))
say("candidates.rds: %d rows x %d cols; candidates_full.rds: %d rows", sum(FE$in_shortlist), ncol(FE) - 1L, nrow(FE))

## ---- baseline ---------------------------------------------------------------------------------
if (HOLD || ALT) { say("holdout build finished in %.1f min", as.numeric(difftime(Sys.time(), t_start, units = "mins"))); quit(save = "no") }
source(file.path(FD, "eval.R"))
res_path <- file.path(PF_LAB_DIR, "RESULTS.csv")
if (file.exists(res_path)) { old <- fread(res_path); fwrite(old[approach != "00-foundation"], res_path) }
BL <- pf_lab_baseline_rows()
pf_lab_append(BL)
say("baselines:\n%s", dump(BL[, .(variant, sample, n_groups, n_yes, n_no, recall_auto, precision, precision_lo, wrong_yes, top1_acc, reject_precision, reject_loss, specificity)]))
g <- pf_lab_groups()
say("current-pipeline YES on the gold frame, by verdict:\n%s", dump(g[rule_tier == "YES", .(n = .N, right = sum(linkable & rule_pick_d == gt_d)), verdict]))
# smoke test: the rule score as a model
pr <- FE[in_shortlist == TRUE, .(grant_id, ein = ein_d, p = fifelse(veto == 1L, 0, rule_score))]
sm <- pf_lab_evaluate(pr, label = "00-foundation", variant = "smoke_rule_score", write = TRUE,
                      notes = "p = rule score, hard-vetoed = 0")
say("evaluator smoke test (p = rule score):\n%s", dump(sm[, .(sample, operating_point, t, m, t_reject, n_yes, n_no, recall_auto, precision, wrong_yes, top1_acc, reject_precision, reject_loss)]))
say("peak memory (gc max used): %.0f Mb", sum(gc()[, 6]))
say("build finished in %.1f min", as.numeric(difftime(Sys.time(), t_start, units = "mins")))
