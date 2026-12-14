# 12-retrieval/profile.R -- the matchable MAYBE identities whose right EIN the cascade never retrieves.
# Population: the 797 labelled groups of round 4 (gold + holdout 1 + holdout 2, support-arm labels).
# For each linkable group: is the right EIN among ALL scored pairs (candidates_full), on the lab shortlist,
# ranked first? For the never-retrieved: is the EIN in the reference at all, and how does its best
# reference row compare with the filed name and place?
suppressPackageStartupMessages({library(data.table); library(stringdist)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(4); options(width = 220)
L <- "data-dev/model-lab"; OUT <- file.path(L, "12-retrieval")
LOG <- file.path(OUT, "PROFILE.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
gg <- fread(file.path(L, "10-round4/groups4.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
dirs <- c(gold = "00-foundation", holdout1 = "06-holdout", holdout2 = "07-holdout2")
cf <- rbindlist(lapply(names(dirs), function(s) readRDS(file.path(L, dirs[[s]], "candidates_full.rds"))[, .(grant_id, ein_d, rule_score, name_x, name_y)]))
cs <- rbindlist(lapply(names(dirs), function(s) readRDS(file.path(L, dirs[[s]], "candidates.rds"))[, .(grant_id, ein_d)]))
cf <- cf[grant_id %in% gg$grant_id]; cs <- unique(cs[grant_id %in% gg$grant_id])
setorder(cf, grant_id, -rule_score); cf[, rk := frank(-rule_score, ties.method = "min"), by = grant_id]
G <- gg[linkable == TRUE, .(grant_id, src, correct_ein)]
G[cf, on = .(grant_id, correct_ein = ein_d), full_rank := i.rk]
G[, in_full := !is.na(full_rank)]
G[, in_short := paste(grant_id, correct_ein) %in% paste(cs$grant_id, cs$ein_d)]
G[, n_cand := cf[, .N, grant_id][G, on = "grant_id", N]]
say("linkable (matchable) groups: %d of %d labelled", nrow(G), nrow(gg))
say("right EIN among all scored pairs: %d (%.1f%%); on the lab shortlist: %d; ranked 1st by rule score: %d",
    sum(G$in_full), 100 * mean(G$in_full), sum(G$in_short), sum(G$full_rank %in% 1))
say("NEVER RETRIEVED: %d of %d matchable (%.1f%%) -- by sample: %s", sum(!G$in_full), nrow(G), 100 * mean(!G$in_full),
    paste(G[, .(n = sum(!in_full), N = .N), src][, sprintf("%s %d/%d", src, n, N)], collapse = ", "))
say("retrieved but off the shortlist: %d", G[in_full & !in_short, .N])

# filed side: name / city / state / zip from the TRI-V2 frame
x <- readRDS("data-dev/TRI-V2-MATCH.rds"); st <- as.data.table(x$status); g <- as.data.table(x$grants); rm(x)
map <- st[grant_id %in% G$grant_id, .(grant_id, recipient_uid)]
fx <- merge(g[recipient_uid %in% map$recipient_uid, .(recipient_uid, recip_name, recip_street, recip_city, recip_state, recip_zip5,
             purpose = PF_15_G_PAID_PURPOSE)], map, by = "recipient_uid")
fx1 <- fx[, .(recip_name = recip_name[1], names = paste(head(unique(recip_name), 3), collapse = " | "), recip_street = recip_street[1],
              recip_city = recip_city[1], recip_state = recip_state[1], recip_zip5 = recip_zip5[1],
              purpose = paste(head(unique(na.omit(purpose)), 2), collapse = " / ")), by = grant_id]
rm(g); invisible(gc())
ref <- as.data.table(readRDS("data-dev/REF-augmented.rds")$reference)[, .(ein_d = gsub("[^0-9]", "", .ein), name, dba, city, state, zip5, street, name_key)]
R <- ref[ein_d %in% G[in_full == FALSE, correct_ein]]
say("never-retrieved EINs present in the reference: %d of %d (rows: %d)", uniqueN(R$ein_d), G[in_full == FALSE, uniqueN(correct_ein)], nrow(R))
rm(ref); invisible(gc())
N <- merge(G[in_full == FALSE], fx1, by = "grant_id", all.x = TRUE)
nz <- function(s) toupper(gsub("[^A-Za-z0-9 ]", " ", s))
R2 <- merge(R, N[, .(grant_id, ein_d = correct_ein, rn = nz(recip_name), recip_city, recip_state, recip_zip5)], by = "ein_d", allow.cartesian = TRUE)
R2[, `:=`(jw = 1 - stringdist(rn, toupper(name_key), method = "jw", p = 0.1),
          same_state = state == recip_state, same_zip = zip5 == recip_zip5, same_city = toupper(city) == toupper(recip_city))]
best <- R2[order(-same_state, -jw), .SD[1], by = grant_id]
N <- merge(N, best[, .(grant_id, ref_name = name, ref_city = city, ref_state = state, ref_zip5 = zip5, jw = round(jw, 2), same_state, same_zip, same_city)],
           by = "grant_id", all.x = TRUE)
N[, why := fcase(is.na(ref_name), "A. EIN not in the reference",
                 !same_state, "B. reference row in another state",
                 jw >= 0.90, "C. same state, near-identical name: a blocking miss",
                 jw >= 0.75, "D. same state, partly similar name",
                 default = "E. same state, different name (alias, rebrand, arm, abbreviation)")]
rl <- rbindlist(lapply(Sys.glob(file.path(L, "10-round4/relabel-*-truth.csv")), fread, colClasses = "character"))
N[, support_arm := grant_id %in% rl[verdict == "ORG_FOUND", grant_id]]
say("why never retrieved:\n%s", dump(N[, .N, why][order(why)]))
say("relabelled public bodies (support arm) among them: %d", sum(N$support_arm))
say("zip agrees: %d; city agrees: %d (of those with a reference row)", N[same_zip %in% TRUE, .N], N[same_city %in% TRUE, .N])
setorder(N, why, -jw)
fwrite(N[, .(grant_id, src, why, support_arm, recip_name, names, recip_street, recip_city, recip_state, recip_zip5, correct_ein,
             ref_name, ref_city, ref_state, ref_zip5, jw, n_cand, purpose)], file.path(OUT, "never-retrieved.csv"))
say("cases:\n%s", dump(N[, .(why = substr(why, 1, 2), arm = support_arm, recip_name = substr(recip_name, 1, 42), recip_city, recip_state,
                             ref_name = substr(ref_name, 1, 42), ref_city, ref_state, jw)]))

## ---- address and alias evidence for the never-retrieved ----
ref <- as.data.table(readRDS("data-dev/REF-augmented.rds")$reference)[, .(ein_d = gsub("[^0-9]", "", .ein), name, dba, street_num, street_name, zip5)]
ra <- ref[ein_d %in% N$correct_ein]; rm(ref); invisible(gc())
N[, `:=`(f_num = sub("^([0-9]+).*", "\\1", recip_street), f_has_num = grepl("^[0-9]+", recip_street))]
ra2 <- merge(ra, N[, .(grant_id, correct_ein, f_num, f_has_num, recip_zip5)], by.x = "ein_d", by.y = "correct_ein", allow.cartesian = TRUE)
ad <- ra2[, .(same_num_zip = any(f_has_num & street_num == f_num & zip5 == recip_zip5, na.rm = TRUE),
              any_dba = any(!is.na(dba) & nzchar(dba)), n_rows = .N), by = grant_id]
N <- merge(N, ad, by = "grant_id", all.x = TRUE)
say("never retrieved, with a reference row: same house number + ZIP5 as the filed address: %d; has a DBA row: %d",
    N[same_num_zip %in% TRUE, .N], N[any_dba %in% TRUE, .N])
say("by reason, same house number + ZIP5:\n%s", dump(N[, .(n = .N, same_num_zip = sum(same_num_zip %in% TRUE), same_zip = sum(same_zip %in% TRUE)), why][order(why)]))
fwrite(N[, .(grant_id, src, why, support_arm, recip_name, recip_street, recip_city, recip_state, recip_zip5, correct_ein,
             ref_name, ref_city, ref_state, ref_zip5, jw, same_num_zip, any_dba, n_cand, purpose)], file.path(OUT, "never-retrieved.csv"))
# the retrieved-but-buried: right EIN scored but off the lab shortlist
B <- G[in_full & !in_short][, .(grant_id, src, correct_ein, full_rank, n_cand)]
B <- merge(B, fx1[, .(grant_id, recip_name, recip_city, recip_state)], by = "grant_id")
B[cf, on = .(grant_id, correct_ein = ein_d), ref_name := i.name_y]
say("retrieved but off the shortlist (%d): rank of the right EIN by rule score, median %d (range %d-%d)\n%s", nrow(B),
    as.integer(median(B$full_rank)), min(B$full_rank), max(B$full_rank), dump(B[order(full_rank), .(recip_name = substr(recip_name, 1, 40), recip_state, ref_name = substr(ref_name, 1, 40), full_rank, n_cand)]))
fwrite(B, file.path(OUT, "buried.csv"))
