# Round 5 (13-address): the round-4 frame rebuilt from a re-match WITH the D3-address pass.
# Same relabels (10-round4/relabel-*-truth.csv) and the same folds as round 4 (groups4.csv).
# Address-pass pairs are added to the shortlist even below the rule-score cut (ADDR_SHORT).
# Was: Round 4 training frame: gold 435 + holdout 1 + holdout 2, with the public-body groups relabelled
# under the support-arm rule (10-round4/relabel-0N-truth.csv). Writes train4.rds and groups4.csv.
suppressPackageStartupMessages(library(data.table)); setDTthreads(3); options(width = 200)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
L <- "data-dev/model-lab"; OUT <- file.path(L, "13-address"); R4 <- file.path(L, "10-round4")
source(file.path(L, "05-detectors/detectors.R")); source(file.path(L, "08-round3/truncation.R"))
det_for <- function(full, ids) {
  nm <- unique(full[, .(grant_id, name_x)])
  pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
  d <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
  d <- merge(d, pf_detect_crowding(full), by = "grant_id", all.x = TRUE)
  d <- merge(data.table(grant_id = ids), d, by = "grant_id", all.x = TRUE)
  for (j in setdiff(names(d), "grant_id")) set(d, which(is.na(d[[j]])), j, 0)
  d
}
ADDR_SHORT <- !identical(Sys.getenv("ADDR_SHORT"), "0")
build_set <- function(dir, src) {
  c0 <- readRDS(file.path(dir, "candidates.rds")); f0 <- readRDS(file.path(dir, "candidates_full.rds"))
  if (ADDR_SHORT) { ad <- f0[as.character(pass) == "D3-address" & in_shortlist == FALSE, !"in_shortlist"]
    cat(sprintf("%s: %d address-pass pairs added to the shortlist\n", src, nrow(ad))); c0 <- rbind(c0, ad, fill = TRUE) }
  g0 <- fread(file.path(dir, "groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
  c0 <- merge(c0, det_for(f0, g0$grant_id), by = "grant_id", all.x = TRUE)
  c0 <- merge(c0, pf_trunc_features(c0), by = c("grant_id", "ein_d"))
  c0[, src := src]; g0[, src := src]
  list(c = c0, g = g0[, .(grant_id, verdict, linkable, recoverable, correct_ein, rule_tier, rule_pick, src)])
}
S <- list(build_set(file.path(OUT, "gold"), "gold"), build_set(file.path(OUT, "h1"), "holdout1"),
          build_set(file.path(OUT, "h2"), "holdout2"))
tr <- rbindlist(lapply(S, `[[`, "c"), fill = TRUE)
for (f in names(tr)) if (any(sapply(S, function(s) is.factor(s$c[[f]])))) set(tr, j = f, value = factor(as.character(tr[[f]])))
gg <- rbindlist(lapply(S, `[[`, "g"))

# ---- relabel under the support-arm rule ----
rl <- rbindlist(lapply(Sys.glob(file.path(R4, "relabel-*-truth.csv")), fread, colClasses = "character"))
rl[, correct_ein := gsub("[^0-9]", "", correct_ein)]
stopifnot(all(rl$grant_id %in% gg$grant_id), !anyDuplicated(rl$grant_id))
ch <- merge(gg[, .(grant_id, src, old = verdict, old_ein = correct_ein)], rl[, .(grant_id, new = verdict, new_ein = correct_ein, confidence)], by = "grant_id")
cat("relabel transitions:\n"); print(ch[, .N, .(old, new)][order(-N)])
drop <- rl[verdict == "UNRESOLVED", grant_id]
gg[rl, on = "grant_id", `:=`(verdict = i.verdict, correct_ein = i.correct_ein)]
gg <- gg[!grant_id %in% drop]; tr <- tr[!grant_id %in% drop]
gg[, linkable := verdict == "ORG_FOUND" & nzchar(correct_ein)]
tr[gg, on = "grant_id", label := as.integer(i.linkable & ein_d == i.correct_ein)]
gg[tr[, .(rec = any(label == 1L)), grant_id], on = "grant_id", recoverable := i.rec]
gg[is.na(recoverable), recoverable := FALSE]
cat(sprintf("relabelled to ORG_FOUND: %d (EIN among candidates: %d); dropped UNRESOLVED: %d\n",
            ch[new == "ORG_FOUND", .N], gg[grant_id %in% ch[new == "ORG_FOUND", grant_id], sum(recoverable)], length(drop)))

# ---- folds: keep round-3 folds, new random folds for holdout 2 ----
f4 <- fread(file.path(R4, "groups4.csv"))[, .(grant_id, fold)]
gg <- merge(gg, f4, by = "grant_id")
tr <- merge(tr[, !"fold"], gg[, .(grant_id, fold)], by = "grant_id")
cat(sprintf("train5: %d rows, %d groups (%s); recoverable %d, NONE %d\n", nrow(tr), uniqueN(tr$grant_id),
            paste(gg[, .N, src][, sprintf("%s=%d", src, N)], collapse = " "), sum(gg$recoverable), sum(gg$verdict != "ORG_FOUND")))
saveRDS(tr, file.path(OUT, "train5.rds")); fwrite(gg, file.path(OUT, "groups5.csv"))
