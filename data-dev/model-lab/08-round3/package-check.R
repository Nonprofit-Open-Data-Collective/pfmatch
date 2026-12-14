# =============================================================================
# pfmatch model lab, 08-round3: check the packaged promote head against the lab.
#
#   Rscript "data-dev/model-lab/08-round3/package-check.R"   (from the project root)
#
# Re-runs the holdout-2 identities through the cascade (the matching steps of
# 00-foundation/01-match.R with LAB_SET=holdout, ~17 min), builds the context
# with pf_promote_context() the way build.R did (grant rows and frame lookups
# from the TRI-V2 frame, the scored identities left out of it), scores with
# the package, and compares with the lab's score2.R:
#   * per-pair p against the lab's p recomputed from 07-holdout2/candidates.rds
#     with score2.R's own design() + model (score2.R keeps only group tops)
#   * per-group top_p / top EIN against holdout2-scored.rds, element 2
#     (noN_trunc, no truncation rule)
#   * the YES sets (free at t95, keep pick at tk), and pf_promote_maybe() itself
# Target: identical YES sets and max |dp| < 1e-6.
#
# The re-match is cached under $TEMP/pfmatch-package-check (set
# PF_CHECK_REMATCH=1 to force it). Writes nothing under data-dev/.
# =============================================================================
t_start <- Sys.time()
suppressPackageStartupMessages({ library(data.table); library(npmatch); library(xgboost) })
setDTthreads(4)
if (!file.exists("DESCRIPTION")) setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressMessages(devtools::load_all(".", quiet = TRUE))
L <- "data-dev/model-lab"; OUT <- file.path(L, "08-round3"); HD <- file.path(L, "07-holdout2"); DD <- "data-dev"
CACHE <- file.path(Sys.getenv("TEMP", tempdir()), "pfmatch-package-check"); dir.create(CACHE, FALSE, TRUE)
say <- function(...) message(format(Sys.time(), "%H:%M:%S "), sprintf(...))
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")

## ---- 1. re-match the holdout-2 identities (01-match.R, LAB_SET=holdout) ------
rdc <- function(p) as.data.table(utils::read.csv(p, colClasses = "character"))
lab <- rdc(file.path(HD, "holdout-cases.csv"))
x <- readRDS(file.path(DD, "TRI-V2-MATCH.rds"))
st <- as.data.table(x$status); g <- as.data.table(x$grants); rm(x); invisible(gc())
frozen <- st[grant_id %in% lab$grant_id]
stopifnot(nrow(frozen) == nrow(lab))
G <- g[recipient_uid %in% frozen$recipient_uid]
G[frozen, on = "recipient_uid", identity := i.grant_id]
mf <- file.path(CACHE, "rematch.rds")
ref <- readRDS(file.path(DD, "REF-augmented.rds"))
if (file.exists(mf) && !identical(Sys.getenv("PF_CHECK_REMATCH"), "1")) {
  mm <- readRDS(mf); m <- mm$m; prep_grants <- mm$prep_grants; rm(mm)
  say("re-match read from %s", mf)
} else {
  derived <- c("grant_id", "recip_name", "recip_name_alt", "recip_name_l1", "recip_name_l2", "name_truncated",
    "name_line2_use", "recip_street", "recip_unit", "recip_city", "recip_state", "recip_state_raw", "recip_zip5",
    "is_foreign", "recipient_type", "recipient_type_detail", "status_norm", "looks_personal", "flag_individual",
    "flag_government", "has_name", "has_address", "in_scope", "oos_reason", "name_from_street", "recipient_uid",
    "recipient_n", "status", "ein", "bmf_name", "score", "match_pass", "key", "recipient_key", "recipient_id")
  raw <- G[, setdiff(names(G), c(derived, "identity")), with = FALSE]
  prep <- pf_prepare(as.data.frame(raw), verbose = FALSE)
  say("pf_prepare: %d identities (%d of the %d holdout ids reproduced)", nrow(prep$recipients),
      sum(lab$grant_id %in% prep$recipients$grant_id), nrow(lab))
  passes <- c(pf_staged_passes("lean", concat = TRUE), pf_recovery_passes(state = TRUE))
  t0 <- Sys.time()
  ref$reference <- pf_add_recovery_keys(ref$reference)
  say("recovery keys built in %.1f min", as.numeric(difftime(Sys.time(), t0, units = "mins")))
  t0 <- Sys.time()
  m <- pf_match_grants(prep$recipients, ref, passes = passes, recover = TRUE, verbose = FALSE,
                       check_reference = "warn")
  m <- pf_drop_self_matches(m, verbose = FALSE)
  say("matched in %.1f min", as.numeric(difftime(Sys.time(), t0, units = "mins")))
  prep_grants <- prep$grants
  saveRDS(list(m = m, prep_grants = prep_grants), mf)
}
pairs <- as.data.table(attr(m$result, "pairs"))
say("pairs: %d rows, %d identities; tiers: %s", nrow(pairs), uniqueN(pairs$.id),
    paste(as.data.table(m$result)[, .N, by = tier][, sprintf("%s=%d", tier, N)], collapse = " "))
