# 09-random/precision.R -- precision of the promote head's accepted cases on the simple random draw,
# against blind labels (labellers saw the cascade's pick, never the model's).
suppressPackageStartupMessages(library(data.table))
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); options(width = 200)
HD <- "data-dev/model-lab/09-random"
LOG <- file.path(HD, "PRECISION.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
G <- readRDS(file.path(HD, "random-scored.rds"))
T <- rbindlist(lapply(Sys.glob(file.path(HD, "accepted-0*-truth.csv")), fread, colClasses = "character"), fill = TRUE)
T[, correct_ein := gsub("[^0-9]", "", correct_ein)]
A <- merge(G[yes == TRUE | yes_keep == TRUE], T[, .(grant_id, verdict, correct_ein, confidence, note)], by = "grant_id", all.x = TRUE)
say("accepted (free or keep): %d; labelled: %d; verdicts: %s", nrow(A), A[!is.na(verdict), .N],
    paste(A[, .N, verdict][, sprintf("%s=%d", verdict, N)], collapse = " "))
A <- A[!is.na(verdict) & verdict != "UNRESOLVED"]
A[, ok := verdict == "ORG_FOUND" & top_ein == correct_ein]
A[, keep_ok := verdict == "ORG_FOUND" & rule_pick == correct_ein]
bu <- function(w, n) round(100 * qbeta(0.95, w + 1, n - w), 1)
row <- function(nm, sel, ok) data.table(set = nm, accepted = sum(sel), wrong = sum(sel & !ok),
  precision = round(100 * mean(ok[sel]), 1), err_upper95 = bu(sum(sel & !ok), sum(sel)))
R <- rbind(row("free, all tiers", A$yes, A$ok), row("free, MAYBE only", A$yes & A$rule_tier == "MAYBE", A$ok),
           row("keep pick, all tiers", A$yes_keep, A$keep_ok), row("keep pick, MAYBE only", A$yes_keep & A$rule_tier == "MAYBE", A$keep_ok),
           row("free, re-picked only", A$yes & A$top_is_rule != 1, A$ok))
say("== precision on the simple random draw (UNRESOLVED dropped) ==\n%s", dump(R))
fwrite(R, file.path(HD, "PRECISION.csv"))
say("by label confidence (free):\n%s", dump(A[yes == TRUE, .(n = .N, wrong = sum(!ok)), by = confidence]))
say("wrong (free):\n%s", dump(A[yes == TRUE & !ok, .(grant_id, recip_name, rule_tier, verdict, top_ein, top_name, correct_ein, p = round(top_p, 2))]))
