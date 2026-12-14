# 04-rules: prep. Binarize features; build pick-level (group) and re-rank (pair) frames; error shapes.
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressPackageStartupMessages(library(data.table)); setDTthreads(3)
OUT <- "data-dev/model-lab/04-rules"
cand  <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")
folds <- fread("data-dev/model-lab/00-foundation/folds.csv")
source("data-dev/model-lab/00-foundation/eval.R")
g <- pf_lab_groups()
g <- merge(g, folds, by = "grant_id")
g[, pick_right := linkable & nzchar(rule_pick_d) & rule_pick_d == gt_d]

# ---- binarization (unsupervised thresholds on the whole shortlist; no labels) ----
drop <- c("grant_id","ein","ein_d","label","sample","verdict","rule_pick","rule_tier","ref_row",
          "name_x","name_y","rank_in_group","placeholder_y","dba_eq_legal_x","zip9_eq","bmf_found",
          "g_is_foreign","g_has_street","geo_zip9","veto_forprofit","veto_roman")
feat <- setdiff(names(cand), drop)
bins <- list(); desc <- character()
for (f in feat) {
  v <- cand[[f]]
  if (is.factor(v) || is.character(v)) {
    tb <- table(v); lv <- names(tb)[tb >= 30]
    for (l in lv) { nm <- sprintf("%s=%s", f, l); bins[[nm]] <- v == l }
  } else {
    u <- unique(v)
    if (length(u) <= 2) { if (length(u) == 2) bins[[f]] <- v == max(u) }
    else {
      qs <- unique(signif(quantile(v, c(.1, .25, .5, .75, .9), names = FALSE), 3))
      if (min(v) == 0) qs <- unique(c(qs[qs > 0], 1e-9))
      for (q in qs) { if (q <= min(v)) next
        nm <- if (q == 1e-9) sprintf("%s>0", f) else sprintf("%s>=%s", f, format(q))
        bins[[nm]] <- v >= q }
    }
  }
}
B <- as.data.table(bins); B <- B[, which(sapply(B, function(x) { s <- sum(x); s >= 15 && s <= length(x) - 15 })), with = FALSE]
cat("binary features:", ncol(B), "\n")
cand[, row := .I]

# ---- pick-level frame ----
cand[, pick_row := rule_pick == 1]
cand[, srank := frank(-rule_score, ties.method = "first"), by = grant_id]
pk <- cand[pick_row == TRUE, .(grant_id, row)]
# group aggregates over the non-pick candidates (no labels)
oth <- cand[pick_row == FALSE, .(
  o_any_anchor = any(fr_addr_anchor > 0), o_any_street = any(street_full_eq == 1),
  o_any_exact_zip = any(tok_despaced_eq == 1 & zip5_eq == 1), o_any_exact = any(tok_despaced_eq == 1),
  o_any_prior = any(fr_grantee_prior > 0), o_any_samefunder = any(fr_same_funder_any == 1),
  o_any_tie = FALSE), by = grant_id]
gap2 <- cand[, .(s1 = max(rule_score), s2 = if (.N > 1) sort(rule_score, decreasing = TRUE)[2] else 0), by = grant_id]
P <- cbind(pk[, .(grant_id)], B[pk$row])
setnames(P, names(P)[-1], paste0("p_", names(P)[-1]))
P <- merge(P, oth, by = "grant_id", all.x = TRUE)
for (c in grep("^o_", names(P), value = TRUE)) set(P, which(is.na(P[[c]])), c, FALSE)
P <- merge(P, gap2, by = "grant_id")
P[, o_any_tie := (s1 - s2) < 0.015]; P[, c("s1","s2") := NULL]
P <- merge(g[, .(grant_id, fold, linkable, recoverable, pick_right, verdict)], P, by = "grant_id")
cat("pick frame:", nrow(P), "groups\n")

# ---- re-rank frame: pick vs each of the top-10 non-pick candidates ----
cand[, nprank := frank(-rule_score, ties.method = "first"), by = .(grant_id, pick_row)]
alt <- cand[pick_row == FALSE & nprank <= 10, .(grant_id, row, ein_d, label, alt_score = rule_score, nprank)]
alt <- merge(alt, cand[pick_row == TRUE, .(grant_id, prow = row, pick_score = rule_score)], by = "grant_id")
R <- cbind(alt[, .(grant_id, ein_d, label, alt_score, pick_score, nprank)],
           setnames(B[alt$row], paste0("c_", names(B))),
           setnames(B[alt$prow], paste0("p_", names(B))))
R[, `d_tie` := (pick_score - alt_score) < 0.015]
R[, `d_gap<0.1` := (pick_score - alt_score) < 0.1]
R[, `d_gap<0.25` := (pick_score - alt_score) < 0.25]
R[, `d_second` := nprank == 1]
R <- merge(g[, .(grant_id, fold, pick_right)], R, by = "grant_id")
cat("rerank frame:", nrow(R), "rows,", R[, uniqueN(grant_id)], "groups; true alt in frame:", R[label == 1, uniqueN(grant_id)], "\n")
saveRDS(list(P = P, R = R, g = g), file.path(OUT, "frames.rds"))

