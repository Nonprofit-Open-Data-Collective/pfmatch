# 15-probe2/read2.R -- read packets for moments the probe sent to READ (section 9c).
# Usage: Rscript read2.R 8,1   -> packets/<code>.md (blind: no moment id, set-up or answer) + packets/key.csv
# Selection (fixed): the node's cases the ensemble gets most confidently wrong, up to 20.
#   pick: top pick wrong, by ensemble top score, descending. reject: misclassified at 0.5, by distance from 0.5.
suppressPackageStartupMessages({library(data.table)})
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch"); L <- "data-dev/model-lab"; OUT <- file.path(L, "15-probe2")
IDS <- as.integer(strsplit(commandArgs(TRUE)[1], ",")[[1]]); dir.create(file.path(OUT, "packets"), showWarnings = FALSE)
tr <- readRDS(file.path(L, "10-round4/train4.rds")); setDT(tr); setorder(tr, grant_id, -rule_score)
gg <- fread(file.path(L, "10-round4/groups4.csv"), colClasses = list(character = c("correct_ein", "rule_pick")))
GT <- copy(readRDS(file.path(L, "10-round4/oof4.rds"))$noN_trunc$G); setorder(GT, grant_id)
dict <- fread(file.path(L, "00-foundation/features.csv"))
FAMDESC <- c(A = "token overlap between the filed name and the candidate's name",
  B = "keyword categories in either name (foundation, friends, booster, chapter, church, school, housing, health...)",
  C = "numbers, ordinals, roman numerals and directions in the names, and whether they agree",
  D = "string similarity of the two names (Jaro-Winkler, Levenshtein, trigram cosine, acronyms, soundex)",
  E = "name form: length, legal name vs DBA, whether the reference name is cut short",
  F = "the candidate EIN's reference rows: how many names and cities it has, whether any name is an exact match",
  G = "address comparison: house number, street name, unit, PO box, ZIP, city, state, shared address",
  H = "place crowding: how many EINs and names share the candidate's place",
  I = "how common or rare the names and their words are (frequency, IDF)",
  J = "competition among a grant's candidates: counts of exact-name EINs, same-city and same-ZIP EINs",
  K = "IRS Business Master File fields of the candidate: subsection, foundation code, revenue, assets, ruling year, NTEE",
  Q = "grant-level facts: recipient type, personal/individual/government flags, number of grants and funders, stated purpose",
  P = "pfmatch-only: the same funder's earlier matched grants, the address anchor, purpose vs the candidate's mission and programs, NTEE vs funder, grant amount vs revenue, entity vs its own foundation or arm, sibling units",
  V = "vetoes: numbers, ordinals, directions, for-profit and legal-form conflicts",
  T = "truncation: whether the candidate completes a filed name cut at 30-40 characters")
src_fam <- function(feats) { f <- dict[feature %in% feats, unique(family)]; if (any(grepl("^tr_", feats))) f <- c(f, "T"); intersect(names(FAMDESC), f) }
DETDESC <- "group summary of the pair model (its top score, the gap to the second candidate, number of candidates) and old flags (looks personal, individual, government, unknown recipient type)"

# raw grant records and candidate addresses
x <- readRDS(file.path("data-dev", "TRI-V2-MATCH.rds")); g <- as.data.table(x$grants); st <- as.data.table(x$status); rm(x); invisible(gc())
map <- unique(st[grant_id %in% gg$grant_id, .(id = grant_id, recipient_uid)])
g <- merge(g[recipient_uid %in% map$recipient_uid], map, by = "recipient_uid", allow.cartesian = TRUE)
gx <- g[, .(street = recip_street[1], city = recip_city[1], state = recip_state[1], zip5 = recip_zip5[1], n_grants = .N,
            funders = paste(head(unique(ORG_NAME_L1), 3), collapse = " / "),
            purposes = paste(head(unique(na.omit(PF_15_G_PAID_PURPOSE)), 4), collapse = " / ")), by = .(grant_id = id)]
bm <- unique(rbindlist(lapply(c("00-foundation", "06-holdout", "07-holdout2"), function(d)
  readRDS(file.path(L, d, "cache/bmf_candidates.rds"))[, .(ein_d = gsub("[^0-9]", "", ein), bname = org_name_raw, addr = org_addr_full, ntee = ntee_code_clean)])), by = "ein_d")
cl <- function(z) fifelse(is.na(z), "", as.character(z))
cand_line <- function(e, nm) { b <- bm[ein_d == e]; sprintf("%s | %s | %s | NTEE %s", e, nm, if (nrow(b)) cl(b$addr[1]) else "", if (nrow(b)) cl(b$ntee[1]) else "") }

