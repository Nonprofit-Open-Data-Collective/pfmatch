# 12-retrieval/routes2.R -- how decisive the address route is, the union of routes, and a tighter R4.
suppressPackageStartupMessages(library(data.table)); setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); options(width = 220)
L <- "data-dev/model-lab"; OUT <- file.path(L, "12-retrieval")
LOG <- file.path(OUT, "ROUTES2.txt"); cat("", file = LOG)
say <- function(...) { m <- sprintf(...); cat(m, "\n"); cat(m, "\n", file = LOG, append = TRUE) }
dump <- function(x) paste(capture.output(print(x)), collapse = "\n")
gg <- fread(file.path(L, "10-round4/groups4.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
lab <- gg[, .(grant_id, linkable, correct_ein, verdict, rule_tier, rule_pick)]
RT <- readRDS(file.path(OUT, "routes.rds")); NR <- fread(file.path(OUT, "never-retrieved.csv"), colClasses = "character")
dirs <- c("00-foundation", "06-holdout", "07-holdout2")
cf <- rbindlist(lapply(dirs, function(d) readRDS(file.path(L, d, "candidates_full.rds"))), fill = TRUE)[grant_id %in% gg$grant_id]
cs <- unique(rbindlist(lapply(dirs, function(d) readRDS(file.path(L, d, "candidates.rds"))[, .(grant_id, ein_d)])))

# ---- R1: the address set per identity ----
A <- unique(RT$R1[, .(grant_id, ein_d, gate)])[, .(gate = any(gate)), by = .(grant_id, ein_d)]
S <- A[, .(n_addr = .N, n_gate = sum(gate)), by = grant_id]
S <- merge(S, lab, by = "grant_id")
S <- merge(S, A[, .(grant_id, ein_d, gate)][lab, on = "grant_id", nomatch = 0][, .(right_in = any(linkable & ein_d == correct_ein),
       right_gate = any(gate & linkable & ein_d == correct_ein)), by = grant_id], by = "grant_id")
say("address set size per firing identity: median %d, 90%% %d, 99%% %d", as.integer(median(S$n_addr)), as.integer(quantile(S$n_addr, .9)), as.integer(quantile(S$n_addr, .99)))
say("when the address yields exactly ONE EIN (%d identities): right %d, wrong-EIN on matchable %d, on NONE groups %d (precision %.1f%%)",
    S[n_addr == 1, .N], S[n_addr == 1 & right_in, .N], S[n_addr == 1 & linkable & !right_in, .N], S[n_addr == 1 & !linkable, .N],
    100 * S[n_addr == 1, mean(right_in)])
say("when exactly ONE address EIN passes the token gate (%d): right %d (%.1f%%); NONE groups %d",
    S[n_gate == 1, .N], S[n_gate == 1 & right_gate, .N], 100 * S[n_gate == 1, mean(right_gate)], S[n_gate == 1 & !linkable, .N])
say("by the cascade's own tier (fires / right in address set):\n%s", dump(S[, .(fires = .N, right_in = sum(right_in), never = sum(grant_id %in% NR$grant_id)), by = rule_tier]))

# ---- union of routes on the never-retrieved ----
U <- rbindlist(list(RT$R1[, .(grant_id, ein_d, r = "R1a")], RT$R2[, .(grant_id, ein_d, r = "R2")], RT$R3[, .(grant_id, ein_d, r = "R3")]))
U <- merge(U, lab, by = "grant_id")[linkable & ein_d == correct_ein & grant_id %in% NR$grant_id]
say("never-retrieved reached: R1a %d, R1a+R3 %d, R1a+R2+R3 %d (of %d; %d have no reference row)",
    U[r == "R1a", uniqueN(grant_id)], U[r %in% c("R1a", "R3"), uniqueN(grant_id)], uniqueN(U$grant_id), nrow(NR), NR[is.na(ref_name) | ref_name == "", .N])

# ---- R4 tighter: off-shortlist candidates in the same ZIP5 that share a distinctive name token ----
up <- function(s) trimws(gsub(" +", " ", gsub("[^A-Z0-9 ]", " ", toupper(s))))
STOP <- c("THE", "OF", "AND", "INC", "FOR", "AT", "IN", "A", "AN", "TO", "NFP", "CO", "CORP", "LLC")
tk <- function(s) lapply(strsplit(up(s), " "), function(v) setdiff(unique(v[nchar(v) >= 2]), STOP))
cfl <- merge(cf[, .(grant_id, ein_d, zip5_eq, city_eq, name_x, name_y, rule_score)], lab, by = "grant_id")
cfl[, onshort := paste(grant_id, ein_d) %in% paste(cs$grant_id, cs$ein_d)]
off <- cfl[onshort == FALSE & (zip5_eq %in% 1 | city_eq %in% 1)]
tx <- tk(off$name_x); ty <- tk(off$name_y)
off[, jac := mapply(function(a, b) length(intersect(a, b)) / max(1, length(union(a, b))), tx, ty)]
off[, all_x := mapply(function(a, b) all(a %in% b), tx, ty)]
B <- fread(file.path(OUT, "buried.csv"), colClasses = "character")
for (rule in c("zip5", "zip5 & jac>=0.3", "zip5 & all filed tokens", "city & all filed tokens")) {
  o <- switch(rule, "zip5" = off[zip5_eq %in% 1], "zip5 & jac>=0.3" = off[zip5_eq %in% 1 & jac >= 0.3],
              "zip5 & all filed tokens" = off[zip5_eq %in% 1 & all_x], "city & all filed tokens" = off[all_x == TRUE])
  say("R4 %-24s adds %5d pairs over %3d groups (%.1f/group); rescues %d of %d buried", rule, nrow(o), uniqueN(o$grant_id),
      nrow(o) / max(1, uniqueN(o$grant_id)), o[linkable & ein_d == correct_ein, uniqueN(grant_id)], nrow(B))
}
fwrite(S, file.path(OUT, "address-sets.csv"))

# ---- fan-out cap on R1a, and R1a's reach into the buried ----
for (cap in c(5, 10, 20, 50, Inf)) {
  ok <- S[n_addr <= cap, grant_id]
  r <- merge(RT$R1[grant_id %in% ok, .(grant_id, ein_d)], lab, by = "grant_id")
  say("R1a with address fan-out <= %s: fires %d, EIN pairs %d, never-retrieved reached %d, buried reached %d", cap,
      length(ok), uniqueN(r[, .(grant_id, ein_d)]), r[linkable & ein_d == correct_ein & grant_id %in% NR$grant_id, uniqueN(grant_id)],
      r[linkable & ein_d == correct_ein & grant_id %in% B$grant_id, uniqueN(grant_id)])
}