LM <- readRDS(file.path(HD, "cache/match.rds"))
lp <- as.data.table(LM$pairs)
k_new <- paste(pairs$.id, pairs$.ein); k_lab <- paste(lp$.id, lp$.ein)
j <- match(k_new, k_lab)
say("re-match vs the lab's match cache: %d vs %d pairs; %d new not in lab, %d lab not in new; max |score diff| on shared %.3g",
    nrow(pairs), nrow(lp), sum(is.na(j)), sum(!k_lab %in% k_new),
    max(abs(pairs$score[!is.na(j)] - lp$score[j[!is.na(j)]])))
say("tiers: %d identities differ from the lab's replay", {
  a <- as.data.table(LM$result)[, .(.id, t0 = as.character(tier), e0 = overall_ein)]
  b <- as.data.table(m$result)[, .(.id, t1 = as.character(tier), e1 = overall_ein)]
  merge(a, b, by = ".id", all = TRUE)[!(t0 %in% t1) | !(e0 %in% e1), .N] })
rm(LM, lp); invisible(gc())

## ---- 2. context, as build.R built it ----------------------------------------
t0 <- Sys.time()
Gl <- copy(G)[, recipient_id := identity]          # the lab's grant_ctx: TRI-V2 rows of each identity
ctx <- pf_promote_context(m, ref, bmf = "../npmatch/data-raw/bmf_unified_geocoded.csv",
                          orgtext = file.path(DD, "ORG-TEXT-BUNDLE.rds"), affil = file.path(DD, "AFFIL-LINKS.rds"),
                          dyads = file.path(DD, "PF-DYADS-UNIFIED.rds"),
                          frame = list(status = st, grants = g), grants = Gl)
say("context built in %.1f min", as.numeric(difftime(Sys.time(), t0, units = "mins")))
rm(ref, g); invisible(gc())

## ---- 3. score with the package ----------------------------------------------------
t0 <- Sys.time()
S <- pfmatch:::.pf_promote_score(m, ctx)
say("package scored %d shortlist pairs over %d identities in %.1f min", nrow(S), uniqueN(S$grant_id),
    as.numeric(difftime(Sys.time(), t0, units = "mins")))

## ---- 4. the lab's per-pair p (score2.R, variant noN_trunc without the rule) ---------
source(file.path(OUT, "truncation.R"))
source(file.path(L, "05-detectors/common_xgb.R"), local = (E <- new.env())); design <- E$design
tr <- readRDS(file.path(OUT, "train3.rds"))
ho <- readRDS(file.path(HD, "candidates.rds"))
ho <- merge(ho, pf_trunc_features(ho), by = c("grant_id", "ein_d"))
cols <- readRDS(file.path(OUT, "final-noN_trunc-cols.rds"))
stopifnot(identical(cols, readLines("inst/extdata/promote-head/final-noN_trunc-cols.txt")))
feats <- unique(sub("[.].*$", "", cols)); feats <- feats[feats %in% names(ho)]
U <- rbind(tr[, ..feats], ho[, ..feats], fill = TRUE)
for (f in feats) if (is.factor(tr[[f]]) || is.factor(ho[[f]])) set(U, j = f, value = factor(as.character(U[[f]])))
X <- design(U, feats); X <- X[nrow(tr) + seq_len(nrow(ho)), , drop = FALSE]
mc <- setdiff(cols, colnames(X)); if (length(mc)) X <- cbind(X, matrix(0, nrow(X), length(mc), dimnames = list(NULL, mc)))
ho[, p_lab := predict(xgb.load(file.path(OUT, "final-noN_trunc.model")), xgb.DMatrix(X[, cols, drop = FALSE]))]
rm(tr, U, X); invisible(gc())

