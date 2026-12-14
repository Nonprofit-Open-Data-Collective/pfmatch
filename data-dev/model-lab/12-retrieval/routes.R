# 12-retrieval/routes.R -- retrieval routes R1-R4 as candidate generators over the 799 round-4 groups.
# Each route proposes EINs from the reference for an identity; we count, per route:
#   fires (identities with >= 1 proposal), EINs proposed and NEW (not already scored by the cascade),
#   right EINs newly retrieved (of the 78 never retrieved), and proposals on NONE groups (pure noise).
# R4 is a shortlist rule over already-scored pairs (the 28 buried), not a retrieval pass.
suppressPackageStartupMessages({library(data.table); devtools::load_all(".", quiet = TRUE)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); setDTthreads(4); options(width = 220)
L <- "data-dev/model-lab"; OUT <- file.path(L, "12-retrieval")
LOG <- file.path(OUT, "ROUTES.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
gg <- fread(file.path(L, "10-round4/groups4.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
dirs <- c("00-foundation", "06-holdout", "07-holdout2")
cf <- rbindlist(lapply(dirs, function(d) readRDS(file.path(L, d, "candidates_full.rds"))), fill = TRUE)[grant_id %in% gg$grant_id]
cs <- unique(rbindlist(lapply(dirs, function(d) readRDS(file.path(L, d, "candidates.rds"))[, .(grant_id, ein_d)]))[grant_id %in% gg$grant_id])
have <- unique(cf[, .(grant_id, ein_d)])
NR <- fread(file.path(OUT, "never-retrieved.csv"), colClasses = "character")

# ---- filed side: every distinct name and address of each identity ----
x <- readRDS("data-dev/TRI-V2-MATCH.rds"); st <- as.data.table(x$status); g <- as.data.table(x$grants); rm(x)
map <- st[grant_id %in% gg$grant_id, .(grant_id, recipient_uid)]
F <- unique(merge(g[recipient_uid %in% map$recipient_uid, .(recipient_uid, recip_name, recip_street, recip_city, recip_state, recip_zip5)],
                  map, by = "recipient_uid")[, !"recipient_uid"])
rm(g, st); invisible(gc())
up <- function(s) trimws(gsub(" +", " ", gsub("[^A-Z0-9 ]", " ", toupper(s))))
F[, `:=`(nm = up(recip_name), num = fifelse(grepl("^[0-9]+", recip_street), sub("^([0-9]+).*", "\\1", recip_street), NA_character_),
         city = up(recip_city))]
say("filed rows: %d over %d identities", nrow(F), uniqueN(F$grant_id))

ref <- as.data.table(readRDS("data-dev/REF-augmented.rds")$reference)[, .(ein_d = gsub("[^0-9]", "", .ein), name_key, dba_key, name_acro,
        street_num, zip5, zip3, city = up(city), state)]
STOP <- c("THE", "OF", "AND", "INC", "INCORPORATED", "CORP", "CO", "LLC", "FOR", "AT", "IN", "A", "AN", "TO", "NFP", "LTD", "ON")
GENERIC <- c(STOP, "SCHOOL", "SCHOOLS", "HIGH", "ELEMENTARY", "ELEM", "MIDDLE", "JR", "SR", "HS", "MS", "ES", "DISTRICT", "PUBLIC",
             "COUNTY", "CITY", "COMMUNITY", "COLLEGE", "UNIVERSITY", "UNIV", "LIBRARY", "DEPARTMENT", "DEPT", "FIRE", "POLICE", "BOARD",
             "EDUCATION", "UNIFIED", "INDEPENDENT", "ISD", "CSD", "SD", "USD", "AREA", "TOWNSHIP", "TWP", "VILLAGE", "TOWN", "STATE",
             "FOUNDATION", "FRIENDS", "PTA", "PTO", "PTSA", "BOOSTER", "BOOSTERS", "CLUB", "ASSOCIATION", "ASSOC", "SOCIETY", "CENTER",
             "CHURCH", "ST", "SAINT", "NATIONAL", "AMERICAN", "PARENT", "PARENTS", "TEACHER", "TEACHERS", "ORGANIZATION", "CONGRESS")
toks <- function(s, drop) { t <- strsplit(s, " ", fixed = TRUE); lapply(t, function(v) setdiff(unique(v[nchar(v) >= 2]), drop)) }
share_tok <- function(a, b, drop) mapply(function(x, y) length(intersect(x, y)) > 0, toks(a, drop), toks(b, drop))

# ---- R1: address-keyed (house number + ZIP5) ----
A <- unique(F[!is.na(num) & !is.na(recip_zip5), .(grant_id, num, zip5 = recip_zip5, nm)])
R1 <- merge(A, ref[!is.na(street_num), .(ein_d, street_num, zip5, name_key, dba_key, name_acro)], by.x = c("num", "zip5"), by.y = c("street_num", "zip5"), allow.cartesian = TRUE)
R1[, gate := share_tok(nm, paste(name_key, dba_key, name_acro), STOP)]          # any shared content token, incl. acronyms
R1a <- unique(R1[, .(grant_id, ein_d)]); R1b <- unique(R1[gate == TRUE, .(grant_id, ein_d)])

# ---- R2: acronym (a short all-caps filed token equals a reference acronym token, same city or ZIP3) ----
F[, acr := vapply(strsplit(nm, " "), function(v) { v <- v[grepl("^[A-Z]{2,6}$", v) & !v %in% GENERIC & !v %in% STOP]; if (length(v) && length(v) <= 2) v[1] else NA_character_ }, "")]
F[, acr := fifelse(grepl("^[A-Z]{2,6}( [A-Z]+)?$", nm) | nchar(nm) <= 8, acr, NA_character_)]
Q <- unique(F[!is.na(acr), .(grant_id, acr, city, zip3 = substr(recip_zip5, 1, 3), state = recip_state)])
ra <- ref[, .(ein_d, city, zip3, state, at = strsplit(name_acro, " ", fixed = TRUE))][, .(tok = unlist(at)), by = .(ein_d, city, zip3, state)]
ra <- unique(ra[nchar(tok) >= 2 & nchar(tok) <= 8])
R2 <- unique(merge(Q, ra, by.x = c("acr", "state"), by.y = c("tok", "state"), allow.cartesian = TRUE)[city.x == city.y | zip3.x == zip3.y, .(grant_id, ein_d)])
rm(ra); invisible(gc())

# ---- R3: support organisation of a public body (same ZIP5 or city; support word; a distinctive shared token) ----
k <- pf_recipient_kind(F$recip_name)
F[, public := k$public_school | k$public_univ | k$library | k$gov_agency | k$public_body]
P <- unique(F[public == TRUE, .(grant_id, nm, city, zip5 = recip_zip5, state = recip_state)])
SW <- "\\b(PTA|PTO|PTSA|PTC|PARENT|PARENTS|BOOSTER|BOOSTERS|FOUNDATION|FRIENDS|ALUMNI|AUXILIARY|ENDOWMENT|SUPPORT|BOOSTER CLUB)\\b"
rs <- ref[grepl(SW, name_key) | grepl(SW, dba_key)]
R3z <- merge(P, rs, by = c("zip5", "state"), allow.cartesian = TRUE)
R3c <- merge(P, rs, by = c("city", "state"), allow.cartesian = TRUE)
R3 <- rbind(R3z[, .(grant_id, ein_d, nm, txt = paste(name_key, dba_key))], R3c[, .(grant_id, ein_d, nm, txt = paste(name_key, dba_key))])
R3 <- unique(R3[share_tok(nm, txt, GENERIC), .(grant_id, ein_d)])
rm(rs); invisible(gc())

# ---- evaluate ----
lab <- gg[, .(grant_id, linkable, correct_ein, verdict)]
never <- NR$grant_id
ev <- function(R, nm) {
  R <- merge(unique(R), lab, by = "grant_id")
  R[, new := !paste(grant_id, ein_d) %in% paste(have$grant_id, have$ein_d)]
  R[, right := linkable & ein_d == correct_ein]
  data.table(route = nm, fires = uniqueN(R$grant_id), proposed = nrow(R), new_pairs = sum(R$new),
             new_per_fire = round(sum(R$new) / max(1, uniqueN(R$grant_id)), 1),
             right_any = R[right == TRUE, uniqueN(grant_id)], right_new = R[right & new, uniqueN(grant_id)],
             of_never = R[right & grant_id %in% never, uniqueN(grant_id)],
             new_on_NONE_groups = R[new & !linkable, .N], fires_NONE = R[linkable == FALSE, uniqueN(grant_id)])
}
RT <- list(R1a_address = R1a, R1b_address_token = R1b, R2_acronym = R2, R3_support_org = R3)
E <- rbind(rbindlist(Map(ev, RT, names(RT))), ev(rbindlist(RT[c("R1b_address_token", "R2_acronym", "R3_support_org")]), "R1b+R2+R3"))
say("== routes over %d groups (%d matchable, %d never retrieved) ==\n%s", nrow(gg), sum(gg$linkable), length(never), dump(E))
fwrite(E, file.path(OUT, "ROUTES.csv"))
# which never-retrieved each route reaches, by failure kind
hit <- rbindlist(lapply(names(RT), function(n) merge(RT[[n]], lab, by = "grant_id")[linkable & ein_d == correct_ein & grant_id %in% never, .(grant_id, route = n)]))
NR2 <- merge(NR[, .(grant_id, why = substr(why, 1, 1), support_arm, recip_name)], dcast(unique(hit), grant_id ~ route, fun.aggregate = length, value.var = "route"), by = "grant_id", all.x = TRUE)
for (j in setdiff(names(NR2), c("grant_id", "why", "support_arm", "recip_name"))) set(NR2, which(is.na(NR2[[j]])), j, 0L)
say("never-retrieved reached, by failure kind:\n%s", dump(NR2[, lapply(.SD, sum), by = why, .SDcols = patterns("^R")][order(why)][, n := NR2[, .N, why][order(why)]$N]))
NR2[, reached := rowSums(.SD) > 0, .SDcols = patterns("^R1b|^R2|^R3")]
say("still unreached after R1b+R2+R3 (%d):\n%s", NR2[reached == FALSE, .N], dump(NR2[reached == FALSE, .(why, recip_name)]))
fwrite(NR2, file.path(OUT, "never-retrieved-routes.csv"))

# ---- R4: local-first shortlist over already-scored pairs ----
cfl <- merge(cf[, .(grant_id, ein_d, zip5_eq, city_eq)], lab, by = "grant_id")
cfl[, onshort := paste(grant_id, ein_d) %in% paste(cs$grant_id, cs$ein_d)]
cfl[, local := zip5_eq %in% 1 | city_eq %in% 1]
B <- fread(file.path(OUT, "buried.csv"), colClasses = "character")
say("R4 local-first shortlist: adds %d off-shortlist local pairs over %d groups (%.1f per group); buried right EINs that are local: %d of %d",
    cfl[!onshort & local, .N], cfl[!onshort & local, uniqueN(grant_id)], cfl[!onshort & local, .N] / max(1, cfl[!onshort & local, uniqueN(grant_id)]),
    cfl[!onshort & local & linkable & ein_d == correct_ein, .N], nrow(B))
saveRDS(list(R1 = R1, R2 = R2, R3 = R3), file.path(OUT, "routes.rds"))
