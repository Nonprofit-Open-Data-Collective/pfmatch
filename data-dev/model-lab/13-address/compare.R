# 13-address/compare.R -- round 5 (address pass) vs round 4, out of fold, same groups, folds and labels.
suppressMessages(library(data.table)); options(width = 200)
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab")
LOG <- "13-address/COMPARE.txt"; cat("", file = LOG); say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
g4 <- readRDS("10-round4/oof4.rds")$noN_trunc$G; g5 <- readRDS("13-address/oof5.rds")$noN_trunc$G
k <- c("grant_id", "linkable", "recoverable", "top_label", "yes", "yes_keep", "no", "top_p")
G <- merge(g4[, ..k], g5[, ..k], by = c("grant_id", "linkable"), suffixes = c("4", "5"))
say("groups compared: %d (matchable %d)", nrow(G), sum(G$linkable))
say("recoverable: r4 %d -> r5 %d (newly %d, lost %d)", sum(G$recoverable4), sum(G$recoverable5), G[!recoverable4 & recoverable5, .N], G[recoverable4 & !recoverable5, .N])
N <- G[!recoverable4 & recoverable5]
say("the %d newly recoverable: right EIN ranked first %d; promoted free %d (right %d); keep-pick %d (right %d)",
    nrow(N), sum(N$top_label5), sum(N$yes5), N[yes5 == TRUE, sum(top_label5)], sum(N$yes_keep5), N[yes_keep5 == TRUE, sum(top_label5)])
O <- G[recoverable4 & recoverable5]
say("groups recoverable in both (%d): top-1 r4 %d -> r5 %d; free YES %d -> %d; keep %d -> %d",
    nrow(O), sum(O$top_label4), sum(O$top_label5), sum(O$yes4), sum(O$yes5), sum(O$yes_keep4), sum(O$yes_keep5))
tab <- function(v4, v5, lab4, lab5) data.table(round = c("r4", "r5"), accepted = c(sum(v4), sum(v5)),
  wrong = c(sum(v4 & !lab4), sum(v5 & !lab5)))
say("free mode, all groups:\n%s", dump(tab(G$yes4, G$yes5, G$top_label4 == 1, G$top_label5 == 1)))
say("keep-pick mode, all groups:\n%s", dump(tab(G$yes_keep4, G$yes_keep5, G$top_label4 == 1, G$top_label5 == 1)))
say("safe NO (reject): r4 %d (on matchable %d) -> r5 %d (on matchable %d)", sum(G$no4), G[no4 & linkable, .N], sum(G$no5), G[no5 & linkable, .N])
say("NONE groups (%d): median top score r4 %.3f -> r5 %.3f; share with top score > 0.5: %.2f -> %.2f",
    G[linkable == FALSE, .N], G[linkable == FALSE, median(top_p4)], G[linkable == FALSE, median(top_p5)],
    G[linkable == FALSE, mean(top_p4 > 0.5)], G[linkable == FALSE, mean(top_p5 > 0.5)])

## ---- router: use the r5 decision only where r5's top pick came via the address pass ----
tr5 <- readRDS("13-address/train5.rds")[, .(grant_id, ein_d, pass = as.character(pass))]
k2 <- c("grant_id", "top_ein")
G <- merge(G, g5[, ..k2], by = "grant_id"); G <- merge(G, g4[, .(grant_id, top_ein4 = top_ein)], by = "grant_id")
G[tr5, on = c("grant_id", top_ein = "ein_d"), pass5 := i.pass]
G[, via_addr := pass5 %in% "D3-address"]
say("\nrouter: r5's top pick came via the address pass in %d groups (%d of them right)", sum(G$via_addr), G[via_addr == TRUE, sum(top_label5)])
H <- G[, .(top = fifelse(via_addr, top_label5, top_label4), yes = fifelse(via_addr, yes5, yes4),
           keep = fifelse(via_addr, yes_keep5, yes_keep4), linkable, recoverable = recoverable4 | recoverable5)]
res <- data.table(model = c("r4", "r5", "router r4 / r5-if-address"),
  top1_matchable = round(100 * c(G[linkable == TRUE, mean(top_label4)], G[linkable == TRUE, mean(top_label5)], H[linkable == TRUE, mean(top)]), 1),
  free_yes = c(sum(G$yes4), sum(G$yes5), sum(H$yes)), free_wrong = c(G[yes4 == TRUE, sum(top_label4 == 0)], G[yes5 == TRUE, sum(top_label5 == 0)], H[yes == TRUE, sum(top == 0)]),
  keep_yes = c(sum(G$yes_keep4), sum(G$yes_keep5), sum(H$keep)), keep_wrong = c(G[yes_keep4 == TRUE, sum(top_label4 == 0)], G[yes_keep5 == TRUE, sum(top_label5 == 0)], H[keep == TRUE, sum(top == 0)]))
say("%s", dump(res))
say("note: the router is evaluated on the same out-of-fold scores it was designed from (one rule, no tuning); it needs a fresh draw.")
