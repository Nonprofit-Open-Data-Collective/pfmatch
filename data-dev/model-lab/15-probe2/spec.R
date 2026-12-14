# Visible feature sets per moment, as in probe2.R's SPEC (for read2.R). Needs tr, dict in scope.
source(file.path(L, "08-round3/truncation.R"))
CONST <- c("placeholder_y", "dba_eq_legal_x", "zip9_eq", "bmf_found", "g_is_foreign", "g_has_street", "geo_zip9", "veto_forprofit", "veto_roman")
RULE_J <- c("q_rule_rank", "q_rule_gap_top", "q_rule_margin", "q_top_score", "q_n_close")
built <- dict[!grepl("^not built", source) & !grepl("[*]", feature) & feature %in% names(tr) & !feature %in% CONST]
F0 <- unique(c(setdiff(built$feature, c(built[family == "N", feature], RULE_J)), TRUNC_FEATS))
fam <- function(...) intersect(built[family %in% c(...), feature], F0)
ARM <- intersect(c("arm_state", "arm_core_eq", "q_core_twin", "q_core_arm_mix", "sib_added", "dy_in_q", "dy_subst_in_q", "af_link_in_q"), F0)
CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ", "d_library", "d_gov_agency",
          "d_public_body", "d_church", "d_pta_state", "d_team_no_booster", "d_private_school", "d_support_word", "d_n_hi90", "d_best_cmp")
pk <- function(F) list(task = "pick", F = F)
SPEC_VIS <- list(pk(setdiff(F0, fam("P"))), pk(F0), pk(F0), pk(F0), pk(setdiff(F0, fam("C", "E", "H", "I"))), pk(setdiff(F0, fam("K"))),
                 pk(setdiff(F0, fam("A"))), list(task = "reject", F = CORE), list(task = "reject", F = c(CORE, DETF)),
                 pk(F0), pk(setdiff(F0, ARM)), pk(setdiff(F0, fam("I"))))
