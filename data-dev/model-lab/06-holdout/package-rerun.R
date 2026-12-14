# 06-holdout/package-rerun.R -- rerun the holdout through the PACKAGE with the new opt-in steps
# (pf_rerank_maybe E1/E2/E4, pf_not_exempt_guard) and score against the holdout labels.
# Checks that the package reproduces the lab's simulated edits.
suppressWarnings(suppressMessages({library(data.table); devtools::load_all(".", quiet = TRUE)}))
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
HD <- "data-dev/model-lab/06-holdout"; DD <- "data-dev"
say <- function(...) cat(sprintf(...), "\n")
M <- readRDS(file.path(HD, "cache/match.rds"))
x <- readRDS(file.path(DD, "TRI-V2-MATCH.rds")); st <- as.data.table(x$status); g <- as.data.table(x$grants); rm(x)
G <- g[recipient_uid %in% M$frozen$recipient_uid]
derived <- c("grant_id", "recip_name", "recip_name_alt", "recip_name_l1", "recip_name_l2", "name_truncated",
  "name_line2_use", "recip_street", "recip_unit", "recip_city", "recip_state", "recip_state_raw", "recip_zip5",
  "is_foreign", "recipient_type", "recipient_type_detail", "status_norm", "looks_personal", "flag_individual",
  "flag_government", "has_name", "has_address", "in_scope", "oos_reason", "name_from_street", "recipient_uid",
  "recipient_n", "status", "ein", "bmf_name", "score", "match_pass", "key", "recipient_key", "recipient_id")
prep <- pf_prepare(as.data.frame(G[, setdiff(names(G), derived), with = FALSE]), verbose = FALSE)
ref <- readRDS(file.path(DD, "REF-augmented.rds")); ref$reference <- pf_add_recovery_keys(ref$reference)
m <- pf_match_grants(prep$recipients, ref, passes = c(pf_staged_passes("lean", concat = TRUE), pf_recovery_passes(state = TRUE)),
                     recover = TRUE, verbose = FALSE, check_reference = "warn")
m <- pf_drop_self_matches(m, verbose = FALSE)
# anchors: other identities' YES picks in the whole frame (as the lab built fr_addr_anchor)
yes <- st[status == "YES" & !is.na(ein) & !recipient_uid %in% M$frozen$recipient_uid, .(recipient_uid, ein)]
ya <- unique(g[recipient_uid %in% yes$recipient_uid, .(recipient_uid, recip_street, recip_zip5)])
ya[yes, on = "recipient_uid", ein := i.ein]
anchors <- unique(data.frame(key = pf_anchor_key(ya$recip_street, ya$recip_zip5), ein = gsub("[^0-9]", "", ya$ein)))
anchors <- anchors[!is.na(anchors$key), ]
ot <- readRDS(file.path(DD, "ORG-TEXT-BUNDLE.rds"))
ot_eins <- unique(gsub("[^0-9]", "", as.character(if (is.data.frame(ot)) ot$ein else ot[[1]]$ein)))
say("anchors %d, org-text EINs %d", nrow(anchors), length(ot_eins))
saveRDS(list(m = m, anchors = anchors, ot_eins = ot_eins, prep = prep), file.path(HD, "cache/package-match.rds"))
keys <- unique(M$grant_ctx[!is.na(key) & nzchar(key), .(id = identity, key)])
m2 <- pf_rerank_maybe(m, anchors = anchors, orgtext_eins = ot_eins, keys = keys)
m4 <- pf_rerank_maybe(m, anchors = anchors, orgtext_eins = ot_eins, keys = keys, edits = c("E1", "E2", "E4"))
s0 <- as.data.table(pf_status(m)); s2 <- as.data.table(pf_status(m2)); s4 <- as.data.table(pf_status(m4))
s3 <- as.data.table(pf_not_exempt_guard(as.data.frame(s2), prep$recipients))
gh <- fread(file.path(HD, "groups.csv"), colClasses = list(character = "correct_ein"))
ev <- function(s, nm) { s <- merge(gh[, .(grant_id, linkable, recoverable, correct_ein)], s[, .(grant_id, status = as.character(status), ein = gsub("[^0-9]", "", ein))], by = "grant_id")
  r <- s$linkable & !is.na(s$ein) & s$ein == s$correct_ein
  data.table(run = nm, top1 = round(100 * sum(r) / sum(s$linkable), 1), yes = sum(s$status == "YES"), wrong_yes = sum(s$status == "YES" & !r),
             no = sum(s$status == "NO"), no_loss = sum(s$status == "NO" & s$recoverable)) }
R <- rbind(ev(s0, "package default"), ev(s2, "package + pf_rerank_maybe (E1, E2)"), ev(s4, "package + pf_rerank_maybe (E1, E2, E4)"), ev(s3, "package + rerank (E1, E2) + not_exempt_guard"))
print(R); fwrite(R, file.path(HD, "PACKAGE-RERUN.csv"))
rr <- as.data.table(m2$result)[!is.na(rerank), .N, rerank]; print(rr)
lab <- readRDS(file.path(HD, "holdout-groups-scored.rds"))
cmp <- merge(lab[, .(grant_id, edit_pick)], s2[, .(grant_id, pkg = gsub("[^0-9]", "", ein))], by = "grant_id")
say("package pick == lab-simulated pick on %d of %d groups", cmp[edit_pick == pkg, .N], nrow(cmp))
print(merge(cmp[edit_pick != pkg], lab[, .(grant_id, rule_pick, edit_rule, correct_ein)], by = "grant_id"))
print(as.data.table(m2$result)[!is.na(rerank), .(.id, rerank, from = rerank_from_ein, to = overall_ein)][.id %in% cmp[edit_pick != pkg, grant_id]])
