# Round 3: truncation features. Filed recipient names are often cut at ~35 characters
# ("... HEALTH SERVICES FOUN", "... ALUMNI ASSOCIA"). The holdout showed the model then
# preferring a candidate that simply lacks the cut word (the hospital, not its foundation).
# Pair level, from name_x (filed) and name_y (candidate); no label is read.
suppressPackageStartupMessages(library(data.table))

.tr_toks <- function(s) strsplit(trimws(gsub("\\s+", " ", gsub("[^A-Z0-9 ]", " ", toupper(s)))), " ", fixed = TRUE)

pf_trunc_features <- function(cand, cut_min = 30L, cut_max = 40L) {
  d <- cand[, .(grant_id, ein_d, name_x, name_y)]
  nx <- nchar(d$name_x)
  tx <- .tr_toks(d$name_x); ty <- .tr_toks(d$name_y)
  tail <- vapply(tx, function(t) if (length(t)) t[length(t)] else "", "")
  head_toks <- lapply(tx, function(t) if (length(t) > 1) t[-length(t)] else character())
  eq   <- mapply(function(a, ys) nzchar(a) && a %in% ys, tail, ty)
  pre  <- mapply(function(a, ys) nchar(a) >= 3 && !(a %in% ys) && any(startsWith(ys, a) & nchar(ys) > nchar(a) & ys != paste0(a, "S") & ys != paste0(a, "ES")), tail, ty)
  miss <- mapply(function(a, ys) nchar(a) >= 2 && !(a %in% ys) && !any(startsWith(ys, a)), tail, ty)
  hcov <- mapply(function(h, ys) if (length(h)) mean(h %in% ys) else 1, head_toks, ty)
  cut <- nx >= cut_min & nx <= cut_max
  d[, `:=`(tr_x_cut_len = as.integer(cut),
           tr_tail_prefix = as.integer(pre),          # the candidate completes the last filed word
           tr_tail_missing = as.integer(miss),        # the candidate has nothing for the last filed word
           tr_head_cov = hcov,                        # share of the filed words before the last one that the candidate has
           tr_extends = as.integer(cut & pre & hcov >= 0.75))]
  d[, tr_q_any_extends := as.integer(any(tr_extends == 1L)), by = grant_id]
  d[, tr_drops_while_other_extends := as.integer(tr_q_any_extends == 1L & tr_extends == 0L & tr_tail_missing == 1L)]
  d[, .(grant_id, ein_d, tr_x_cut_len, tr_tail_prefix, tr_tail_missing, tr_head_cov, tr_extends,
        tr_q_any_extends, tr_drops_while_other_extends)]
}
TRUNC_FEATS <- c("tr_x_cut_len", "tr_tail_prefix", "tr_tail_missing", "tr_head_cov", "tr_extends",
                 "tr_q_any_extends", "tr_drops_while_other_extends")
