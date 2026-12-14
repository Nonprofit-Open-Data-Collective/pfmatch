# Round 3 training frame: the 435 gold groups + the 188 holdout-1 groups (now spent as a test),
# with detectors and truncation features; 5 folds by group. Writes train3.rds and groups3.csv.
suppressPackageStartupMessages(library(data.table)); setDTthreads(3); options(width = 200)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
L <- "data-dev/model-lab"; OUT <- file.path(L, "08-round3")
source(file.path(L, "05-detectors/detectors.R")); source(file.path(OUT, "truncation.R"))

det_for <- function(full, ids) {
  nm <- unique(full[, .(grant_id, name_x)])
  pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
  d <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
  d <- merge(d, pf_detect_crowding(full), by = "grant_id", all.x = TRUE)
  d <- merge(data.table(grant_id = ids), d, by = "grant_id", all.x = TRUE)
  for (j in setdiff(names(d), "grant_id")) set(d, which(is.na(d[[j]])), j, 0)
  d
}
build_set <- function(dir, src) {
  c0 <- readRDS(file.path(dir, "candidates.rds")); f0 <- readRDS(file.path(dir, "candidates_full.rds"))
  g0 <- fread(file.path(dir, "groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
  c0 <- merge(c0, det_for(f0, g0$grant_id), by = "grant_id", all.x = TRUE)
  c0 <- merge(c0, pf_trunc_features(c0), by = c("grant_id", "ein_d"))
  c0[, src := src]; g0[, src := src]
  list(c = c0, g = g0)
}
A <- build_set(file.path(L, "00-foundation"), "gold")
B <- build_set(file.path(L, "06-holdout"), "holdout1")
tr <- rbind(A$c, B$c, fill = TRUE)
for (f in names(tr)) if (is.factor(A$c[[f]]) || is.factor(B$c[[f]])) set(tr, j = f, value = factor(as.character(tr[[f]])))
gg <- rbind(A$g[, .(grant_id, verdict, linkable, recoverable, correct_ein, rule_tier, rule_pick, src)],
            B$g[, .(grant_id, verdict, linkable, recoverable, correct_ein, rule_tier, rule_pick, src)])
fo <- fread(file.path(L, "00-foundation/folds.csv"))
set.seed(20261215)
fb <- B$g[, .(grant_id, strat = fifelse(recoverable, "recov", fifelse(linkable, "link_noret", "none")))][order(grant_id)]
fb[, fold := sample(rep_len(1:5, .N)), by = strat]
gg <- merge(gg, rbind(fo, fb[, .(grant_id, fold)]), by = "grant_id")
tr <- merge(tr, gg[, .(grant_id, fold)], by = "grant_id")
cat(sprintf("train3: %d rows, %d groups (%s); recoverable %d, NONE %d\n", nrow(tr), uniqueN(tr$grant_id),
            paste(gg[, .N, src][, sprintf("%s=%d", src, N)], collapse = " "), sum(gg$recoverable), sum(gg$verdict != "ORG_FOUND")))

# measurement: is the extending candidate the true one?
m <- tr[, .(grant_id, label, tr_extends, tr_drops_while_other_extends, rule_pick)]
cat("\n== truncation features vs labels (623 groups) ==\n")
cat(sprintf("groups with a cut-length name and an extending candidate: %d\n", m[tr_extends == 1, uniqueN(grant_id)]))
cat(sprintf("  extending candidate is the true EIN: %d rows of %d (%d groups have the true EIN among extenders)\n",
            m[tr_extends == 1, sum(label)], m[tr_extends == 1, .N], m[tr_extends == 1 & label == 1, uniqueN(grant_id)]))
cat(sprintf("  rows that drop the cut word while another extends: %d, true EIN among them %d\n",
            m[tr_drops_while_other_extends == 1, .N], m[tr_drops_while_other_extends == 1, sum(label)]))
cat(sprintf("  cascade picks that drop the cut word while another extends: %d (right %d)\n",
            m[tr_drops_while_other_extends == 1 & rule_pick == 1, .N], m[tr_drops_while_other_extends == 1 & rule_pick == 1, sum(label)]))
saveRDS(tr, file.path(OUT, "train3.rds")); fwrite(gg, file.path(OUT, "groups3.csv"))