# ---- error shapes ----
e <- readRDS(file.path(OUT, "err_frame.rds"))
pkf <- cand[pick_row == TRUE, .(grant_id, p_tokj = tok_jaccard, p_anyex = ein_any_name_exact, p_desp = tok_despaced_eq,
                                p_z = zip5_eq, p_c = city_eq, p_sib = sib_added, p_bo = kw_booster, p_ch = kw_chapter,
                                p_arm = arm_state, p_core = arm_core_eq, p_score = rule_score, p_sim = sim_tsort, p_cov_x = tok_idf_cov_x)]
trf <- cand[label == 1, .(grant_id, t_arm = arm_state, t_score = rule_score, t_srank = srank, t_core = arm_core_eq,
                          t_anyex = ein_any_name_exact, t_z = zip5_eq, t_c = city_eq)]
e <- merge(e[, .(grant_id, verdict, recoverable, name_x, pick_name, true_name, true_rank)], pkf, by = "grant_id", all.x = TRUE)
e <- merge(e, trf, by = "grant_id", all.x = TRUE)
army <- function(a) !is.na(a) & a %in% c("y_only", "both")
first2 <- function(a, b) { ta <- strsplit(a, " "); tb <- strsplit(b, " ")
  mapply(function(x, y) length(intersect(x[!x %in% c("THE","OF","AND","&")], y[!y %in% c("THE","OF","AND","&")])) >= 2 , ta, tb) }
e[, shape := fcase(
  verdict == "NO_ORG_INDIVIDUAL", "individual payee (NONE)",
  verdict == "NO_ORG_NOT_EXEMPT", "government / not-exempt body (NONE)",
  verdict == "NO_ORG_UNFINDABLE", "unfindable (NONE)",
  is.na(pick_name), "no candidates at all",
  !recoverable, "never retrieved (true EIN not among candidates)",
  is.na(true_name), "true EIN retrieved but outside the shortlist (rank 30+)",
  default = NA_character_)]
e[is.na(shape) & army(p_arm) != army(t_arm) & !is.na(true_name) & first2(toupper(pick_name), toupper(true_name)),
  shape := "entity vs its own foundation / arm"]
normk <- function(x) gsub("[^A-Z0-9]", "", toupper(gsub("^THE ", "", toupper(x))))
e[is.na(shape) & !is.na(true_name) & normk(pick_name) == normk(true_name), shape := "same legal name on two EINs (duplicate registration)"]
e[is.na(shape) & (p_desp == 1 | p_anyex == 1) & p_z == 0 & p_c == 0, shape := "exact-name collision at another address"]
e[is.na(shape) & (p_sib == 1 | p_bo == "y_only" | p_ch %in% c("y_only","both") |
   (first2(toupper(pick_name), toupper(true_name)) & grepl("UNIVERSITY|COLLEGE|HOSPITAL|RED CROSS|CITY OF HOPE|SCHOOL|PTSO|PTA|SYNOD", toupper(name_x)))),
  shape := "sibling / chapter / sub-unit of the same parent"]
e[is.na(shape) & abs(p_score - t_score) < 0.015, shape := "near-tie at the top broken the wrong way"]
e[is.na(shape) & (p_z == 1 | p_c == 1) & p_tokj < 0.5, shape := "place-word namesake (shares only the town/region word)"]
e[is.na(shape), shape := "other wrong pick (true lower by name score)"]
# secondary tag for NONE groups: what the cascade picked
e[grepl("NONE", shape), pick_shape := fcase(
  p_desp == 1 | p_anyex == 1, "exact-name namesake",
  p_sib == 1 | p_bo == "y_only", "sibling (booster/PTA/alumni) of the named body",
  army(p_arm), "foundation/arm of the named body",
  p_z == 1, "same-place other org", default = "other")]
# tie tag across all recoverable errors
e[, tie_top := !is.na(t_score) & abs(p_score - t_score) < 0.015]
tab <- e[, .N, by = shape][order(-N)]
print(tab); print(e[!is.na(pick_shape), .N, by = .(shape, pick_shape)][order(shape, -N)])
cat("recoverable errors where the true EIN is within 0.015 of the pick's score:", e[tie_top == TRUE, .N], "\n")
fwrite(e[, .(grant_id, verdict, shape, pick_shape, tie_top, name_x, pick_name, true_name, true_rank_by_score = t_srank,
             pick_score = round(p_score, 3), true_score = round(t_score, 3))][order(shape, grant_id)],
       file.path(OUT, "errors.csv"))
saveRDS(e, file.path(OUT, "err_shapes.rds"))
