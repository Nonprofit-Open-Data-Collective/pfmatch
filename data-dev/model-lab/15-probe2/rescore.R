# 15-probe2/rescore.R -- stage 1 of the yardstick re-scoring (section 9d of dev/GENOMIC-CASCADE.md).
# Recomputes every out-of-fold score table behind the twelve moments' oracle and probe, and saves them all
# (probe2.R saved only the vol95 summaries). Shares probe2.R's setup code by evaluating it up to run_moment().
# Usage: NTH=6 Rscript rescore.R 1,2,3      -> writes tables-mNN.rds
src <- readLines("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/15-probe2/probe2.R")
src <- src[seq_len(grep("^run_moment <- function", src) - 1)]
src <- sub('sprintf("log-%s.txt"', 'sprintf("rescore-log-%s.txt"', src, fixed = TRUE)   # never touch probe2's logs
eval(parse(text = src))

tables_for <- function(s) {
  t0 <- Sys.time(); sub <- !is.null(s$node)
  if (s$task == "pick") {
    X <- XA[, cols_of(s$F), drop = FALSE]; y <- Y; g <- GRP; fold <- FOLD
    XW <- if (length(s$W)) XA[, cols_of(c(s$F, s$W)), drop = FALSE] else NULL
    in_s <- g %in% s$samp; in_r <- g %in% s$res; in_n <- in_s & (if (sub) g %in% s$node else TRUE)
    if (sub) { ind <- as.numeric(g %in% s$node); X <- cbind(X, node_ind = ind); if (!is.null(XW)) XW <- cbind(XW, node_ind = ind) }
    Xp <- if (sub) X[, colnames(X) != "node_ind", drop = FALSE] else X
    score <- function(p) { T <- top_of(g[in_n], p[in_n], y[in_n]); T[, rec := REC[g] %in% TRUE]; T }
    floorT <- if (s$floor == "rule") score(tr$rule_score) else score(oof("lab", Xp, y, g, fold, in_s, in_n))
    grid <- c("lab", "deep", "rf", "lin", "rank"); base <- "lab"
  } else {
    D <- GT[grant_id %in% c(s$samp, s$res)]; g <- D$grant_id; y <- as.integer(!D$recoverable); fold <- D$fold
    X <- as.matrix(D[, s$F, with = FALSE]); XW <- if (length(s$W)) as.matrix(D[, c(s$F, s$W), with = FALSE]) else NULL; Xp <- X
    in_s <- g %in% s$samp; in_r <- g %in% s$res; in_n <- in_s
    score <- function(p) data.table(g = g[in_n], top_p = p[in_n], right = y[in_n])
    floorT <- score(oof("ridge", Xp, y, g, fold, in_s, in_n))
    grid <- c("ridge", "lab", "deep", "rf", "lin"); base <- "ridge"
  }
  pr <- readRDS(file.path(OUT, sprintf("probe-m%02d.rds", s$id)))
  TB <- list(floor = floorT, ens = pr$ens)
  for (m in grid) TB[[m]] <- score(oof(m, X, y, g, fold, in_s, in_n))
  TB$labels <- score(oof(base, X, y, g, fold, in_s, in_n, reserve = in_r))
  if (!is.null(XW)) TB$info <- score(oof(base, XW, y, g, fold, in_s, in_n))
  # half-label curve tables (the probe's 'rising' check), same draws as probe2.R
  for (r in 1:2) { set.seed(7 + r); ug <- unique(g[in_s]); keepg <- sample(ug, round(length(ug) / 2))
    TB[[paste0("half", r)]] <- score(oof("xgbp", X, y, g, fold, in_s & g %in% keepg, in_n)) }
  TB$full_xgbp <- score(pr$P[, "xgbp"])
  stopifnot(all(sapply(TB, function(T) identical(T$g, floorT$g))))
  saveRDS(list(id = s$id, name = s$name, task = s$task, base = base, grid = grid, T = TB), file.path(OUT, sprintf("tables-m%02d.rds", s$id)))
  say("M%d tables saved (%s)  %.1f min", s$id, paste(names(TB), collapse = " "), as.numeric(difftime(Sys.time(), t0, units = "mins")))
}
for (s in SPEC[IDS]) tables_for(s)
say("done")
