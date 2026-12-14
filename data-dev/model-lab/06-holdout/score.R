# 06-holdout/score.R -- the locked-holdout test. Everything is fitted and every threshold is
# fixed on the 435 training groups; the holdout is scored once, and only here.
#   cascade (current replay) | cascade + re-rank edits R1-R3 (+ P4 promote) | detector routes
#   xgb_noN (promote head) + abstain head with detectors (reject head)
suppressPackageStartupMessages({library(data.table); library(xgboost)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
HD <- "data-dev/model-lab/06-holdout"; DET_DIR <- "data-dev/model-lab/05-detectors"
source(file.path(DET_DIR, "common_xgb.R"))        # cand (train, with detectors), design(), FEAT_NON, DET, NTH
source(file.path(DET_DIR, "detectors.R"))
LOG <- file.path(HD, "HOLDOUT-RESULTS.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")

## ---- fixed thresholds, all from the training OOF (RESULTS.csv / 05-detectors) ----
T_YES_P95 <- 0.781849; T_YES_UTIL <- 0.806743; M_UTIL <- 0.05      # 03 xgb_noN free
T_KEEP_P95 <- 0.770568                                               # 03 xgb_noN keep_pick
Gtr <- readRDS(file.path(DET_DIR, "abstain-groups-03.rds"))
gtr <- fread("data-dev/model-lab/00-foundation/groups.csv")
Gtr <- merge(Gtr, gtr[, .(grant_id, recoverable)], by = "grant_id")
setorder(Gtr, P_det); Gtr[, cum := cumsum(!recoverable) / seq_len(.N)]
T_NO <- Gtr$P_det[max(which(Gtr$cum >= 0.95))]
say("fixed on training: YES p95 t=%.4f | utility t=%.4f m=%.2f | keep_pick p95 t=%.4f | reject head P<=%.4f", T_YES_P95, T_YES_UTIL, M_UTIL, T_KEEP_P95, T_NO)

## ---- holdout frame ----
ho  <- readRDS(file.path(HD, "candidates.rds")); hof <- readRDS(file.path(HD, "candidates_full.rds"))
gh  <- fread(file.path(HD, "groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick", "frozen_pick")))
nm <- unique(hof[, .(grant_id, name_x)])
pp <- cbind(nm[, .(grant_id)], pf_detect_person(nm$name_x), pf_detect_public(nm$name_x))
det <- pp[, lapply(.SD, max), by = grant_id, .SDcols = setdiff(names(pp), "grant_id")]
det <- merge(det, pf_detect_crowding(hof), by = "grant_id", all.x = TRUE)
det <- merge(gh[, .(grant_id)], det, by = "grant_id", all.x = TRUE)
for (j in setdiff(names(det), "grant_id")) set(det, which(is.na(det[[j]])), j, 0)
ho <- merge(ho, det, by = "grant_id", all.x = TRUE)
say("holdout: %d groups (%s); linkable %d, recoverable %d, NONE %d; shortlist rows %d",
    nrow(gh), paste(gh[, .N, verdict][, sprintf("%s=%d", verdict, N)], collapse = " "), sum(gh$linkable),
    sum(gh$recoverable), sum(gh$verdict != "ORG_FOUND"), nrow(ho))

## ---- promote head: xgb_noN refit on all training groups ----
tr <- copy(cand); setorder(ho, grant_id, -rule_score)
feats <- FEAT_NON
U <- rbind(tr[, ..feats], ho[, ..feats], fill = TRUE)
for (f in feats) if (is.factor(tr[[f]]) || is.factor(ho[[f]])) set(U, j = f, value = factor(as.character(U[[f]])))
X <- design(U, feats); Xtr <- X[seq_len(nrow(tr)), ]; Xho <- X[nrow(tr) + seq_len(nrow(ho)), ]
prm <- c(BASE, list(max_depth = 4L, eta = 0.05, min_child_weight = 5))
set.seed(7)
bst <- xgb.train(params = prm, data = xgb.DMatrix(Xtr, label = tr$label, nthread = NTH), nrounds = 350L, verbose = 0)
ho[, p := predict(bst, xgb.DMatrix(Xho, nthread = NTH))]

## ---- reject head: abstain ridge refit on all training groups ----
CORE <- c("lg_top", "gap", "ln", "old_person", "old_indiv", "old_gov", "rt_unknown")
DETF <- c("d_person_score", "d_person_co_edu", "d_scholar_words", "d_public_school", "d_public_univ",
          "d_library", "d_gov_agency", "d_public_body", "d_church", "d_pta_state", "d_team_no_booster",
          "d_private_school", "d_support_word", "d_n_hi90", "d_best_cmp")
ridge <- function(X, y, lam = 2) {
  mu <- colMeans(X); sd <- apply(X, 2, sd); sd[sd == 0] <- 1; Z <- cbind(1, sweep(sweep(X, 2, mu), 2, sd, "/"))
  b <- rep(0, ncol(Z)); P <- diag(c(0, rep(lam, ncol(Z) - 1)))
  for (i in 1:50) { pr <- plogis(drop(Z %*% b)); W <- pr * (1 - pr)
    bn <- drop(solve(crossprod(Z, Z * W) + P, crossprod(Z, W * drop(Z %*% b) + y - pr))); if (max(abs(bn - b)) < 1e-8) { b <- bn; break }; b <- bn }
  list(b = b, mu = mu, sd = sd)
}
rpred <- function(m, X) plogis(drop(cbind(1, sweep(sweep(X, 2, m$mu), 2, m$sd, "/")) %*% m$b))
hd <- ridge(as.matrix(Gtr[, c(CORE, DETF), with = FALSE]), Gtr$top_right)
setorder(ho, grant_id, -p)
GH <- ho[, .(top_ein = ein_d[1], top_p = p[1], p2 = if (.N > 1) p[2] else 0, n = .N,
             old_person = max(g_looks_personal), old_indiv = max(g_flag_individual), old_gov = max(g_flag_government),
             rt_unknown = as.integer(as.character(g_rtype[1]) == "other_unknown")), by = grant_id]
GH[, `:=`(lg_top = qlogis(pmin(pmax(top_p, 1e-4), 1 - 1e-4)), gap = top_p - p2, ln = log(n))]
GH <- merge(GH, det, by = "grant_id")
GH[, P_det := rpred(hd, as.matrix(GH[, c(CORE, DETF), with = FALSE]))]
GH <- merge(gh[, .(grant_id, verdict, linkable, recoverable, correct_ein, rule_tier, rule_pick)], GH, by = "grant_id", all.x = TRUE)

## ---- re-rank edits R1-R3 and P4 on the cascade's own pick (04-rules, fixed shapes) ----
c2 <- copy(ho); setorder(c2, grant_id, -rule_score)
c2[, any_anchor_other := (sum(fr_addr_anchor > 0) - (fr_addr_anchor > 0)) > 0, by = grant_id]
pk <- c2[rule_pick == 1, .(grant_id, p_stnum = as.character(stnum_state), p_kwf = as.character(kw_foundation), p_score = rule_score)]
alt <- c2[rule_pick == 0][, nprank := seq_len(.N), by = grant_id][nprank <= 10]
alt <- merge(alt, pk, by = "grant_id")
alt[, `:=`(R1 = fr_addr_anchor > 0 & txt_found == 1, R2 = as.character(stnum_state) == "equal" & p_stnum == "conflict",
           R3 = as.character(stnum_state) == "equal" & p_kwf == "y_only")]
sw <- rbindlist(lapply(c("R1", "R2", "R3"), function(r) alt[get(r) == TRUE][, .SD[which.max(rule_score)], by = grant_id][, .(grant_id, ein_d, rule = r)]))
sw <- sw[, .SD[1], by = grant_id]           # first rule in order wins
GH[, edit_pick := rule_pick]; GH[sw, on = "grant_id", `:=`(edit_pick = i.ein_d, edit_rule = i.rule)]
p4 <- c2[rule_pick == 1 & as.character(stnum_state) == "equal" & txt_has_program == 1 & !any_anchor_other, unique(grant_id)]
GH[, p4 := grant_id %in% p4 & !(grant_id %in% sw$grant_id)]

## ---- decisions ----
right <- function(ein) GH$linkable & !is.na(ein) & nzchar(ein) & ein == GH$correct_ein
summ <- function(name, yes, pick, no = rep(FALSE, nrow(GH))) {
  yes[is.na(yes)] <- FALSE; no[is.na(no)] <- FALSE; no <- no & !yes
  r <- right(pick); wy <- sum(yes & !r); ny <- sum(yes)
  data.table(system = name, top1 = round(100 * sum(r & GH$linkable) / sum(GH$linkable), 1),
             yes = ny, wrong_yes = wy, yes_prec = if (ny) round(100 * (ny - wy) / ny, 1) else NA_real_,
             yes_prec_upper_err = if (ny) round(100 * qbeta(0.95, wy + 1, ny - wy), 1) else NA_real_,
             recall = round(100 * sum(yes & r) / sum(GH$linkable), 1),
             no = sum(no), no_loss = sum(no & GH$recoverable), no_prec = if (sum(no)) round(100 * mean(!GH$recoverable[no]), 1) else NA_real_,
             auto = ny + sum(no))
}
GH[, `:=`(m_yes95 = top_p >= T_YES_P95, m_util = top_p >= T_YES_UTIL & gap >= M_UTIL,
          m_keep = top_p >= T_KEEP_P95 & top_ein == rule_pick, m_no = P_det <= T_NO)]
GH[, route := det[GH, on = "grant_id", (d_public_school == 1) | (d_person_co_edu == 1)]]
R <- rbind(
  summ("cascade (current replay)", GH$rule_tier == "YES", GH$rule_pick, GH$rule_tier == "NO"),
  summ("cascade + re-rank R1-R3", GH$rule_tier == "YES", GH$edit_pick, GH$rule_tier == "NO"),
  summ("cascade + R1-R3 + P4 promote", GH$rule_tier == "YES" | GH$p4, GH$edit_pick, GH$rule_tier == "NO"),
  summ("cascade + routes (public school, person c/o)", GH$rule_tier == "YES", GH$rule_pick, GH$rule_tier == "NO" | (GH$route & GH$rule_tier == "MAYBE")),
  summ("xgb promote p95 (free)", GH$m_yes95, GH$top_ein),
  summ("xgb promote utility (free)", GH$m_util, GH$top_ein),
  summ("xgb promote p95 (keep pick)", GH$m_keep, GH$rule_pick),
  summ("two heads: xgb p95 + reject head", GH$m_yes95, GH$top_ein, GH$m_no),
  summ("two heads: keep pick + reject head", GH$m_keep, GH$rule_pick, GH$m_no))
say("== HOLDOUT RESULTS (%d groups; thresholds fixed on training) ==\n%s", nrow(GH), dump(R))
say("re-rank switches: %s; switched right %d, switched away from a right pick %d",
    paste(GH[!is.na(edit_rule), .N, edit_rule][, sprintf("%s=%d", edit_rule, N)], collapse = " "),
    GH[!is.na(edit_rule), sum(right(edit_pick)[!is.na(edit_rule)])], GH[!is.na(edit_rule), sum(right(rule_pick)[!is.na(edit_rule)])])
say("detector routes on the holdout: %s", dump(GH[route == TRUE, .(grant_id, verdict, recoverable, rule_tier)]))
say("detector precision on the holdout:\n%s", dump(rbindlist(lapply(c("d_public_school", "d_public_body", "d_person_co_edu", "d_pta_state", "d_person", "d_church"), function(f) {
  x <- merge(det[get(f) == 1, .(grant_id)], gh, by = "grant_id"); data.table(flag = f, fires = nrow(x), none = sum(x$verdict != "ORG_FOUND"))}))))
fwrite(R, file.path(HD, "HOLDOUT-RESULTS.csv")); saveRDS(GH, file.path(HD, "holdout-groups-scored.rds"))
