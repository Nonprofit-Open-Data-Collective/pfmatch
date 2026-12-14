# 04-rules: per-fold support/precision of a short list of domain rules suggested by the error
# reading and by the recurring mined rules / tree splits (stated up front, not searched).
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
OUT <- "data-dev/model-lab/04-rules"
fr <- readRDS(file.path(OUT, "frames.rds")); P <- fr$P; R <- fr$R
b <- function(nm) P[[nm]]
cand_promote <- list(
  "P1 pick anchored (fr_addr_anchor>0)" = b("p_fr_addr_anchor>0"),
  "P2 pick anchored & house number equal" = b("p_fr_addr_anchor>0") & b("p_stnum_state=equal"),
  "P3 house number equal & files ORG-TEXT program" = b("p_stnum_state=equal") & b("p_txt_has_program"),
  "P4 P3 & no other candidate anchored" = b("p_stnum_state=equal") & b("p_txt_has_program") & !b("o_any_anchor"),
  "P5 pick anchored & no other candidate anchored & not a foundation-only name" = b("p_fr_addr_anchor>0") & !b("o_any_anchor") & !b("p_kw_foundation=y_only"),
  "P6 P2 & no other candidate anchored" = b("p_fr_addr_anchor>0") & b("p_stnum_state=equal") & !b("o_any_anchor"),
  "P7 house number equal & exact name (despaced)" = b("p_stnum_state=equal") & b("p_tok_despaced_eq"),
  "P8 street equal & grant name = BMF legal name" = b("p_street_full_eq") & b("p_ein_legal_eq_x"))
cand_reject <- list(
  "J1 >=4 candidates in the 0.05 tie band & pick revenue < e^11.5" = b("p_q_n_close>=4") & !b("p_bmf_log_revenue>=11.5"),
  "J2 grant flagged government" = b("p_g_flag_government"),
  "J3 grant flagged individual" = b("p_g_flag_individual"),
  "J4 declared individual (g_rtype)" = b("p_g_rtype=individual"),
  "J5 pick has no address agreement (no zip, no city) & no anchor/prior anywhere" = !b("p_zip5_eq") & !b("p_city_eq") & !b("p_fr_addr_anchor>0") & !b("o_any_anchor") & !b("p_fr_grantee_prior>0") & !b("o_any_prior"),
  "J6 J1 & no anchor anywhere" = b("p_q_n_close>=4") & !b("p_bmf_log_revenue>=11.5") & !b("p_fr_addr_anchor>0") & !b("o_any_anchor"))
tab <- function(L, y) rbindlist(lapply(names(L), function(n) { f <- L[[n]]
  per <- sapply(1:5, function(k) sprintf("%d/%d", sum(f & y & P$fold == k), sum(f & P$fold == k)))
  data.table(rule = n, fires = sum(f), right = sum(f & y), precision = round(100 * mean(y[f]), 1),
             f1 = per[1], f2 = per[2], f3 = per[3], f4 = per[4], f5 = per[5]) }))
options(width = 220)
cat("PROMOTE candidates (right = rule pick correct); per fold right/fires\n"); print(tab(cand_promote, P$pick_right))
cat("\nREJECT candidates (right = no correct candidate retrieved); per fold right/fires\n"); print(tab(cand_reject, !P$recoverable))
cat("\nbase rates: pick right", round(mean(P$pick_right), 3), " nothing retrievable", round(mean(!P$recoverable), 3), "\n")
