# 06-holdout/draw.R -- a fresh stratified MAYBE draw, disjoint from every labelled
# identity, to serve as the lab's locked holdout. Same frame, strata and sampler as
# dev/draw-round-stage1.R (tier x pass x purpose_band); only n, seed and the exclusion differ.
suppressWarnings(suppressMessages({library(data.table); devtools::load_all(".", quiet = TRUE)}))
setwd("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch")
DD <- "data-dev"; OUT <- "data-dev/model-lab/07-holdout2"
N <- 200L; SEED <- 20261215L
say <- function(...) cat(sprintf(...), "\n", sep = "")

m <- readRDS(file.path(DD, "TRI-V2-MATCH.rds"))
s <- as.data.table(m$status); g <- as.data.table(m$grants)

# everything already drawn for labelling is excluded
used <- unique(c(as.character(readRDS(file.path(DD, "ADJ-ROUND-STAGE1.rds"))$grant_id),
                 as.character(readRDS(file.path(DD, "ADJ-ROUND-B2TOPUP.rds"))$grant_id),
                 fread("data-dev/model-lab/06-holdout/holdout-cases.csv")$grant_id))
say("excluding %d identities already drawn (stage 1 + B2 top-up + holdout 1)", length(used))

g[, amt := suppressWarnings(as.numeric(.pf_col(g, "PF_15_G_PAID_AMT")))]
g[, purp_ok := pf_purpose_is_contentful(.pf_col(g, "PF_15_G_PAID_PURPOSE"))]
feat <- g[, .(dollars = sum(amt, na.rm = TRUE), n_grants = .N,
              purpose_band = ifelse(any(purp_ok %in% TRUE), "purpose", "bare")),
          by = .(grant_id = as.character(recipient_id))]
extra <- feat[, .(grant_id, purpose_band, dollars, n_grants)]

m2 <- m; m2$status <- m$status[!as.character(m$status$grant_id) %in% used, ]
attributes(m2$status)[setdiff(names(attributes(m$status)), names(attributes(m2$status)))] <-
  attributes(m$status)[setdiff(names(attributes(m$status)), names(attributes(m2$status)))]
d <- pf_round_sample(m2, n = N, tiers = "MAYBE", by = c("tier", "pass", "purpose_band"),
                     extra = as.data.frame(extra), stage = "holdout-02", seed = SEED)
stopifnot(!any(d$grant_id %in% used), all(grepl("^PFI-[0-9a-f]{16}$", d$grant_id)))
say("drawn %d of %s MAYBE identities", nrow(d), format(attr(d, "frame_size"), big.mark = ","))
print(attr(d, "allocation"))

i <- match(as.character(d$grant_id), as.character(s$grant_id))
cases <- data.table(
  grant_id = d$grant_id, recip_name = s$recip_name[i], recip_city = s$recip_city[i],
  recip_state = s$recip_state[i], recip_zip5 = s$recip_zip5[i], n_grants = d$n_grants,
  dollars = round(d$dollars), purpose_band = d$purpose_band, cascade_pass = d$pass,
  cascade_ein = s$ein[i], cascade_name = s$bmf_name[i], cascade_city = s$bmf_city[i],
  cascade_state = s$bmf_state[i], cascade_score = round(as.numeric(s$score[i]), 3),
  cascade_margin = round(as.numeric(d$margin), 3), n_close = d$n_close)
saveRDS(d, file.path(OUT, "HOLDOUT-DRAW.rds"))
fwrite(cases, file.path(OUT, "holdout-cases.csv"))
# 8 labelling batches of 25, dealt at random so no batch holds one stratum
set.seed(SEED); cases[, batch := sample(rep(1:8, length.out = .N))]
for (b in 1:8) fwrite(cases[batch == b, !"batch"], file.path(OUT, sprintf("batch-%02d-cases.csv", b)))
say("wrote holdout-cases.csv and 8 batch files; seed %d", SEED)
