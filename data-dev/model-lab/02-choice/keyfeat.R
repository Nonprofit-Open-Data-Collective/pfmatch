# 02-choice: KEY-FEATURES.csv (clogit coefficients, abstain coefficients, ranker gain on all data).
PF_DEFS_ONLY <- TRUE
tryCatch(source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/02-choice/model.R"),
         error = function(e) if (!grepl("defs loaded", conditionMessage(e))) stop(e))
A <- readRDS(file.path(OUT, "oof_all.rds"))
gl <- pf_lab_groups(); grp2 <- merge(grp, gl[, .(grant_id, recoverable)], by = "grant_id")
dict <- fread("data-dev/model-lab/00-foundation/features.csv")
desc <- function(f) { d <- dict[feature == f, description]; if (length(d)) d[1] else "" }
extra_desc <- c(kw_booster_y = "Candidate name alone carries BOOSTER/PTA/PTO/ALUMNI", kw_foundation_y = "Candidate name alone carries FOUNDATION/FUND/TRUST",
  arm_y = "Candidate alone has the fundraising-arm shape", best_cmp_name = "Best cmp_name among the identity's candidates",
  best_tok = "Best tok_idf_cov_min among candidates", n_name90 = "log1p(candidate EINs with cmp_name >= 0.9): a generic, crowded name",
  best_zip_name = "Best cmp_name x cmp_zip5 among candidates", any_anchor = "Some candidate has an address anchor",
  best_prior = "Best grantee prior among candidates", rt_individual = "Filer declared the recipient an individual",
  rt_other_unknown = "Filer-declared recipient type other/unknown", s1 = "Ranker score of the top candidate",
  gap = "Ranker score gap top1 - top2 (the margin)", share1 = "Softmax share of the top candidate", NONE_intercept = "NONE alternative constant")
D <- function(f) if (f %in% names(extra_desc)) extra_desc[[f]] else desc(f)
rows <- list()
co <- A$fits$clogit_core$coefs[, .(w = mean(coef), sd = sd(coef)), by = term]
for (i in seq_len(nrow(co))) { tm <- co$term[i]; isn <- grepl("^NONE", tm); f <- sub("^NONE:", "", tm)
  sup <- NA_real_; prec <- NA_real_
  if (isn && f %in% names(grp2)) { v <- grp2[[f]]; if (all(v %in% 0:1)) { sup <- sum(v == 1); prec <- round(mean(!grp2$recoverable[v == 1]), 3) } }
  if (!isn && f %in% names(cand)) { v <- cand[[f]]; if (all(v %in% 0:1)) { sup <- uniqueN(cand$grant_id[v == 1]); prec <- round(mean(cand$label[v == 1]), 4) } }
  rows[[length(rows) + 1]] <- data.table(feature = paste0("clogit:", tm), weight = round(co$w[i], 3),
    direction = if (isn) ifelse(co$w[i] > 0, "toward NONE", "away from NONE") else ifelse(co$w[i] > 0, "toward this candidate", "against this candidate"),
    support = sup, precision = prec,
    description = paste0(D(f), sprintf(" [standardized coef, fold sd %.2f; support = groups firing; precision = %s]", co$sd[i],
                         if (isn) "share unrecoverable when firing" else "share of firing rows that are the true EIN"))) }
ab <- A$fits$rank_pw_abstain$coefs[term != "(Intercept)", .(w = mean(coef), sd = sd(coef)), by = term]
for (i in seq_len(nrow(ab))) { f <- ab$term[i]; sup <- NA_real_; prec <- NA_real_
  if (f %in% names(grp2)) { v <- grp2[[f]]; if (all(v %in% 0:1)) { sup <- sum(v == 1); prec <- round(mean(!grp2$recoverable[v == 1]), 3) } }
  rows[[length(rows) + 1]] <- data.table(feature = paste0("abstain:", f), weight = round(ab$w[i], 3),
    direction = ifelse(ab$w[i] > 0, "top-1 more likely right", "top-1 less likely right (abstain/NO)"),
    support = sup, precision = prec, description = paste0(D(f), sprintf(" [abstain logit, standardized, fold sd %.2f; precision = share unrecoverable when firing]", ab$sd[i]))) }
# ranker gain on all data (descriptive only)
bst <- rank_fit(seq_len(nrow(cand)))
imp <- as.data.table(xgb.importance(model = bst))[1:20]
for (i in seq_len(nrow(imp))) { f <- imp$Feature[i]; base <- sub("(neither|both|x_only|y_only|equal|conflict|x_missing|y_missing|both_missing)$", "", f)
  rows[[length(rows) + 1]] <- data.table(feature = paste0("ranker:", f), weight = round(imp$Gain[i], 4), direction = "gain (no sign)",
    support = NA, precision = NA, description = paste0(D(base), " [xgb rank:pairwise gain share, fit on all groups]")) }
K <- rbindlist(rows)
fwrite(K, file.path(OUT, "KEY-FEATURES.csv"))
print(K[grepl("^ranker", feature), .(feature, weight)])
