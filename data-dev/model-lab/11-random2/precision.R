# 11-random2/precision.R -- precision of both heads on the second simple random draw, from the
# blind labels of every accepted case (support-arm rule in force for the labellers).
suppressPackageStartupMessages(library(data.table)); setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
HD <- "data-dev/model-lab/11-random2"; LOG <- file.path(HD, "PRECISION.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
G <- readRDS(file.path(HD, "random-scored.rds"))
T <- rbindlist(lapply(Sys.glob(file.path(HD, "accepted-0*-truth.csv")), fread, colClasses = "character"))
T[, correct_ein := gsub("[^0-9]", "", correct_ein)]
say("labelled %d of %d accepted; verdicts: %s", nrow(T), G[, sum(yes_r3 | yes_keep_r3 | yes_r4 | yes_keep_r4)],
    paste(T[, .N, verdict][, sprintf("%s=%d", verdict, N)], collapse = " "))
G <- merge(G, T[, .(grant_id, verdict, correct_ein, confidence)], by = "grant_id", all.x = TRUE)
bu <- function(w, n) round(100 * qbeta(0.95, w + 1, n - w), 1)
row <- function(h, md, maybe_only) {
  acc <- G[[paste0(md, "_", h)]] & (!maybe_only | G$rule_tier == "MAYBE")
  ein <- if (md == "yes") G[[paste0("top_ein_", h)]] else G$rule_pick
  D <- G[acc & verdict != "UNRESOLVED"]; e <- ein[acc & G$verdict != "UNRESOLVED"]
  ok <- D$verdict == "ORG_FOUND" & e == D$correct_ein; ok[is.na(ok)] <- FALSE
  data.table(head = h, mode = ifelse(md == "yes", "free", "keep pick"), set = ifelse(maybe_only, "MAYBE only", "all tiers"),
             accepted = sum(acc), labelled = nrow(D), wrong = sum(!ok), precision = round(100 * mean(ok), 1), err_upper95 = bu(sum(!ok), nrow(D)))
}
R <- rbindlist(lapply(c("r3", "r4"), function(h) rbindlist(lapply(c("yes_keep", "yes"), function(md) rbindlist(lapply(c(TRUE, FALSE), function(mo) row(h, md, mo)))))))
say("== precision on simple random draw 2 (UNRESOLVED dropped) ==\n%s", dump(R)); fwrite(R, file.path(HD, "PRECISION.csv"))
for (h in c("r3", "r4")) { W <- G[rule_tier == "MAYBE" & (get(paste0("yes_", h)) | get(paste0("yes_keep_", h))) & verdict != "UNRESOLVED"]
  W[, pick := fifelse(get(paste0("yes_", h)), get(paste0("top_ein_", h)), rule_pick)]
  W <- W[!(verdict == "ORG_FOUND" & pick == correct_ein)]
  say("wrong on MAYBE, head %s (either mode):\n%s", h, dump(W[, .(grant_id, recip_name, verdict, pick, correct_ein, confidence)])) }