source(file.path(OUT, "spec.R"))   # SPEC visible features per moment (shared with probe2.R)
set.seed(4242); codes <- sample(sprintf("node-%s", c("amber", "birch", "cedar", "delta", "ember", "fjord", "garnet", "harbor", "iris", "juniper", "kestrel", "lumen")))
key <- list()
for (id in IDS) {
  s <- SPEC_VIS[[id]]; pr <- readRDS(file.path(OUT, sprintf("probe-m%02d.rds", id))); code <- codes[id]
  lines <- c(sprintf("# Read packet %s", code), "",
    if (s$task == "pick") "Task of the model at this node: for each grant recipient, pick the right EIN among the candidates (or none)." else
      "Task of the model at this node: say whether the right EIN is among the candidates at all (reject = no usable candidate).",
    "", "**Information the model could see at this node:**", "")
  if (s$task == "pick") lines <- c(lines, sprintf("* %s", FAMDESC[src_fam(s$F)]))
  else lines <- c(lines, sprintf("* %s", DETDESC), if (any(grepl("^d_", s$F))) "* recipient-type detectors: person name, person c/o a school, public school, public university, library, government agency, church, PTA state congress, support word, crowded generic name")
  lines <- c(lines, "", "Each case below is one the model got wrong with high confidence.", "")
  if (s$task == "pick") {
    ens <- rowMeans(pr$P)[pr$rows]; d <- data.table(tr[pr$rows, .(grant_id, ein_d, name_x, name_y, label)], p = ens)
    top <- d[order(grant_id, -p)][, .SD[1], by = grant_id][label == 0][order(-p)][1:min(.N, 20)]
    for (i in seq_len(nrow(top))) { gid <- top$grant_id[i]; r <- gx[grant_id == gid]; G <- gg[grant_id == gid]; dd <- d[grant_id == gid][order(-p)]
      ans <- if (G$verdict == "ORG_FOUND" && !is.na(G$correct_ein)) { ce <- sprintf("%09d", as.integer(G$correct_ein))
          nm <- dd[ein_d == ce, name_y][1]; if (is.na(nm)) nm <- cl(bm[ein_d == ce, bname][1])
          sprintf("%s (%s)", cand_line(ce, nm), if (ce %in% dd$ein_d) "among the candidates" else "NOT among the candidates") } else sprintf("no EIN: %s", G$verdict)
      lines <- c(lines, sprintf("## Case %d", i), "",
        sprintf("* Filed recipient: **%s**, %s, %s %s %s", top$name_x[i], cl(r$street), cl(r$city), cl(r$state), cl(r$zip5)),
        sprintf("* Funders: %s; grants: %s; purpose: %s", cl(r$funders), cl(r$n_grants), cl(r$purposes)),
        sprintf("* Labelled answer: %s", ans),
        sprintf("* Model's pick (score %.2f): %s", top$p[i], cand_line(top$ein_d[i], top$name_y[i])),
        "* Other candidates, by model score:", sprintf("  * %s", sapply(seq_len(min(5, nrow(dd) - 1)) + 1, function(j) cand_line(dd$ein_d[j], dd$name_y[j]))), "")
      key[[length(key) + 1]] <- data.table(moment = id, code, case = i, grant_id = gid) }
  } else {
    D <- GT[grant_id %in% pr$ens$g][match(pr$ens$g, grant_id)]; p <- pr$ens$top_p; y <- pr$ens$right
    W <- data.table(gid = pr$ens$g, p, y)[(p > 0.5) != (y == 1)][order(-abs(p - 0.5))][1:min(.N, 20)]
    for (i in seq_len(nrow(W))) { gid <- W$gid[i]; r <- gx[grant_id == gid]; G <- gg[grant_id == gid]
      dd <- tr[grant_id == gid][order(-rule_score)][1:min(.N, 6)]
      ans <- if (G$verdict == "ORG_FOUND" && !is.na(G$correct_ein)) { ce <- sprintf("%09d", as.integer(G$correct_ein))
          sprintf("EIN %s, %s", ce, if (isTRUE(G$recoverable)) "among the candidates (should NOT be rejected)" else "not among the candidates (reject is right)") } else sprintf("no EIN: %s (reject is right)", G$verdict)
      lines <- c(lines, sprintf("## Case %d", i), "",
        sprintf("* Filed recipient: **%s**, %s, %s %s %s", tr[grant_id == gid, name_x][1], cl(r$street), cl(r$city), cl(r$state), cl(r$zip5)),
        sprintf("* Funders: %s; grants: %s; purpose: %s", cl(r$funders), cl(r$n_grants), cl(r$purposes)),
        sprintf("* Labelled answer: %s", ans),
        sprintf("* Model said: %s (probability of no usable candidate %.2f)", if (W$p[i] > 0.5) "reject" else "keep", W$p[i]),
        "* Top candidates:", sprintf("  * %s", mapply(cand_line, dd$ein_d, dd$name_y)), "")
      key[[length(key) + 1]] <- data.table(moment = id, code, case = i, grant_id = gid) }
  }
  writeLines(lines, file.path(OUT, "packets", paste0(code, ".md"))); cat(sprintf("M%d -> %s (%d cases)\n", id, code, sum(sapply(key, function(k) k$moment[1] == id))))
}
fwrite(rbindlist(key), file.path(OUT, "packets", sprintf("key-%s.csv", paste(IDS, collapse = "-"))))
