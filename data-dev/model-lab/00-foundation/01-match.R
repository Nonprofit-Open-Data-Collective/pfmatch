# =============================================================================
# pfmatch model lab, 00-foundation, step 1: re-run the cascade on the gold
# identities and keep every scored candidate pair.
#
#   Rscript "data-dev/model-lab/00-foundation/01-match.R"   (from the project root)
#
# Why re-run: data-dev/TRI-V2-MATCH.rds keeps only the winning candidate per
# identity (pf_status()), so the candidate field the lab needs is gone. This
# repeats the TRI-V2 call (dev/build-triangulation-v2.R step 4) -- same
# reference, same passes, recover = TRUE, self-matches dropped -- with the
# CURRENT pfmatch code, on the grant rows of the labelled identities only.
#
# Writes cache/match.rds: list(pairs, result, status, recipients, frozen,
#   labels, stamp) and cache/ref-slim.rds (the reference rows the features need).
# Expensive (~1 h, ~22 GB): pf_add_recovery_keys() over 3.88M reference rows
# dominates. Re-run only when the pipeline or the label set changes.
# =============================================================================
t_start <- Sys.time()
suppressPackageStartupMessages({ library(data.table); library(npmatch) })
setDTthreads(4)
if (!file.exists("DESCRIPTION")) setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
suppressMessages(devtools::load_all(".", quiet = TRUE))
HOLD <- identical(Sys.getenv("LAB_SET"), "holdout")   # LAB_SET=holdout: the 06-holdout draw, labels added in build.R
OUT <- if (HOLD) Sys.getenv("LAB_DIR", "data-dev/model-lab/06-holdout") else "data-dev/model-lab/00-foundation"
IN <- OUT; OUT <- Sys.getenv("LAB_OUT", OUT); CACHE <- file.path(OUT, "cache")   # LAB_OUT: write elsewhere, read inputs from IN
ADDR <- identical(Sys.getenv("LAB_ADDR"), "1")                                     # LAB_ADDR=1: add the D3-address recovery pass
dir.create(CACHE, FALSE, TRUE)
say <- function(...) { m <- sprintf(...); message(format(Sys.time(), "%H:%M:%S "), m) }

## ---- gold labels: stage 1 (400) + B2 top-up (50) ---------------------------
DD <- "data-dev"
rdc <- function(p) as.data.table(utils::read.csv(p, colClasses = "character"))
s1 <- rbindlist(c(
  list(rdc(file.path(DD, "round-stage1-labelled", "shard-01-truth-claude-fable-5-1-truth-01.csv"))[, model := "pass2"]),
  lapply(2:5, function(s) rdc(file.path(DD, "round-stage1-labelled", sprintf("shard-%02d-truth-GATED.csv", s))))),
  fill = TRUE)
# overlap cases carry two rows; keep the fable (pass2) row, as dev/read-b2-topup.R does
s1 <- unique(s1[order(model != "pass2")], by = "grant_id")[, sample := "stage1"]
b2 <- rdc(file.path(DD, "round-b2-topup-labelled", "shard-01-truth-claude-fable-5-1-b2-01.csv"))[, `:=`(model = "pass2", sample = "b2_topup")]
lab <- rbindlist(list(s1, b2), fill = TRUE)
stopifnot(!anyDuplicated(lab$grant_id), length(unique(lab$population)) == 1L)
cas <- rbindlist(c(lapply(1:5, function(s) rdc(file.path(DD, "round-stage1", sprintf("shard-%02d-cases.csv", s)))),
                   list(rdc(file.path(DD, "round-b2-topup", "shard-01-cases.csv")))), fill = TRUE)
cas <- unique(cas, by = "grant_id")
lab <- merge(lab, cas, by = "grant_id", all.x = TRUE)
if (HOLD) {
  lab <- rdc(file.path(IN, "holdout-cases.csv"))[, `:=`(sample = "holdout", verdict = NA_character_, population = "cb3c78ff0f1a9546")]
}
say("identities: %d (%s)", nrow(lab), paste(lab[, .N, verdict][, sprintf("%s=%d", verdict, N)], collapse = ", "))

