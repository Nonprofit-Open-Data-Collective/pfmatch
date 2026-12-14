# 02-choice extra variant: ranker + a reject-oriented group model (target = true EIN in the shortlist).
PF_DEFS_ONLY <- TRUE
tryCatch(source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/02-choice/model.R"),
         error = function(e) if (!grepl("defs loaded", conditionMessage(e))) stop(e))
A <- readRDS(file.path(OUT, "oof_all.rds"))
t0 <- Sys.time(); f <- rank_abstain_cv("rank:pairwise", AB_FULL, target = "any_right")
sec <- as.numeric(Sys.time() - t0, units = "secs")
A$fits$rank_pw_anyright <- f
A$res$rank_pw_anyright <- ev(f$oof, "rank_pw_anyright", ncol(MM) + length(AB_FULL), round(sec, 1))
show(A$res$rank_pw_anyright)
saveRDS(A, file.path(OUT, "oof_all.rds"))
