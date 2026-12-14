# 15-probe2/score2.R -- final calls (after reads) against oracle hindsight; pre-registered rule in GENOMIC-CASCADE.md 9c.
suppressPackageStartupMessages(library(data.table)); setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/15-probe2")
p <- rbindlist(lapply(list.files(pattern = "^probe-m.*csv"), fread)); o <- rbindlist(lapply(list.files(pattern = "^oracle-m.*csv"), fread), fill = TRUE)
key <- unique(fread("packets/key-4-5-7-8-11.csv")[, .(moment, code)])
rd <- rbindlist(lapply(key$code, function(cd) fread(file.path("reads", paste0(cd, ".csv")))[, code := cd]))
rd[, class := toupper(trimws(class))]
V <- rd[, .(n = .N, LABEL = sum(class == "LABEL"), HAVE = sum(class == "HAVE"), RECORD = sum(class == "RECORD"), OUTSIDE = sum(class == "OUTSIDE")), by = code]
V[, verdict := fifelse(LABEL >= n / 2, "RELABEL", fifelse(RECORD >= (n - LABEL) / 2, "NEW INFORMATION", "STOP"))]
V <- merge(key, V, by = "code")
x <- merge(p[, .(moment, name, n_node, floor_v95, ens_v95, head, lo, hi, curve_gain, call)], o[, .(moment, g_search, g_labels, g_info, hindsight)], by = "moment")
x <- merge(x, V[, .(moment, read = sprintf("L%d H%d R%d O%d", LABEL, HAVE, RECORD, OUTSIDE), verdict)], by = "moment", all.x = TRUE)
x[, final := fifelse(call == "READ", verdict, call)]
lev <- function(c) switch(c, "SEARCH" = "SEARCH", "SEARCH+LABELS" = c("SEARCH", "LABELS"), "BUY LABELS" = "LABELS", "RELABEL" = "LABELS",
                          "NEW INFORMATION" = "INFO", "STOP" = "STOP", "READ" = c("INFO", "STOP"))
hit <- function(c, h) any(lev(c) %in% strsplit(h, "\\|")[[1]])
x[, auto_hit := mapply(hit, call, hindsight)][, final_hit := mapply(hit, final, hindsight)]
x[, always_labels := mapply(hit, "BUY LABELS", hindsight)]
num <- c("floor_v95", "ens_v95", "head", "lo", "hi", "curve_gain", "g_search", "g_labels", "g_info"); x[, (num) := lapply(.SD, round, 3), .SDcols = num]
sink("PROBE2.txt"); options(width = 250); print(x[, !"name"]); cat("\n"); print(x[, .(moment, name)])
cat(sprintf("\nfinal calls matching hindsight: %d of %d (pre-registered pass: >= 10)\n", sum(x$final_hit), nrow(x)))
cat(sprintf("automated stage alone: %d of %d\nconstant 'buy labels' baseline: %d of %d\n", sum(x$auto_hit), nrow(x), sum(x$always_labels), nrow(x)))
cat(sprintf("hidden family lowered vol95 in %d of %d moments that had one\n", sum(x$g_info < 0, na.rm = TRUE), sum(!is.na(x$g_info)))); sink()
fwrite(x, "PROBE2.csv"); cat(readLines("PROBE2.txt"), sep = "\n")