## ---- 5. compare ---------------------------------------------------------------------
J <- merge(ho[, .(grant_id, ein_d, p_lab)], S[, .(grant_id, ein_d, p_pkg = p)], by = c("grant_id", "ein_d"), all = TRUE)
Jg <- J[grant_id %in% ho$grant_id]
say("pairs: lab shortlist %d, package shortlist on the same identities %d, in both %d; lab only %d, package only %d",
    nrow(ho), S[grant_id %in% ho$grant_id, .N], Jg[!is.na(p_lab) & !is.na(p_pkg), .N],
    Jg[is.na(p_pkg), .N], Jg[is.na(p_lab), .N])
dp <- Jg[!is.na(p_lab) & !is.na(p_pkg), abs(p_lab - p_pkg)]
say("per-pair max |dp| = %.3g (pairs with |dp| >= 1e-6: %d, in %d identities)", max(dp), sum(dp >= 1e-6),
    Jg[!is.na(p_lab) & !is.na(p_pkg) & abs(p_lab - p_pkg) >= 1e-6, uniqueN(grant_id)])
if (any(dp >= 1e-6)) {
  # which features differ on those pairs
  bad <- Jg[!is.na(p_lab) & !is.na(p_pkg) & abs(p_lab - p_pkg) >= 1e-6, .(grant_id, ein_d)]
  A <- merge(bad, ho, by = c("grant_id", "ein_d")); B <- merge(bad, S, by = c("grant_id", "ein_d"))
  setorder(A, grant_id, ein_d); setorder(B, grant_id, ein_d)
  fd <- vapply(c(feats, TRUNC_FEATS), function(f) {
    a <- A[[f]]; b <- B[[f]]
    if (is.factor(a) || is.character(a)) sum(as.character(a) != as.character(b)) else sum(abs(as.numeric(a) - as.numeric(b)) > 1e-9)
  }, 0L)
  say("features that differ on those pairs:\n%s", dump(fd[fd > 0]))
}

