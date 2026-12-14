# Gap-to-group-max for 10 continuous name/address/support columns (hand-picked)
source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
C <- readRDS(file.path(OUT, "cache_X.rds")); X <- C$X; y <- C$y; gid <- C$gid; cd <- C$cand
cd[, rk := frank(-rule_score, ties.method = "first"), by = grant_id]
tc <- c("cmp_name", "sim_jw", "sim_raw_jw", "tok_idf_cov_min", "tok_jaccard", "cmp_street", "pur_cov", "ein_n_rows", "fr_addr_anchor", "txt_n_programs")
Xg <- add_gaps(X, gid, tc)
r <- run_oof(Xg, y, gid, cd$fold, cd$ein_d, cd$rk, lambda = 0.01)
r$gap_cols <- tc; r$lambda <- 0.01
saveRDS(r, file.path(OUT, "fit_gaps_cont.rds"))
print(quick_eval(r$oof, "gaps_cont"))
