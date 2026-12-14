# Round 2 build: detectors per identity, measured against gold, merged into a copy of the shortlist.
suppressPackageStartupMessages({library(data.table)})
setDTthreads(3); options(width = 200)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
FD <- "data-dev/model-lab/00-foundation"; OUT <- "data-dev/model-lab/05-detectors"
source(file.path(OUT, "detectors.R"))

full <- readRDS(file.path(FD, "candidates_full.rds"))
cand <- readRDS(file.path(FD, "candidates.rds"))
g    <- fread(file.path(FD, "groups.csv"))

# every rendering of each identity; a flag fires if it fires on any rendering
nm <- unique(full[, .(grant_id, name_x)])
pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
dcols <- setdiff(names(pp), "grant_id")
det <- pp[, lapply(.SD, max), by = grant_id, .SDcols = dcols]
det <- merge(det, pf_detect_crowding(full), by = "grant_id", all.x = TRUE)
det <- merge(g[, .(grant_id)], det, by = "grant_id", all.x = TRUE)
for (j in setdiff(names(det), "grant_id")) set(det, which(is.na(det[[j]])), j, 0)
fwrite(det, file.path(OUT, "detectors.csv"))

# measurement against gold: per flag, fires / NONE / linkable-but-not-recoverable
m <- merge(det, g[, .(grant_id, verdict, linkable, recoverable, rule_pick, correct_ein)], by = "grant_id")
m[, none := as.integer(!grepl("^ORG_FOUND", verdict))]
flags <- c("d_person", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ",
           "d_library", "d_gov_agency", "d_public_body", "d_team_no_booster", "d_church",
           "d_pta_state", "d_business", "d_private_school", "d_support_word", "d_no_good_cand")
meas <- rbindlist(lapply(flags, function(f) {
  s <- m[get(f) == 1]
  data.table(flag = f, fires = nrow(s), none = sum(s$none), none_rate = round(mean(s$none), 3),
             not_exempt = sum(s$verdict == "NO_ORG_NOT_EXEMPT"), individual = sum(s$verdict == "NO_ORG_INDIVIDUAL"),
             unfindable = sum(s$verdict == "NO_ORG_UNFINDABLE"),
             linkable_lost = sum(s$none == 0))
}))
meas[, base_rate := round(mean(m$none), 3)]
cat("== detector measurement (435 gold groups; base NONE rate", round(mean(m$none), 3), ")\n"); print(meas)
fwrite(meas, file.path(OUT, "DETECTOR-RELIABILITY.csv"))

for (q in c(0, 1, 2, 3)) cat(sprintf("d_n_hi90 >= log1p(%d+1): fires %d, NONE rate %.3f\n", q,
    m[d_n_hi90 >= log1p(q + 1), .N], m[d_n_hi90 >= log1p(q + 1), mean(none)]))

# coverage: NONE groups with any old or new cue
old <- unique(cand[, .(grant_id, old_cue = as.integer(g_looks_personal > 0 | g_flag_individual > 0 | g_flag_government > 0))])[, .(old_cue = max(old_cue)), by = grant_id]
m <- merge(m, old, by = "grant_id", all.x = TRUE)
m[, new_cue := as.integer(d_person | d_person_co_edu | d_scholar_words | d_public_body | d_church | d_pta_state | d_team_no_booster)]
cat("\n== NONE coverage by verdict (old cue / new cue / either)\n")
print(m[none == 1, .(n = .N, old = sum(old_cue, na.rm = TRUE), new = sum(new_cue), either = sum(pmax(old_cue, new_cue, na.rm = TRUE))), by = verdict])
cat("\n== flags firing on linkable groups (possible false alarms)\n")
lk <- m[none == 0 & new_cue == 1]
print(merge(lk, unique(full[, .(grant_id, name_x)])[, .SD[1], by = grant_id], by = "grant_id")[, .(grant_id, name_x, d_public_body, d_church, d_person, d_pta_state, d_team_no_booster)], nrows = 100)
cat("\n== NONE groups with no cue at all\n")
print(merge(m[none == 1 & new_cue == 0 & (is.na(old_cue) | old_cue == 0)], unique(full[, .(grant_id, name_x)])[, .SD[1], by = grant_id], by = "grant_id")[, .(verdict, name_x, d_n_hi90 = round(expm1(d_n_hi90)), d_best_cmp)], nrows = 100)

# shortlist copy with the detectors (group level, constant within group)
cand2 <- merge(cand, det, by = "grant_id", all.x = TRUE)
saveRDS(cand2, file.path(OUT, "candidates_r2.rds"))
cat("\nwrote candidates_r2.rds:", nrow(cand2), "rows,", ncol(cand2), "cols;", length(setdiff(names(det), "grant_id")), "detector columns\n")