GS <- readRDS(file.path(HD, "holdout2-scored.rds"))[[2]]
D <- readRDS(file.path(OUT, "final-decision.rds"))[["noN_trunc"]]
gh <- fread(file.path(HD, "groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
top <- S[!duplicated(grant_id), .(grant_id, top_ein_pkg = ein_d, top_p_pkg = p, top_is_rule_pkg = rule_pick)]
kind <- pf_recipient_kind(S$name_x)
gpk <- data.table(grant_id = S$grant_id, g = kind$person_care_of_edu)[, .(guard_pkg = any(g)), by = grant_id]
C <- merge(GS[, .(grant_id, verdict, linkable, correct_ein, rule_tier, top_ein, top_p, top_is_rule, guard, yes, yes_keep, ok)],
           merge(top, gpk, by = "grant_id"), by = "grant_id", all.x = TRUE)
C[, `:=`(yes_pkg = !is.na(top_p_pkg) & top_p_pkg >= D$t95 & !guard_pkg,
         yes_keep_pkg = !is.na(top_p_pkg) & top_p_pkg >= D$tk & top_is_rule_pkg == 1L & !guard_pkg)]
say("groups %d: max |top_p diff| %.3g; top EIN differs in %d; guard differs in %d (%s)", nrow(C),
    C[, max(abs(top_p - top_p_pkg), na.rm = TRUE)], C[top_ein != top_ein_pkg, .N], C[guard != guard_pkg, .N],
    paste(C[guard != guard_pkg, grant_id], collapse = " "))
say("YES free: lab %d, package %d, same set: %s; keep pick: lab %d, package %d, same set: %s",
    sum(C$yes), sum(C$yes_pkg), identical(C$yes, C$yes_pkg), sum(C$yes_keep), sum(C$yes_keep_pkg),
    identical(C$yes_keep, C$yes_keep_pkg))
dif <- C[yes != yes_pkg | yes_keep != yes_keep_pkg | top_ein != top_ein_pkg]
if (nrow(dif)) say("groups that differ:\n%s", dump(dif[, .(grant_id, top_ein, top_ein_pkg, top_p = round(top_p, 6),
    top_p_pkg = round(top_p_pkg, 6), guard, guard_pkg, yes, yes_pkg, yes_keep, yes_keep_pkg)]))
C[, ok_pkg := linkable & !is.na(top_ein_pkg) & top_ein_pkg == correct_ein]
say("top-1 on linkable: lab %.1f%%, package %.1f%%; YES free right/wrong: lab %d/%d, package %d/%d",
    100 * C[linkable == TRUE, mean(ok)], 100 * C[linkable == TRUE, mean(ok_pkg)],
    C[yes == TRUE, sum(ok)], C[yes == TRUE, sum(!ok)], C[yes_pkg == TRUE, sum(ok_pkg)], C[yes_pkg == TRUE, sum(!ok_pkg)])

## ---- 6. pf_promote_maybe() itself (MAYBE identities only) -------------------------------
for (md in c("free", "keep_pick")) {
  r <- as.data.table(pf_promote_maybe(m, ctx, mode = md)$result)
  up <- r[promote_reason %in% c("keep_pick", "free", "free:repick"), .id]
  lab_up <- if (md == "free") C[yes == TRUE, grant_id] else C[yes_keep == TRUE, grant_id]
  mb <- r[as.character(m$result$tier) == "MAYBE", .id]
  say("pf_promote_maybe(mode = \"%s\"): %d MAYBE scored, %d promoted (%s)", md, length(mb), length(up),
      paste(r[, .N, by = promote_reason][, sprintf("%s=%d", promote_reason, N)], collapse = " "))
  say("  on the lab's %d labelled groups: promoted %d, lab YES among these MAYBE %d, same set: %s; promoted outside them (UNRESOLVED, not scored by the lab): %d",
      nrow(C), length(intersect(up, C$grant_id)), length(intersect(lab_up, mb)),
      setequal(intersect(up, C$grant_id), intersect(lab_up, mb)), length(setdiff(up, C$grant_id)))
  if (md == "free") say("  free re-picked the cascade's pick in %d; lab's free YES with top != rule pick among MAYBE: %d",
                        r[promote_reason == "free:repick", .N], C[yes == TRUE & top_is_rule == 0 & grant_id %in% mb, .N])
  if (md == "free") say("  promoted and wrong (holdout truth): %d",
                        merge(r[.id %in% up, .(grant_id = .id, e = .pfp_digits(overall_ein))], gh, by = "grant_id")[e != correct_ein | !linkable, .N])
}

## ---- 7. the same with the fresh pf_prepare() grant rows (no TRI-V2 group context) ------------
ctx2 <- ctx
ctx2$grant_ctx <- pfmatch:::.pfp_grant_ctx(prep_grants, ctx$ids)
S2 <- pfmatch:::.pf_promote_score(m, ctx2)
t2 <- S2[!duplicated(grant_id), .(grant_id, top_p2 = p, top_ein2 = ein_d)]
C <- merge(C, t2, by = "grant_id", all.x = TRUE)
C[, yes2 := !is.na(top_p2) & top_p2 >= D$t95 & !guard_pkg]
say("with fresh pf_prepare() grant rows instead of TRI-V2's: max |top_p diff| %.3g; YES free %d (vs %d), set differs in %d groups",
    C[, max(abs(top_p2 - top_p_pkg), na.rm = TRUE)], sum(C$yes2), sum(C$yes_pkg), C[yes2 != yes_pkg, .N])
say("done in %.1f min", as.numeric(difftime(Sys.time(), t_start, units = "mins")))