## ---- the frozen frame ------------------------------------------------------
x <- readRDS(file.path(DD, "TRI-V2-MATCH.rds"))
st <- as.data.table(x$status); g <- as.data.table(x$grants); rm(x); invisible(gc())
frozen <- st[grant_id %in% lab$grant_id]
stopifnot(nrow(frozen) == nrow(lab))
G <- g[recipient_uid %in% frozen$recipient_uid]
say("frozen frame: %d grant rows for the %d identities", nrow(G), nrow(frozen))
derived <- c("grant_id", "recip_name", "recip_name_alt", "recip_name_l1", "recip_name_l2", "name_truncated",
  "name_line2_use", "recip_street", "recip_unit", "recip_city", "recip_state", "recip_state_raw", "recip_zip5",
  "is_foreign", "recipient_type", "recipient_type_detail", "status_norm", "looks_personal", "flag_individual",
  "flag_government", "has_name", "has_address", "in_scope", "oos_reason", "name_from_street", "recipient_uid",
  "recipient_n", "status", "ein", "bmf_name", "score", "match_pass", "key", "recipient_key", "recipient_id")
raw <- G[, setdiff(names(G), derived), with = FALSE]
grant_ctx <- G[, .(grant_row_id = grant_id, recipient_uid, OBJECTID, EIN2, ORG_EIN, TAX_YEAR,
                   PF_15_G_PAID_PURPOSE, PF_15_G_PAID_AMT, PF_15_G_PAID_RECIP_STAT, PF_15_G_PAID_RELATIONSHIP,
                   recip_name, recip_street, recip_zip5, recipient_type, looks_personal, flag_individual,
                   flag_government, is_foreign, name_truncated, key)]
grant_ctx[frozen, on = "recipient_uid", identity := i.grant_id]
rm(G, g); invisible(gc())

## ---- prepare + match with the current code ---------------------------------
prep <- pf_prepare(as.data.frame(raw), verbose = FALSE)
rec <- as.data.table(prep$recipients)
say("pf_prepare: %d identities (%d of the %d gold ids reproduced)", nrow(rec),
    sum(lab$grant_id %in% rec$grant_id), nrow(lab))
ref <- readRDS(file.path(DD, "REF-augmented.rds"))
passes <- c(pf_staged_passes("lean", concat = TRUE), pf_recovery_passes(state = TRUE, address = ADDR))
say("passes: %s", paste(vapply(passes, `[[`, "", "name"), collapse = " "))
t0 <- Sys.time()
ref$reference <- pf_add_recovery_keys(ref$reference)
say("recovery keys built in %.1f min", as.numeric(difftime(Sys.time(), t0, units = "mins")))
t0 <- Sys.time()
m <- pf_match_grants(prep$recipients, ref, passes = passes, recover = TRUE, verbose = FALSE,
                     check_reference = "warn")
m <- pf_drop_self_matches(m, verbose = FALSE)
say("matched in %.1f min", as.numeric(difftime(Sys.time(), t0, units = "mins")))
pairs <- as.data.table(attr(m$result, "pairs"))
status <- as.data.table(pf_status(m))
say("pairs: %d rows, %d identities, %d distinct EINs", nrow(pairs), uniqueN(pairs$.id), uniqueN(pairs$.ein))
say("current tiers: %s", paste(status[grant_id %in% lab$grant_id, .N, status][, sprintf("%s=%d", status, N)], collapse = " "))

## ---- the slice of the reference the features need --------------------------
R <- as.data.table(ref$reference)
eins <- unique(pairs$.ein)
R[, .row := .I]
ref_cand <- R[.ein %in% eins, .(.row, .ein, name, dba, name_key, city, state, zip5, street_key, street_num,
                                 is_po_box, is_mail_only, name_placeholder)]
keys <- unique(R[.row %in% pairs$.y, paste(street_key, zip5)])
place <- R[nzchar(street_key) & paste(street_key, zip5) %in% keys,
           .(place_n_eins = uniqueN(.ein), place_n_names = uniqueN(name_key)), by = .(place_key = paste(street_key, zip5))]
saveRDS(list(ref_cand = ref_cand, place = place, token_idf = ref$token_idf,
             name_freq = ref$name_freq[names(ref$name_freq) %in% unique(c(pairs$name_key_x, pairs$name_key_y))],
             n_ref = nrow(R)), file.path(CACHE, "ref-slim.rds"))
saveRDS(list(pairs = pairs, result = as.data.table(m$result), status = status, recipients = rec,
             frozen = frozen, labels = lab, grant_ctx = grant_ctx,
             stamp = list(normalizer = npmatch::np_normalize_signature(), built = format(Sys.time()),
                          npmatch = as.character(packageVersion("npmatch")),
                          pfmatch_head = tryCatch(system("git rev-parse --short HEAD", intern = TRUE), error = function(e) NA))),
        file.path(CACHE, "match.rds"))
say("done in %.1f min", as.numeric(difftime(Sys.time(), t_start, units = "mins")))
