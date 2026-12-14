# 15-probe2/yard.R -- stage 2 of the yardstick re-scoring (dev/GENOMIC-CASCADE.md section 9d, declared before this ran).
# Reads tables-mNN.rds (rescore.R); scores every table on five metrics with paired group bootstraps;
# derives each metric's hindsight; re-scores the probe's 9c calls against it. Writes YARD.txt, YARD-gains.csv, YARD-noise.csv.
suppressPackageStartupMessages(library(data.table)); setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/15-probe2")
options(width = 220)

v95 <- function(s, ok) { r <- ok[order(-s)]; k <- seq_along(r); a <- cumsum(r) / k >= 0.95; if (!any(a)) 0 else max(k[a]) / length(r) }
u95 <- function(s, ok) { r <- ok[order(-s)]; max(0, cumsum(r - 0.95)) / (0.05 * length(r)) }
ap50 <- function(s, ok) { r <- ok[order(-s)]; h <- ceiling(length(r) / 2); mean((cumsum(r) / seq_along(r))[1:h]) }
aucf <- function(s, y) { if (length(unique(y)) < 2) return(NA_real_); r <- rank(s); n1 <- sum(y == 1); n0 <- sum(y == 0); (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0) }
rnk <- function(T, i, task) if (task == "pick") mean(T$right[i][T$rec[i]] == 1) else aucf(T$top_p[i], T$right[i])

B <- 500; BI <- 40   # outer bootstraps; inner bootstraps for the bagged bv95
set.seed(20261216)
files <- sort(list.files(pattern = "^tables-m\\d+\\.rds$")); if (Sys.getenv("YARD_TEST") == "") stopifnot(length(files) == 12)
pr <- fread("PROBE2.csv")
G <- list(); N <- list()
for (f in files) {
  M <- readRDS(f); T <- M$T; n <- nrow(T$floor); task <- M$task
  idx <- matrix(sample.int(n, n * B, replace = TRUE), n)                 # shared across tables -> paired
  inner <- lapply(1:B, function(b) matrix(sample.int(n, n * BI, replace = TRUE), n))
  inner0 <- matrix(sample.int(n, n * BI, replace = TRUE), n)
  mets <- function(Tb) {
    ok <- Tb$right == 1; s <- Tb$top_p
    pt <- c(v95 = v95(s, ok), bv95 = mean(apply(inner0, 2, function(j) v95(s[j], ok[j]))), U95 = u95(s, ok), AP50 = ap50(s, ok), R = rnk(Tb, seq_len(n), task))
    bs <- t(sapply(1:B, function(b) { i <- idx[, b]
      c(v95 = v95(s[i], ok[i]), bv95 = mean(apply(inner[[b]], 2, function(j) { ii <- i[j]; v95(s[ii], ok[ii]) })),
        U95 = u95(s[i], ok[i]), AP50 = ap50(s[i], ok[i]), R = rnk(Tb, i, task)) }))
    list(pt = pt, bs = bs) }
  S <- lapply(T, mets)
  # sanity: v95 must reproduce 9c's oracle and probe numbers
  orc <- fread(sprintf("oracle-m%02d.csv", M$id)); pp <- fread(sprintf("probe-m%02d.csv", M$id))
  stopifnot(abs(S$floor$pt["v95"] - pp$floor_v95) < 1e-9, abs(S$ens$pt["v95"] - pp$ens_v95) < 1e-9,
            abs(S$labels$pt["v95"] - orc$v_lab2) < 1e-9, all(abs(sapply(M$grid, function(m) S[[m]]$pt["v95"]) - unlist(orc[, M$grid, with = FALSE])) < 1e-9))
  for (met in c("v95", "bv95", "U95", "AP50", "R")) {
    P <- function(t) S[[t]]$pt[[met]]; D <- function(a, b) S[[a]]$bs[, met] - S[[b]]$bs[, met]
    srch <- c(M$grid, "ens"); best_m <- srch[which.max(sapply(srch, P))]
    lev <- list(SEARCH = c(best_m, "floor"), LABELS = c("labels", M$base))
    if (!is.null(T$info)) lev$INFO <- c("info", M$base)
    gl <- rbindlist(lapply(names(lev), function(L) { a <- lev[[L]][1]; b <- lev[[L]][2]; d <- D(a, b)
      data.table(moment = M$id, metric = met, lever = L, gain = P(a) - P(b), lo = quantile(d, .05, na.rm = TRUE), hi = quantile(d, .95, na.rm = TRUE),
                 se = sd(d, na.rm = TRUE), via = paste(a, "-", b)) }))
    # hindsight: counts if lo > 0; acceptable if not significantly below the best counting lever
    cnt <- gl[lo > 0]; hs <- "STOP"
    if (nrow(cnt)) { bL <- cnt[which.max(gain), lever]
      acc <- sapply(cnt$lever, function(L) { if (L == bL) return(TRUE); d <- D(lev[[bL]][1], lev[[bL]][2]) - D(lev[[L]][1], lev[[L]][2]); quantile(d, .05, na.rm = TRUE) <= 0 })
      hs <- paste(sort(cnt$lever[acc]), collapse = "|") }
    gl[, hindsight := hs]; G[[length(G) + 1]] <- gl
    N[[length(N) + 1]] <- data.table(moment = M$id, metric = met, n = n, se_metric = sd(S$floor$bs[, met], na.rm = TRUE),
                                     se_pair = median(gl$se, na.rm = TRUE))
  }
  cat(sprintf("M%d done\n", M$id))
}
G <- rbindlist(G); N <- rbindlist(N)
N[, n_for_3pt := ceiling(n * (se_pair / (0.03 / 1.645))^2)]

