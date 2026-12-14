# Round 4, step 1: packets for relabelling public-body groups under the support-arm rule
# (dev/TRUTH-LABELING-PROTOCOL.md, decided 2026-12-14). Scope: every NO_ORG_NOT_EXEMPT group in
# gold + holdout 1 + holdout 2, and every NO_ORG_UNFINDABLE group whose name reads as a public body.
suppressMessages({library(data.table); devtools::load_all(".", quiet = TRUE)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); L <- "data-dev/model-lab"; OUT <- file.path(L, "10-round4")
g3 <- fread(file.path(L, "08-round3/groups3.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
g2 <- fread(file.path(L, "07-holdout2/groups.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
G <- rbind(g3[, .(grant_id, verdict, src)], g2[, .(grant_id, verdict, src = "holdout2")])
cf <- rbind(readRDS(file.path(L, "00-foundation/candidates_full.rds")), readRDS(file.path(L, "06-holdout/candidates_full.rds")),
            readRDS(file.path(L, "07-holdout2/candidates_full.rds")), fill = TRUE)
cf <- cf[grant_id %in% G$grant_id]
nm <- unique(cf[, .(grant_id, name_x)])[, .SD[1], by = grant_id]
k <- pf_recipient_kind(nm$name_x)
nm[, public := k$public_school | k$public_univ | k$library | k$gov_agency | k$public_body]
G <- merge(G, nm, by = "grant_id", all.x = TRUE)
S <- G[verdict == "NO_ORG_NOT_EXEMPT" | (verdict == "NO_ORG_UNFINDABLE" & public %in% TRUE)]
cat(sprintf("relabel scope: %d groups\n", nrow(S))); print(S[, .N, .(src, verdict, public)])
sw <- "\\b(PTO|PTA|PTSA|PARENT|BOOSTER|FOUNDATION|FRIENDS|FUND|AUXILIARY|ALUMNI|ENDOWMENT|SUPPORT)"
cc <- cf[grant_id %in% S$grant_id]
setorder(cc, grant_id, -rule_score)
cc[, rk := seq_len(.N), by = grant_id]
cc[, support := grepl(sw, toupper(name_y))]
pick <- cc[rk <= 8 | (support & rk <= 60)]
bm <- unique(rbindlist(lapply(c("00-foundation", "06-holdout", "07-holdout2"), function(d)
  readRDS(file.path(L, d, "cache/bmf_candidates.rds"))[, .(ein_d = gsub("[^0-9]", "", ein), addr = org_addr_full, ntee = ntee_code_clean)])), by = "ein_d")
pick <- merge(pick, bm, by = "ein_d", all.x = TRUE); setorder(pick, grant_id, rk)
pick[, line := sprintf("%s | %s | %s | %s", ein_d, name_y, fifelse(is.na(addr), "", addr), fifelse(is.na(ntee), "", ntee))]
cand <- pick[, .(candidates = paste(line, collapse = " ;; ")), by = grant_id]
x <- readRDS(file.path("data-dev", "TRI-V2-MATCH.rds")); g <- as.data.table(x$grants); st <- as.data.table(x$status); rm(x)
map <- unique(st[grant_id %in% S$grant_id, .(id = grant_id, recipient_uid)])
cat("mapped ids", nrow(map), "of", nrow(S), "\n")
g <- merge(g[recipient_uid %in% map$recipient_uid], map, by = "recipient_uid")
pcol <- "PF_15_G_PAID_PURPOSE"
gx <- g[, .(recip_street = recip_street[1], recip_city = recip_city[1], recip_state = recip_state[1], recip_zip5 = recip_zip5[1],
            n_grants = .N, funders = paste(head(unique(ORG_NAME_L1), 3), collapse = " / "), purposes = paste(head(unique(na.omit(get(pcol))), 5), collapse = " / ")), by = .(grant_id = id)]
P <- Reduce(function(a, b) merge(a, b, by = "grant_id", all.x = TRUE), list(S[, .(grant_id, old_verdict = verdict, src, recip_name = name_x)], gx, cand))
P[, batch := sprintf("%02d", (seq_len(.N) - 1) %/% 20 + 1)]
for (b in unique(P$batch)) fwrite(P[batch == b, !"batch"], file.path(OUT, sprintf("relabel-%s-cases.csv", b)))
fwrite(P, file.path(OUT, "relabel-scope.csv")); cat(sprintf("%d batches\n", uniqueN(P$batch)))