# ---- re-score the probe's calls (9c's mapping) against each metric's hindsight ----
levs <- function(c) switch(c, "SEARCH" = "SEARCH", "SEARCH+LABELS" = c("SEARCH", "LABELS"), "BUY LABELS" = "LABELS", "RELABEL" = "LABELS",
                           "NEW INFORMATION" = "INFO", "STOP" = "STOP", "READ" = c("INFO", "STOP"))
hit <- function(c, h) any(levs(c) %in% strsplit(h, "\\|")[[1]])
H <- unique(G[, .(moment, metric, hindsight)])
H <- merge(H, pr[, .(moment, call, final)], by = "moment")
H[, `:=`(final_hit = mapply(hit, final, hindsight), auto_hit = mapply(hit, call, hindsight), labels_hit = mapply(hit, "BUY LABELS", hindsight),
         read_have_hit = mapply(hit, fifelse(moment %in% c(4, 5, 7, 11), "SEARCH+LABELS", final), hindsight))]

fwrite(G, "YARD-gains.csv"); fwrite(N, "YARD-noise.csv")
sink("YARD.txt")
cat("NOISE: SE of the metric (floor table) and median SE of a paired lever gain, by metric; n_for_3pt = groups needed to see +0.03 at one-sided 95%\n")
print(N[, .(se_metric = round(mean(se_metric, na.rm = TRUE), 4), se_pair = round(median(se_pair, na.rm = TRUE), 4),
            n_for_3pt_median = as.integer(median(n_for_3pt, na.rm = TRUE))), by = metric])
cat("\nPER MOMENT NOISE (se_pair)\n"); print(dcast(N, moment + n ~ metric, value.var = "se_pair")[, lapply(.SD, function(x) if (is.numeric(x)) round(x, 4) else x)])
cat("\nGAINS [90% paired interval] by metric\n")
G[, cell := sprintf("%+.3f [%+.3f,%+.3f]", gain, lo, hi)]
print(dcast(G, moment + lever ~ metric, value.var = "cell")[, .(moment, lever, v95, bv95, U95, AP50, R)])
cat("\nHINDSIGHT by metric (9c's fixed-band answer for reference)\n")
o9 <- rbindlist(lapply(list.files(pattern = "^oracle-m"), fread), fill = TRUE)[, .(moment, h9c = hindsight)]
print(merge(dcast(H, moment ~ metric, value.var = "hindsight")[, .(moment, v95, bv95, U95, AP50, R)], o9, by = "moment"))
cat("\nCHECK 1: restoring the hidden family significantly hurts (hi < 0) / significantly helps (lo > 0), of 7\n")
print(G[lever == "INFO", .(hurts = sum(hi < 0), helps = sum(lo > 0), point_negative = sum(gain < 0), n = .N), by = metric])
cat("\nCHECK 2: labels count (lo > 0) at moments 1 3 4 5 7\n"); print(G[lever == "LABELS" & moment %in% c(1, 3, 4, 5, 7), .(labels_count = sum(lo > 0)), by = metric])
cat("\nCHECK 3: moment 2 hindsight includes SEARCH\n"); print(H[moment == 2, .(metric, hindsight)])
cat("\nPROBE CALLS against each metric's hindsight (of 12)\n")
print(H[, .(final = sum(final_hit), automated = sum(auto_hit), always_labels = sum(labels_hit), read_HAVE_as_search_labels = sum(read_have_hit)), by = metric])
sink(); cat(readLines("YARD.txt"), sep = "\n")
