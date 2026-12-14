# =============================================================================
# pfmatch model lab, 00-foundation: feature library
#
# A port of npmatch's lab library (../npmatch/data-dev/model-lab/00-foundation/
# features.R, families A-N + V) to the 990-PF grant context, plus pfmatch-only
# families. Every pf_f_<family>(P, ctx) takes
#   P   : the prepared candidate-pair table (one row per (identity, candidate
#         EIN)); `_x` = the grant recipient as filed, `_y` = the reference row
#   ctx : an environment (pf_f_context()) holding the external tables
# and returns list(data = one row per row of P, in P's order, dict = ...).
#
# What changed from npmatch, family by family (details in FEATURES-DESIGN.md):
#   A B C G I J N V  ported unchanged in definition (IDF / name_freq now come
#                    from the REF-augmented bundle, not matchdb)
#   D                sim_url_x_y dropped (a 990-PF names no recipient URL)
#   E                dba_x is pfmatch's alternate rendering, not a SAM DBA
#   F                REF-augmented has no variant_class / layer / active, so
#                    provenance is EIN-level row counts, name variety, and
#                    whether the matched row carries the BMF legal name
#   H                place = distinct EINs / names at the matched row's
#                    street_key + ZIP5 across the whole reference (no matchdb
#                    place flags)
#   K                same NCCS unified BMF fields
#   L (SAM)  -> Q    grant-side group context: filer-declared status, person /
#                    government / foreign flags, size, years, funders, purpose
#   M (clusters) ->  folded into P6 (Schedule A/R links and pfmatch dyads)
#   P (new)          funder-recipient relationship, address anchors, purpose
#                    vs mission text, amount vs size, funder's own address,
#                    arms and siblings, dyads and affiliation links
#
# Conventions (as npmatch): tri-states are factors neither/both/x_only/y_only;
# agreement atoms both_missing/equal/conflict/x_missing/y_missing; counts are
# log1p; NO feature has NA (filled, with a *_missing flag where informative);
# competition features use candidate data only, never labels.
# =============================================================================

suppressPackageStartupMessages({
  library(data.table)
  library(stringdist)
})

MF_TRI  <- c("neither", "both", "x_only", "y_only")
MF_ATOM <- c("both_missing", "equal", "conflict", "x_missing", "y_missing")

PF_F_PATHS <- list(
  match    = "data-dev/model-lab/00-foundation/cache/match.rds",
  refslim  = "data-dev/model-lab/00-foundation/cache/ref-slim.rds",
  frame    = "data-dev/TRI-V2-MATCH.rds",
  bmf      = "../npmatch/data-raw/bmf_unified_geocoded.csv",
  orgtext  = "data-dev/ORG-TEXT-BUNDLE.rds",
  affil    = "data-dev/AFFIL-LINKS.rds",
  dyads    = "data-dev/PF-DYADS-UNIFIED.rds",
  veto_src = "../npmatch/R/veto.R")

# ---------------------------------------------------------------- helpers ----
.mf_digits <- function(x) gsub("[^0-9]", "", ifelse(is.na(x), "", x))
.mf_nz     <- function(x) !is.na(x) & nzchar(x)
.mf_clean  <- function(x) {
  x <- toupper(ifelse(is.na(x), "", as.character(x)))
  trimws(gsub(" +", " ", gsub("[^A-Z0-9 ]", " ", x)))
}
.mf_l1p    <- function(x) log1p(pmax(0, ifelse(is.na(x), 0, as.numeric(x))))
.mf_b      <- function(x) as.integer(x %in% TRUE)
.mf_num0   <- function(x, fill = 0) { x <- as.numeric(x); x[is.na(x)] <- fill; x }
.mf_tri <- function(xh, yh) {
  xh <- xh %in% TRUE; yh <- yh %in% TRUE
  factor(fifelse(xh & yh, "both", fifelse(xh, "x_only", fifelse(yh, "y_only", "neither"))), levels = MF_TRI)
}
.mf_atom <- function(x, y, eq = NULL) {
  xp <- .mf_nz(x); yp <- .mf_nz(y)
  e  <- if (is.null(eq)) (x == y) else eq
  factor(fifelse(!xp & !yp, "both_missing", fifelse(!xp, "x_missing", fifelse(!yp, "y_missing",
         fifelse(e %in% TRUE, "equal", "conflict")))), levels = MF_ATOM)
}
.mf_fac <- function(x, levels = NULL, na = "missing", min_n = 0) {
  x <- as.character(x); x[is.na(x) | !nzchar(x)] <- na
  if (min_n > 0) { tb <- table(x); x[x %in% names(tb)[tb < min_n]] <- "other" }
  if (is.null(levels)) levels <- c(na, setdiff(sort(unique(x)), na))
  factor(x, levels = unique(c(levels, setdiff(unique(x), levels))))
}
.mf_dict <- function(family, ...) {
  d <- rbindlist(lapply(list(...), function(z)
    data.table(feature = z[1], type = z[2], description = z[3], source = z[4])))
  d[, family := family]
  setcolorder(d, c("feature", "family", "type", "description", "source"))
  d
}
.mf_out <- function(data, dict) {
  built <- dict$feature[!grepl("^not built", dict$source)]
  miss <- setdiff(built, c(names(data), "rule_score", "pass"))
  if (length(miss)) stop("dictionary lists unbuilt features: ", paste(miss, collapse = ", "))
  for (nm in names(data)) if (anyNA(data[[nm]])) stop("NA in feature ", nm)
  list(data = data, dict = dict)
}
.mf_cache <- function(ctx, key, expr) {
  if (is.null(ctx$cache[[key]])) ctx$cache[[key]] <- eval.parent(substitute(expr))
  ctx$cache[[key]]
}
.mf_pairmap <- function(a, b, f) {
  a[is.na(a)] <- ""; b[is.na(b)] <- ""
  k <- data.table(a = a, b = b); u <- unique(k)
  u[, v := f(a, b)]
  u[k, on = .(a, b), v]
}
.mf_strmap <- function(a, f) { a[is.na(a)] <- ""; u <- unique(a); f(u)[match(a, u)] }
.mf_tok_long <- function(s, r) {
  s[is.na(s)] <- ""
  tl <- strsplit(s, " ", fixed = TRUE)
  dt <- data.table(r = rep(r, lengths(tl)), tok = unlist(tl, use.names = FALSE))
  dt <- dt[nzchar(tok)]
  dt[, pos := rowid(r)]
  unique(dt, by = c("r", "tok"))
}

# =============================================================== loaders ====

#' Prepare the pair table: ids, EIN forms, row index .r.
pf_f_prepare <- function(pairs) {
  P <- as.data.table(pairs)
  P[, .r := .I]
  P[, grant_id := as.character(.id)]
  P[, ein := .ein]
  P[, ein_d := .mf_digits(.ein)]
  P[]
}

#' External tables restricted to what P needs. `frame_tabs` is the list built by
#' build.R from the TRI-V2 frame (funder / address YES lookups, group context).
pf_f_context <- function(P, M, frame_tabs, paths = PF_F_PATHS, cache_dir = NULL, verbose = TRUE) {
  say <- function(...) if (verbose) message(sprintf(...))
  ctx <- new.env(); ctx$cache <- new.env(); ctx$paths <- paths
  rs <- readRDS(paths$refslim)
  ctx$ref <- rs$ref_cand; ctx$place <- rs$place; ctx$n_ref <- rs$n_ref
  ctx$idf <- data.table(token = names(rs$token_idf), idf = as.numeric(rs$token_idf)); setkey(ctx$idf, token)
  ctx$name_freq <- data.table(name_key = names(rs$name_freq), n = as.integer(rs$name_freq))
  say("  reference: %d rows for %d candidate EINs; %d place keys", nrow(ctx$ref), uniqueN(ctx$ref$.ein), nrow(ctx$place))
  ctx$frame <- frame_tabs
  ctx$recipients <- M$recipients; ctx$grant_ctx <- M$grant_ctx; ctx$labels_cases <- M$labels[, .(grant_id, purpose_band)]

  # NCCS unified BMF: candidates + funders, one row per EIN (latest last_year_in_bmf)
  need <- unique(c(P$ein_d, .mf_digits(M$grant_ctx$EIN2), .mf_digits(M$grant_ctx$ORG_EIN)))
  bmf_cache <- if (!is.null(cache_dir)) file.path(cache_dir, "bmf_candidates.rds") else NULL
  bmf <- NULL
  if (!is.null(bmf_cache) && file.exists(bmf_cache)) {
    b0 <- readRDS(bmf_cache); if (all(need %in% attr(b0, "eins_requested"))) bmf <- b0
  }
  if (is.null(bmf)) {
    t0 <- Sys.time()
    bmf <- fread(paths$bmf, select = c("ein", "org_name_raw", "dba_name_raw", "in_care_of_name_raw",
      "subsection_code", "ruling_date", "group_exemption_number", "affiliation_code", "foundation_code",
      "ntee_code_clean", "revenue_amount", "asset_amount", "filing_requirement_code", "first_year_in_bmf",
      "last_year_in_bmf", "org_addr_state", "org_addr_zip", "org_addr_full"),
      colClasses = list(character = c("ein", "ruling_date", "org_addr_zip")), showProgress = FALSE)
    n_all <- nrow(bmf)
    bmf[, ein := .mf_digits(ein)]
    bmf <- bmf[ein %in% need]
    setorder(bmf, ein, -last_year_in_bmf, na.last = TRUE)
    bmf <- bmf[!duplicated(ein)]
    attr(bmf, "eins_requested") <- need; attr(bmf, "n_rows_csv") <- n_all
    say("  BMF: %d csv rows -> %d EINs (%.0fs)", n_all, nrow(bmf), as.numeric(difftime(Sys.time(), t0, units = "secs")))
    if (!is.null(bmf_cache)) saveRDS(bmf, bmf_cache)
  }
  ctx$bmf <- bmf

  ot <- readRDS(paths$orgtext)
  ctx$orgtext <- ot[ein %in% unique(P$ein_d)]
  # document frequency over the whole org-text bundle, for purpose coverage IDF
  t0 <- Sys.time()
  toks <- pf_purpose_tokens(ot$all_text, unique_only = TRUE)
  df <- table(unlist(toks, use.names = FALSE))
  ctx$text_idf <- setNames(log(length(toks) / as.numeric(df)), names(df))
  say("  org text: %d bundle rows, %d for candidates; idf over %d tokens (%.0fs)", nrow(ot), nrow(ctx$orgtext),
      length(ctx$text_idf), as.numeric(difftime(Sys.time(), t0, units = "secs")))
  rm(ot, toks, df)
  af <- readRDS(paths$affil)
  e_all <- unique(c(P$ein_d, ctx$bmf$ein))
  ctx$affil <- unique(rbind(af[a %in% e_all & b %in% e_all, .(a, b)], af[a %in% e_all & b %in% e_all, .(a = b, b = a)]))
  dy <- readRDS(paths$dyads)
  ctx$dyads <- dy[ein_a %in% P$ein_d & ein_b %in% P$ein_d, .(ein_a, ein_b, dyad_class)]
  say("  affiliation links among candidates/funders: %d directed; dyads among candidates: %d", nrow(ctx$affil), nrow(ctx$dyads))
  ctx
}

# shared intermediates ---------------------------------------------------------
.mf_tokens <- function(P, ctx) .mf_cache(ctx, "tokens", {
  idf <- ctx$idf; max_idf <- max(idf$idf)
  Tx <- .mf_tok_long(P$name_key_x, P$.r); Ty <- .mf_tok_long(P$name_key_y, P$.r)
  Tx[idf, on = .(tok = token), idf := i.idf]; Tx[is.na(idf), idf := max_idf]
  Ty[idf, on = .(tok = token), idf := i.idf]; Ty[is.na(idf), idf := max_idf]
  Tx[Ty, on = .(r, tok), `:=`(iny = TRUE, posy = i.pos)]; Tx[is.na(iny), iny := FALSE]
  Ty[Tx, on = .(r, tok), inx := TRUE];                    Ty[is.na(inx), inx := FALSE]
  list(Tx = Tx, Ty = Ty, max_idf = max_idf)
})

.mf_refrow <- function(P, ctx) .mf_cache(ctx, "refrow", {
  ctx$ref[data.table(.row = P$.y), on = ".row",
          .(name, street_key, zip5, is_po_box, is_mail_only, name_placeholder)]
})

.mf_ein_facts <- function(P, ctx) .mf_cache(ctx, "ein_facts", {
  ref <- ctx$ref
  E <- ref[, .(ein_n_rows = .N, ein_n_names = uniqueN(name_key), ein_n_cities = uniqueN(city)), by = .ein]
  out <- data.table(.r = P$.r, .ein = P$.ein, nkx = P$name_key_x, cityx = P$city_x)
  out[E, on = ".ein", `:=`(ein_n_rows = i.ein_n_rows, ein_n_names = i.ein_n_names, ein_n_cities = i.ein_n_cities)]
  AE <- unique(ref[nzchar(name_key), .(.ein, name_key)])
  AC <- unique(ref[nzchar(city), .(.ein, city)])
  out[AE, on = .(.ein, nkx = name_key), any_exact := TRUE]
  out[AC, on = .(.ein, cityx = city), any_city := TRUE]
  for (v in c("any_exact", "any_city")) set(out, j = v, value = out[[v]] %in% TRUE)
  for (v in c("ein_n_rows", "ein_n_names", "ein_n_cities")) set(out, j = v, value = .mf_num0(out[[v]]))
  out
})

# group-level helpers: the identity's grant rows and funders
.mf_group <- function(P, ctx) .mf_cache(ctx, "group", {
  gc <- ctx$grant_ctx
  gc[, amt := suppressWarnings(as.numeric(PF_15_G_PAID_AMT))]
  gc[, yr := suppressWarnings(as.integer(TAX_YEAR))]
  gc[, funder := .mf_digits(EIN2)]
  Gq <- gc[, .(n_grants = .N, n_funders = uniqueN(funder), dollars = sum(amt, na.rm = TRUE),
               mean_amt = mean(amt, na.rm = TRUE), n_years = uniqueN(yr), min_year = min(yr, na.rm = TRUE),
               max_year = max(yr, na.rm = TRUE), n_renderings = uniqueN(.mf_clean(recip_name)),
               has_street = any(.mf_nz(recip_street)),
               purpose_any = any(pf_purpose_is_contentful(PF_15_G_PAID_PURPOSE)),
               purpose_text = paste(unique(PF_15_G_PAID_PURPOSE[pf_purpose_is_contentful(PF_15_G_PAID_PURPOSE)]), collapse = " "),
               rtype = names(sort(table(as.character(recipient_type)), decreasing = TRUE))[1],
               looks_personal = any(looks_personal %in% TRUE), flag_individual = any(flag_individual %in% TRUE),
               flag_government = any(flag_government %in% TRUE), is_foreign = any(is_foreign %in% TRUE),
               name_truncated = any(name_truncated %in% TRUE),
               rel_any = any(.mf_nz(PF_15_G_PAID_RELATIONSHIP) & !toupper(PF_15_G_PAID_RELATIONSHIP) %in% c("NONE", "N/A", "NA", "NO", "0")),
               keys = list(unique(key[.mf_nz(key)])), funders = list(unique(funder[nzchar(funder)]))),
           by = .(grant_id = identity)]
  Gq[!is.finite(mean_amt), mean_amt := NA]
  Gq
})

# ============================================================ families ======

# A. Name tokens (as npmatch).
pf_f_names <- function(P, ctx) {
  tk <- .mf_tokens(P, ctx); Tx <- tk$Tx; Ty <- tk$Ty; n <- nrow(P)
  Tx[, `:=`(idf_sh = idf * iny, idf_un = fifelse(iny, 0, idf))]
  Ty[, `:=`(idf_sh = idf * inx, idf_un = fifelse(inx, 0, idf))]
  ax <- Tx[, .(nx = .N, shx = sum(iny), idfx = sum(idf), idfshx = sum(idf_sh), unmax_x = max(idf_un)), by = r]
  ay <- Ty[, .(ny = .N, shy = sum(inx), idfy = sum(idf), idfshy = sum(idf_sh), unmax_y = max(idf_un)), by = r]
  rx <- Tx[order(r, -idf, pos)][!duplicated(r), .(r, rarest_in = iny)]
  ry <- Ty[order(r, -idf, pos)][!duplicated(r), .(r, rarest_in = inx)]
  S <- Tx[iny == TRUE][order(r, pos)]
  S[, prev := shift(posy)]; S[r != shift(r), prev := NA]
  so <- S[, .(bad = any(!is.na(prev) & posy < prev)), by = r]
  C <- merge(Tx[, .(r, tx = tok)], Ty[, .(r, ty = tok)], by = "r", allow.cartesian = TRUE)
  C[, sim := 1 - stringdist(tx, ty, method = "jw", p = 0.1, nthread = 4)]
  C <- C[sim >= 0.92]
  fx <- C[, .(f = uniqueN(tx)), by = r]; fy <- C[, .(f = uniqueN(ty)), by = r]; rm(C)
  g <- function(tab, col, fill = 0) { v <- rep(fill, n); v[tab$r] <- tab[[col]]; v }
  nx <- g(ax, "nx"); ny <- g(ay, "ny"); shx <- g(ax, "shx"); shy <- g(ay, "shy")
  idfx <- g(ax, "idfx"); idfy <- g(ay, "idfy")
  sx <- .mf_clean(P$name_key_x); sy <- .mf_clean(P$name_key_y)
  d <- data.table(
    tok_jaccard = ifelse(nx + ny - shx > 0, shx / (nx + ny - shx), 0),
    tok_cov_x = ifelse(nx > 0, shx / nx, 0), tok_cov_y = ifelse(ny > 0, shy / ny, 0),
    tok_idf_cov_x = ifelse(idfx > 0, g(ax, "idfshx") / idfx, 0),
    tok_idf_cov_y = ifelse(idfy > 0, g(ay, "idfshy") / idfy, 0),
    tok_n_x = nx, tok_n_y = ny, tok_n_diff = nx - ny,
    tok_first_eq = as.integer(nzchar(sx) & sub(" .*$", "", sx) == sub(" .*$", "", sy)),
    tok_last_eq  = as.integer(nzchar(sx) & sub("^.* ", "", sx) == sub("^.* ", "", sy)),
    tok_order_eq = as.integer(shx > 0 & !(g(so, "bad", FALSE) %in% TRUE)),
    tok_rarest_x_in_y = as.integer(g(rx, "rarest_in", FALSE) %in% TRUE),
    tok_rarest_y_in_x = as.integer(g(ry, "rarest_in", FALSE) %in% TRUE),
    tok_unshared_max_idf_x = g(ax, "unmax_x"), tok_unshared_max_idf_y = g(ay, "unmax_y"),
    tok_unshared_n_x = nx - shx, tok_unshared_n_y = ny - shy,
    tok_fuzzy_cov = ifelse(nx + ny > 0, (g(fx, "f") + g(fy, "f")) / (nx + ny), 0),
    tok_despaced_eq = as.integer(nzchar(sx) & gsub(" ", "", sx) == gsub(" ", "", sy)),
    tok_subset_x = as.integer(nx > 0 & shx == nx), tok_subset_y = as.integer(ny > 0 & shy == ny))
  d[, tok_idf_cov_min := pmin(tok_idf_cov_x, tok_idf_cov_y)]
  src <- "pairs name_key_x/name_key_y; REF-augmented token_idf"
  dict <- .mf_dict("A",
    c("tok_jaccard", "numeric", "Jaccard of the distinct-token sets of name_key", src),
    c("tok_cov_x", "numeric", "Share of grant-name tokens found in the reference name", src),
    c("tok_cov_y", "numeric", "Share of reference tokens found in the grant name", src),
    c("tok_idf_cov_x", "numeric", "IDF-weighted share of grant-name tokens found on the reference side", src),
    c("tok_idf_cov_y", "numeric", "IDF-weighted share of reference tokens found on the grant side", src),
    c("tok_idf_cov_min", "numeric", "min(tok_idf_cov_x, tok_idf_cov_y); catches one-sided containment", src),
    c("tok_n_x", "numeric", "Distinct tokens in the grant name_key", src),
    c("tok_n_y", "numeric", "Distinct tokens in the reference name_key", src),
    c("tok_n_diff", "numeric", "tok_n_x - tok_n_y", src),
    c("tok_first_eq", "binary", "First tokens equal", src),
    c("tok_last_eq", "binary", "Last tokens equal", src),
    c("tok_order_eq", "binary", "Shared tokens appear in the same order on both sides", src),
    c("tok_rarest_x_in_y", "binary", "The grant name's highest-IDF token appears in the reference name", src),
    c("tok_rarest_y_in_x", "binary", "The reference's highest-IDF token appears in the grant name", src),
    c("tok_unshared_max_idf_x", "numeric", "Max IDF among grant tokens absent from the reference (0 if none)", src),
    c("tok_unshared_max_idf_y", "numeric", "Max IDF among reference tokens absent from the grant name (0 if none)", src),
    c("tok_unshared_n_x", "numeric", "Grant tokens absent from the reference", src),
    c("tok_unshared_n_y", "numeric", "Reference tokens absent from the grant name", src),
    c("tok_fuzzy_cov", "numeric", "Share of all tokens with a partner at Jaro-Winkler >= 0.92 (typos)", src),
    c("tok_despaced_eq", "binary", "name_key equal once spaces are removed", src),
    c("tok_subset_x", "binary", "Every grant token is in the reference name", src),
    c("tok_subset_y", "binary", "Every reference token is in the grant name", src),
    c("tok_stem_cov", "numeric", "Coverage after stemming", "not built: [later] as in npmatch"),
    c("tok_synonym_cov", "numeric", "Coverage with a synonym table", "not built: [later] as in npmatch"))
  .mf_out(d, dict)
}

# B. Keyword tri-states (npmatch's lexicon, unchanged).
MF_KW <- list(
  kw_foundation  = c("FOUNDATION", "FDN", "FUND", "ENDOWMENT", "TRUST"),
  kw_friends     = c("FRIENDS OF", "AUXILIARY", "GUILD", "SUPPORTERS"),
  kw_booster     = c("BOOSTER", "BOOSTERS", "PTA", "PTO", "PTSA", "PARENT", "ALUMNI"),
  kw_chapter     = c("CHAPTER", "LOCAL", "POST", "LODGE", "COUNCIL", "DISTRICT", "SECTION",
                     "BRANCH", "UNIT", "TROOP", "DEPARTMENT", "DEPT"),
  kw_church      = c("CHURCH", "MINISTRY", "MINISTRIES", "PARISH", "TEMPLE", "MOSQUE",
                     "SYNAGOGUE", "CONGREGATION", "FELLOWSHIP"),
  kw_housing     = c("HOUSING", "APARTMENTS", "APTS", "VILLAGE", "RESIDENCES", "HOMES", "MANOR",
                     "TOWERS", "HDFC", "DEVELOPMENT FUND"),
  kw_health      = c("HOSPITAL", "HOSP", "HEALTH", "MEDICAL", "CLINIC", "CARE", "NURSING", "HEALTHCARE"),
  kw_edu         = c("UNIVERSITY", "UNIV", "COLLEGE", "SCHOOL", "ACADEMY", "INSTITUTE", "INST", "SEMINARY"),
  kw_assoc       = c("ASSOCIATION", "ASSN", "ASSOC", "SOCIETY", "LEAGUE", "CLUB", "ALLIANCE",
                     "COALITION", "FEDERATION"),
  kw_center      = c("CENTER", "CENTRE", "CTR"),
  kw_national    = c("NATIONAL", "NATL", "INTERNATIONAL", "INTL", "AMERICA", "AMERICAN", "USA", "US"),
  kw_scope_local = c("COUNTY", "CITY", "AREA", "REGIONAL", "COMMUNITY"),
  kw_govt        = c("AUTHORITY", "COMMISSION", "BOARD", "DISTRICT", "DEPARTMENT", "DEPT", "AGENCY"),
  kw_fire_ems    = c("FIRE", "RESCUE", "AMBULANCE", "EMS", "VOLUNTEER"),
  kw_holding     = c("HOLDING", "HOLDINGS", "PROPERTIES", "REALTY", "CORPORATION", "CORP"),
  kw_research    = c("RESEARCH", "INSTITUTE", "INST", "LABORATORY"))
MF_INC_FORMS <- c("INC", "CORP", "LLC", "CO", "LTD", "LP", "PLLC")

pf_f_keywords <- function(P, ctx) {
  sx <- paste0(" ", .mf_clean(P$name_x), " | ", .mf_clean(P$name_key_x), " ")
  sy <- paste0(" ", .mf_clean(P$name_y), " | ", .mf_clean(P$name_key_y), " ")
  d <- data.table(.tmp = seq_len(nrow(P))); dl <- list()
  for (g in names(MF_KW)) {
    re <- paste0(" (", paste(MF_KW[[g]], collapse = "|"), ") ")
    set(d, j = g, value = .mf_tri(.mf_strmap(sx, function(u) grepl(re, u)), .mf_strmap(sy, function(u) grepl(re, u))))
    dl[[g]] <- c(g, "tristate", paste0("Keyword group on each name: ", paste(MF_KW[[g]], collapse = ", ")),
                 "pairs name_x/name_key_x vs name_y/name_key_y")
  }
  rawx <- .mf_clean(P$name_raw_x); rawy <- .mf_clean(P$name_raw_y)
  d[, kw_the := .mf_tri(grepl("^THE ", rawx), grepl("^THE ", rawy))]
  d[, kw_inc := .mf_tri(P$name_form_x %in% MF_INC_FORMS | grepl(" NFP$", rawx),
                        P$name_form_y %in% MF_INC_FORMS | grepl(" NFP$", rawy))]
  d[, .tmp := NULL]
  dict <- do.call(.mf_dict, c(list("B"), unname(dl), list(
    c("kw_the", "tristate", "Raw name starts with THE", "pairs name_raw_x / name_raw_y"),
    c("kw_inc", "tristate", "Name carries a corporate legal suffix (INC/CORP/LLC/CO/LTD/LP/PLLC, or ends NFP)", "pairs name_form_*, name_raw_*"),
    c("kw_learned_*", "tristate", "Learned lexicon", "not built: [later] as in npmatch"))))
  .mf_out(d, dict)
}

# C. Numbers, ordinals, identifiers (as npmatch).
MF_ROMAN <- c("I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII",
              "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX")
MF_SUFFIX <- c("INC", "INCORPORATED", "CORP", "CORPORATION", "LLC", "CO", "COMPANY", "LTD",
               "LIMITED", "LP", "NFP", "PLLC", "THE")
.mf_trailing_serial <- function(s) {
  tl <- strsplit(.mf_clean(s), " ", fixed = TRUE)
  last <- vapply(tl, function(t) {
    t <- t[nzchar(t)]
    while (length(t) > 1 && t[length(t)] %in% MF_SUFFIX) t <- t[-length(t)]
    if (length(t) < 2) return("")
    t[length(t)]
  }, character(1))
  list(roman = match(last, MF_ROMAN),
       arabic = suppressWarnings(as.integer(ifelse(grepl("^[0-9]{1,3}$", last), last, NA))))
}
.mf_num_sets <- function(a, b) {
  a <- strsplit(ifelse(is.na(a), "", a), " ", fixed = TRUE); b <- strsplit(ifelse(is.na(b), "", b), " ", fixed = TRUE)
  mapply(function(x, y) { x <- x[nzchar(x)]; y <- y[nzchar(y)]
    if (!length(x) || !length(y)) NA else length(intersect(x, y)) > 0 }, a, b)
}
pf_f_numbers <- function(P, ctx) {
  num_eq <- .mf_pairmap(P$name_nums_x, P$name_nums_y, .mf_num_sets)
  jx <- .mf_digits(P$name_nums_x); jy <- .mf_digits(P$name_nums_y)
  kx <- .mf_digits(P$name_key_x); ky <- .mf_digits(P$name_key_y)
  joined_eq <- (nzchar(jx) & jx == jy) | (nzchar(kx) & kx == ky)
  rx <- .mf_strmap(P$name_x, function(u) { z <- .mf_trailing_serial(u); paste(z$roman, z$arabic) })
  ry <- .mf_strmap(P$name_y, function(u) { z <- .mf_trailing_serial(u); paste(z$roman, z$arabic) })
  rom_x <- suppressWarnings(as.integer(sub(" .*", "", rx))); ara_x <- suppressWarnings(as.integer(sub(".* ", "", rx)))
  rom_y <- suppressWarnings(as.integer(sub(" .*", "", ry))); ara_y <- suppressWarnings(as.integer(sub(".* ", "", ry)))
  any_rom <- !is.na(rom_x) | !is.na(rom_y)
  ser_x <- ifelse(any_rom, ifelse(!is.na(rom_x), rom_x, ara_x), NA)
  ser_y <- ifelse(any_rom, ifelse(!is.na(rom_y), rom_y, ara_y), NA)
  d <- data.table(
    num_state = .mf_atom(P$name_nums_x, P$name_nums_y, eq = num_eq),
    num_joined_eq = as.integer(joined_eq),
    roman_state = .mf_atom(as.character(ser_x), as.character(ser_y)),
    ord_state = .mf_atom(P$name_ord_x, P$name_ord_y),
    dir_state = .mf_atom(P$name_dir_x, P$name_dir_y),
    gen_state = .mf_atom(P$name_gen_rank_x, P$name_gen_rank_y))
  src <- "pairs name_nums_*, name_ord_*, name_dir_*, name_gen_rank_*"
  dict <- .mf_dict("C",
    c("num_state", "atom", "Agreement on embedded number sets (equal = the sets intersect)", src),
    c("num_joined_eq", "binary", "Digits equal once separators are removed", src),
    c("roman_state", "atom", "Agreement on the trailing serial when either side has a Roman numeral I-XX", "pairs name_x / name_y"),
    c("ord_state", "atom", "Agreement on ordinal markers", src),
    c("dir_state", "atom", "Agreement on compass words", src),
    c("gen_state", "atom", "Agreement on generation words (JR/SR; almost always both_missing)", src),
    c("year_in_name_state", "atom", "A 4-digit year in the name", "not built: [later] as in npmatch"))
  .mf_out(d, dict)
}

# D. String distances on the whole name (npmatch, minus the SAM URL feature).
.mf_initials <- function(s, drop_stop = FALSE) {
  tl <- strsplit(.mf_clean(s), " ", fixed = TRUE)
  stop <- c("OF", "THE", "AND", "FOR", "IN", "AT", "ON", "A")
  vapply(tl, function(t) { t <- t[nzchar(t)]; if (drop_stop) t <- t[!t %in% stop]
    paste(substr(t, 1, 1), collapse = "") }, character(1))
}
pf_f_distances <- function(P, ctx) {
  ax <- P$name_key_x; ay <- P$name_key_y
  sims <- .mf_pairmap(ax, ay, function(a, b) {
    jw  <- 1 - stringdist(a, b, method = "jw", p = 0.1, nthread = 4)
    lv  <- 1 - stringdist(a, b, method = "lv", nthread = 4) / pmax(1, nchar(a), nchar(b))
    cs  <- 1 - stringdist(a, b, method = "cosine", q = 3, nthread = 4)
    cs[!is.finite(cs)] <- as.numeric(a == b)[!is.finite(cs)]
    lcd <- stringdist(a, b, method = "lcs", nthread = 4)
    lcs <- ((nchar(a) + nchar(b) - lcd) / 2) / pmax(1, nchar(a), nchar(b))
    srt <- function(z) vapply(strsplit(z, " ", fixed = TRUE), function(t) paste(sort(t), collapse = " "), "")
    ts  <- 1 - stringdist(srt(a), srt(b), method = "jw", p = 0.1, nthread = 4)
    paste(jw, lv, cs, lcs, ts)
  })
  m <- matrix(as.numeric(unlist(strsplit(sims, " ", fixed = TRUE))), ncol = 5, byrow = TRUE)
  m[!is.finite(m)] <- 0
  raw_jw <- .mf_pairmap(.mf_clean(P$name_raw_x), .mf_clean(P$name_raw_y),
                        function(a, b) 1 - stringdist(a, b, method = "jw", p = 0.1, nthread = 4))
  dx <- gsub(" ", "", .mf_clean(ax)); dy <- gsub(" ", "", .mf_clean(ay))
  ix1 <- .mf_strmap(ax, .mf_initials); iy1 <- .mf_strmap(ay, .mf_initials)
  ix2 <- .mf_strmap(ax, function(u) .mf_initials(u, TRUE)); iy2 <- .mf_strmap(ay, function(u) .mf_initials(u, TRUE))
  ntx <- lengths(strsplit(.mf_clean(ax), " ")); nty <- lengths(strsplit(.mf_clean(ay), " "))
  tk <- .mf_tokens(P, ctx)
  code <- function(t) ifelse(grepl("[A-Z]", t), suppressWarnings(phonetic(gsub("[^A-Z]", "", t))), t)
  sxl <- unique(tk$Tx[, .(r, c = .mf_strmap(tok, code))]); syl <- unique(tk$Ty[, .(r, c = .mf_strmap(tok, code))])
  sxl[syl, on = .(r, c), m := TRUE]; syl[sxl, on = .(r, c), m := TRUE]
  n <- nrow(P)
  cnt <- function(tab) { a <- tab[, .(k = sum(m %in% TRUE), n = .N), by = r]; o <- matrix(0, n, 2); o[a$r, 1] <- a$k; o[a$r, 2] <- a$n; o }
  cx <- cnt(sxl); cy <- cnt(syl)
  d <- data.table(sim_jw = m[, 1], sim_lv = m[, 2], sim_cos3 = m[, 3], sim_lcs = m[, 4], sim_tsort = m[, 5],
                  sim_raw_jw = .mf_num0(raw_jw),
                  acro_x_of_y = .mf_b(nchar(dx) >= 2 & nty >= 2 & (dx == iy1 | dx == iy2)),
                  acro_y_of_x = .mf_b(nchar(dy) >= 2 & ntx >= 2 & (dy == ix1 | dy == ix2)),
                  acro_eq = .mf_b(ntx >= 2 & nty >= 2 & (ix1 == iy1 | (nchar(ix2) >= 2 & ix2 == iy2))),
                  sim_soundex_cov = ifelse(cx[, 2] + cy[, 2] > 0, (cx[, 1] + cy[, 1]) / (cx[, 2] + cy[, 2]), 0))
  src <- "pairs name_key_x / name_key_y; stringdist"
  dict <- .mf_dict("D",
    c("sim_jw", "numeric", "Jaro-Winkler similarity (p = 0.1) on name_key", src),
    c("sim_lv", "numeric", "1 - Levenshtein / max length, on name_key", src),
    c("sim_cos3", "numeric", "Cosine similarity of character 3-grams on name_key", src),
    c("sim_lcs", "numeric", "Longest common subsequence / max length, on name_key", src),
    c("sim_tsort", "numeric", "Jaro-Winkler on token-sorted name_key", src),
    c("sim_raw_jw", "numeric", "Jaro-Winkler on the raw names (uppercased, punctuation removed)", "pairs name_raw_x / name_raw_y"),
    c("acro_x_of_y", "binary", "Grant name (despaced) equals the reference name's initials", src),
    c("acro_y_of_x", "binary", "Reference name (despaced) equals the grant name's initials", src),
    c("acro_eq", "binary", "Initials of both names equal (both >= 2 tokens)", src),
    c("sim_soundex_cov", "numeric", "Share of tokens whose soundex code appears on the other side", src),
    c("sim_url_x_y", "binary", "SAM URL vs name", "not built: a 990-PF grant row names no recipient URL"),
    c("sim_embed", "numeric", "Cosine of sentence embeddings", "not built: [later] as in npmatch"))
  .mf_out(d, dict)
}

# E. Name form and quality.
pf_f_form <- function(P, ctx) {
  rr <- .mf_refrow(P, ctx)
  rawy <- trimws(ifelse(is.na(P$name_raw_y), "", P$name_raw_y)); cy <- .mf_clean(rawy)
  dbax <- .mf_clean(P$dba_x)
  d <- data.table(
    form_x = .mf_fac(P$name_form_x, na = "none", min_n = 30),
    form_y = .mf_fac(P$name_form_y, na = "none", min_n = 30),
    trunc_y = .mf_b(nchar(rawy) >= 35 | grepl(" (OF|THE|AND|FOR|IN|AT|ON|TO|A)$", cy)),
    placeholder_y = .mf_b(rr$name_placeholder),
    name_len_x = nchar(ifelse(is.na(P$name_key_x), "", P$name_key_x)),
    name_len_y = nchar(ifelse(is.na(P$name_key_y), "", P$name_key_y)),
    name_ver_x = .mf_fac(P$name_ver_x, na = "none"),
    name_ver_y = .mf_fac(P$name_ver_y, na = "none"),
    dba_x_has = .mf_b(nzchar(dbax)),
    dba_eq_legal_x = .mf_b(nzchar(dbax) & dbax == .mf_clean(P$name_raw_x)))
  dict <- .mf_dict("E",
    c("form_x", "factor", "Legal form on the grant name (name_form_x; none = no suffix; levels < 30 rows -> other)", "pairs name_form_x"),
    c("form_y", "factor", "Legal form on the reference row (levels < 30 rows -> other)", "pairs name_form_y"),
    c("trunc_y", "binary", "Reference raw name >= 35 chars or ends in a connector word (IRS field limit)", "pairs name_raw_y"),
    c("placeholder_y", "binary", "Reference name_placeholder on the matched row", "REF-augmented via .y"),
    c("name_len_x", "numeric", "Characters in the grant name_key", "pairs name_key_x"),
    c("name_len_y", "numeric", "Characters in the reference name_key", "pairs name_key_y"),
    c("name_ver_x", "factor", "Which grant name field matched (MAIN, DBA, TOKEN_OVERLAP, none)", "pairs name_ver_x"),
    c("name_ver_y", "factor", "Which reference name field matched", "pairs name_ver_y"),
    c("dba_x_has", "binary", "The identity carries an alternate rendering (pfmatch maps it to dba_x; npmatch: SAM DBA)", "pairs dba_x"),
    c("dba_eq_legal_x", "binary", "The alternate rendering equals the representative name (cleaned)", "pairs dba_x, name_raw_x"))
  .mf_out(d, dict)
}

# F. Reference provenance, EIN level (REF-augmented: no variant/layer columns).
pf_f_provenance <- function(P, ctx) {
  rr <- .mf_refrow(P, ctx); ef <- .mf_ein_facts(P, ctx)
  b <- ctx$bmf; i <- match(P$ein_d, b$ein)
  legal <- .mf_clean(b$org_name_raw[i])
  d <- data.table(
    ein_n_rows = .mf_l1p(ef$ein_n_rows), ein_n_names = .mf_l1p(ef$ein_n_names),
    ein_n_cities = .mf_l1p(ef$ein_n_cities),
    ein_best_is_legal = .mf_b(nzchar(legal) & .mf_clean(rr$name) == legal),
    ein_legal_eq_x = .mf_b(nzchar(legal) & .mf_clean(P$name_raw_x) == legal),
    ein_any_name_exact = .mf_b(ef$any_exact),
    ein_any_city_match = .mf_b(ef$any_city),
    mail_only_y = .mf_b(rr$is_mail_only), pobox_y = .mf_b(rr$is_po_box))
  src <- "REF-augmented rows of the candidate EIN"
  dict <- .mf_dict("F",
    c("ein_n_rows", "count", "log1p(reference rows for this EIN) (augmented renderings)", src),
    c("ein_n_names", "count", "log1p(distinct name_keys of this EIN)", src),
    c("ein_n_cities", "count", "log1p(distinct cities across the EIN's rows)", src),
    c("ein_best_is_legal", "binary", "The matched reference row carries the BMF legal name (cleaned equality)", "REF row via .y + NCCS BMF org_name_raw"),
    c("ein_legal_eq_x", "binary", "The grant name equals the BMF legal name (cleaned)", "pairs name_raw_x + NCCS BMF"),
    c("ein_any_name_exact", "binary", "Some row of the EIN has name_key equal to the grant name_key", src),
    c("ein_any_city_match", "binary", "Some row of the EIN has the grant's city", src),
    c("mail_only_y", "binary", "Matched reference row is a mail-only address", "REF row via .y"),
    c("pobox_y", "binary", "Matched reference row is a PO box", "REF row via .y"),
    c("var_class", "factor", "matchdb variant class", "not built: REF-augmented has no variant_class"),
    c("layer", "factor", "matchdb layer (active/inactive)", "not built: REF-augmented `active` is NA everywhere; see bmf_last_year (K)"))
  .mf_out(d, dict)
}

# G. Address atoms (as npmatch).
MF_STTYPES <- c("ST", "AVE", "AV", "BLVD", "RD", "DR", "LN", "CT", "PL", "WAY", "PKWY", "HWY",
  "CIR", "TER", "TRL", "SQ", "PIKE", "LOOP", "PLZ", "ALY", "ROW", "RUN", "PATH", "XING", "CTR",
  "TPKE", "EXPY", "FWY", "PT", "CV", "BND", "CRES", "HL", "HTS", "LNDG", "MALL", "PASS", "PARK",
  "RDG", "SPUR", "WALK", "GRN", "CMN", "CRK", "VW", "VLG", "ML", "STA", "RTE", "RT", "ROUTE", "TRCE")
MF_DIRS <- c("N", "S", "E", "W", "NE", "NW", "SE", "SW", "NORTH", "SOUTH", "EAST", "WEST")
.mf_street_parse1 <- function(s) {
  s <- .mf_clean(s)
  pob <- grepl("^(P ?O ?)?BOX [0-9A-Z]|^POB [0-9]|^PO DRAWER|^P O DRAWER|^DRAWER [0-9]", s)
  tl <- strsplit(s, " ", fixed = TRUE)
  out <- vapply(seq_along(tl), function(i) {
    t <- tl[[i]]; t <- t[nzchar(t)]
    if (!length(t)) return(c("", "", ""))
    if (pob[i]) { nm <- t[grepl("[0-9]", t)][1]; return(c(ifelse(is.na(nm), "", nm), "PO BOX", "")) }
    num <- ""; typ <- ""
    if (grepl("^[0-9]", t[1])) { num <- t[1]; t <- t[-1] }
    if (length(t) > 1 && t[1] %in% MF_DIRS) t <- t[-1]
    if (length(t) > 1 && t[length(t)] %in% MF_DIRS) t <- t[-length(t)]
    if (length(t) > 1 && t[length(t)] %in% MF_STTYPES) { typ <- t[length(t)]; t <- t[-length(t)] }
    c(num, paste(t, collapse = " "), typ)
  }, character(3))
  list(num = out[1, ], name = out[2, ], type = out[3, ], pobox = pob)
}
.mf_unit_norm <- function(u) {
  u <- .mf_clean(u)
  gsub(" ", "", gsub("^(STE|SUITE|UNIT|APT|RM|ROOM|FL|FLOOR|BLDG|NO|DEPT|PMB|LOT|SPC)( |$)", "", u))
}
pf_f_address <- function(P, ctx) {
  sxn <- ifelse(is.na(P$street_norm_x), "", P$street_norm_x); syn <- ifelse(is.na(P$street_norm_y), "", P$street_norm_y)
  ux <- unique(sxn); uy <- unique(syn)
  px <- .mf_street_parse1(ux); py <- .mf_street_parse1(uy)
  ix <- match(sxn, ux); iy <- match(syn, uy)
  nx <- px$name[ix]; ny <- py$name[iy]
  stname_sim <- .mf_pairmap(nx, ny, function(a, b)
    ifelse(nzchar(a) & nzchar(b), 1 - stringdist(a, b, method = "jw", p = 0.1, nthread = 4), 0))
  unx <- .mf_unit_norm(ifelse(.mf_nz(P$street_unit_id_x), P$street_unit_id_x, P$unit_x))
  uny <- .mf_unit_norm(ifelse(.mf_nz(P$street_unit_id_y), P$street_unit_id_y, P$unit_y))
  cx <- .mf_clean(P$city_x); cy <- .mf_clean(P$city_y)
  sfx <- .mf_clean(P$street_norm_x); sfy <- .mf_clean(P$street_norm_y)
  d <- data.table(
    stnum_state = .mf_atom(px$num[ix], py$num[iy]),
    stname_sim = .mf_num0(stname_sim),
    sttype_state = .mf_atom(px$type[ix], py$type[iy]),
    unit_state = .mf_atom(unx, uny),
    pobox_state = .mf_tri(px$pobox[ix], py$pobox[iy]),
    zip5_eq = .mf_b(P$geo_zip5 == 1), zip3_eq = .mf_b(P$geo_zip3 == 1), zip9_eq = .mf_b(P$geo_zip9 == 1),
    city_eq = .mf_b(nzchar(cx) & cx == cy),
    city_jw = .mf_pairmap(cx, cy, function(a, b) ifelse(nzchar(a) & nzchar(b), 1 - stringdist(a, b, method = "jw", p = 0.1), 0)),
    state_eq = .mf_b(.mf_nz(P$state_x) & P$state_x == P$state_y),
    street_full_eq = .mf_b(nzchar(sfx) & sfx == sfy),
    addr_shared = .mf_l1p(P$addr_shared), addr_units = .mf_l1p(P$addr_units),
    addr_unit_coverage = .mf_num0(P$addr_unit_coverage), addr_top_name_share = .mf_num0(P$addr_top_name_share),
    addr_class = .mf_fac(P$addr_class, levels = c("single", "cluster", "building", "shared", "federated")))
  src <- "pairs street_norm_*, unit_*, city_*, state_*, geo_*"
  dict <- .mf_dict("G",
    c("stnum_state", "atom", "Agreement on the house number (PO box number for boxes)", src),
    c("stname_sim", "numeric", "Jaro-Winkler on the street name without number, direction or type", src),
    c("sttype_state", "atom", "Agreement on the street type", src),
    c("unit_state", "atom", "Agreement on the unit / suite id", src),
    c("pobox_state", "tristate", "PO box on the grant and/or reference side", src),
    c("zip5_eq", "binary", "ZIP5 agree (geo_zip5)", "pairs geo_zip5"),
    c("zip3_eq", "binary", "ZIP3 agree (geo_zip3)", "pairs geo_zip3"),
    c("zip9_eq", "binary", "ZIP+4 agree (geo_zip9)", "pairs geo_zip9"),
    c("city_eq", "binary", "City strings equal", src),
    c("city_jw", "numeric", "Jaro-Winkler on city", src),
    c("state_eq", "binary", "State equal", src),
    c("street_full_eq", "binary", "Normalized street strings equal", src),
    c("addr_shared", "count", "log1p(records sharing the reference address) (npmatch addr_shared)", "pairs addr_shared"),
    c("addr_units", "count", "log1p(distinct units at the address)", "pairs addr_units"),
    c("addr_unit_coverage", "numeric", "Share of records at the address carrying a unit", "pairs addr_unit_coverage"),
    c("addr_top_name_share", "numeric", "Share of the most common name at the address", "pairs addr_top_name_share"),
    c("addr_class", "factor", "npmatch address class", "pairs addr_class"),
    c("geo_dist_km", "numeric", "Distance between geocodes", "not built: grant side not geocoded"),
    c("county_eq", "binary", "County agreement", "not built: grant side has no county"))
  .mf_out(d, dict)
}

# H. Place: crowding at the matched reference row's address, whole reference.
pf_f_place <- function(P, ctx) {
  rr <- .mf_refrow(P, ctx)
  key <- paste(rr$street_key, rr$zip5)
  i <- match(key, ctx$place$place_key); i[!.mf_nz(rr$street_key)] <- NA
  ne <- ctx$place$place_n_eins[i]
  d <- data.table(place_n_eins = .mf_l1p(ne), place_n_names = .mf_l1p(ctx$place$place_n_names[i]),
                  place_multi_ein = .mf_b(ne >= 2), place_missing = .mf_b(is.na(i)))
  src <- "REF-augmented, all rows sharing the matched row's street_key + zip5"
  dict <- .mf_dict("H",
    c("place_n_eins", "count", "log1p(distinct EINs at the matched reference address)", src),
    c("place_n_names", "count", "log1p(distinct name_keys at that address)", src),
    c("place_multi_ein", "binary", "Two or more EINs at that address", src),
    c("place_missing", "binary", "The matched row has no street_key", src),
    c("place_flag_*", "binary", "matchdb place flags (CMRA, care-of, bank trust, group, agent churn)", "not built: no matchdb place table for REF-augmented"))
  .mf_out(d, dict)
}

# I. Rarity of the name (as npmatch).
pf_f_rarity <- function(P, ctx) {
  tk <- .mf_tokens(P, ctx); n <- nrow(P)
  Nref <- ctx$n_ref
  ax <- tk$Tx[, .(s = sum(idf), mx = max(idf), mn = mean(idf), sh = sum(idf * iny)), by = r]
  rare <- tk$Tx[order(r, -idf)][!duplicated(r), .(r, df = Nref * exp(-idf))]
  g <- function(tab, col) { v <- numeric(n); v[tab$r] <- tab[[col]]; v }
  nf <- ctx$name_freq
  d <- data.table(
    name_freq_y = .mf_l1p(nf$n[match(P$name_key_y, nf$name_key)]),
    name_freq_x = .mf_l1p(nf$n[match(P$name_key_x, nf$name_key)]),
    name_idf_sum_x = g(ax, "s"), name_idf_mean_x = g(ax, "mn"), name_idf_max_x = g(ax, "mx"),
    shared_idf_sum = g(ax, "sh"), rare_tok_neighbors = log1p(g(rare, "df")))
  src <- "REF-augmented token_idf / name_freq"
  dict <- .mf_dict("I",
    c("name_freq_y", "count", "log1p(reference rows with exactly the reference name_key)", src),
    c("name_freq_x", "count", "log1p(reference rows with exactly the grant name_key) (0 = not in the reference)", src),
    c("name_idf_sum_x", "numeric", "Sum of token IDF of the grant name", src),
    c("name_idf_mean_x", "numeric", "Mean token IDF of the grant name", src),
    c("name_idf_max_x", "numeric", "Max token IDF of the grant name", src),
    c("shared_idf_sum", "numeric", "Sum of IDF of the grant tokens found in the reference name", src),
    c("rare_tok_neighbors", "count", "log1p(reference rows containing the grant name's rarest token), assuming idf = ln(N/df)", src),
    c("acro_freq", "count", "Names with these initials", "not built: [later] as in npmatch"))
  .mf_out(d, dict)
}

# J. Competition within the identity (all candidates, before the shortlist).
pf_f_competition <- function(P, ctx) {
  ef <- .mf_ein_facts(P, ctx)
  W <- data.table(.r = P$.r, gid = P$grant_id, ein = P$ein_d, score = P$score, veto = P$veto %in% TRUE,
                  exact = .mf_b(.mf_nz(P$name_key_x) & P$name_key_x == P$name_key_y),
                  any_exact = .mf_b(ef$any_exact), city = .mf_b(ef$any_city | (P$city_x == P$city_y) %in% TRUE),
                  zip = .mf_b(P$geo_zip5 == 1))
  W[, q_n_cand_eins := .N, by = gid]
  W[, q_n_exact_name_eins := sum(exact), by = gid]
  W[, q_n_any_exact_eins := sum(any_exact), by = gid]
  W[, q_n_same_city_eins := sum(city), by = gid]
  W[, q_n_same_zip_eins := sum(zip), by = gid]
  W[, q_rule_rank := frank(-score, ties.method = "min"), by = gid]
  W[, q_top := max(score), by = gid]
  W[, q_rule_gap_top := q_top - score]
  W[, sc_nv := fifelse(veto, NA_real_, score)]
  W[, `:=`(q_top_nv = suppressWarnings(max(sc_nv, na.rm = TRUE)),
           q_2nd_nv = { s <- sort(sc_nv[!is.na(sc_nv)], decreasing = TRUE); if (length(s) >= 2) s[2] else 0 }), by = gid]
  W[!is.finite(q_top_nv), `:=`(q_top_nv = 0, q_2nd_nv = 0)]
  W[, q_rule_margin := q_top_nv - q_2nd_nv]
  W[, q_n_close := sum(!veto & score >= q_top_nv - 0.05), by = gid]
  W[, q_other_exact_while_not := as.integer((q_n_any_exact_eins - any_exact) > 0 & any_exact == 0)]
  W[, q_n_other_exact_name := q_n_exact_name_eins - exact]
  setorder(W, .r)
  d <- W[, .(q_n_cand_eins = log1p(q_n_cand_eins), q_n_exact_name_eins, q_n_any_exact_eins, q_rule_rank,
             q_rule_gap_top, q_rule_margin, q_top_score = q_top, q_n_close, q_n_same_city_eins = log1p(q_n_same_city_eins),
             q_n_same_zip_eins = log1p(q_n_same_zip_eins), q_other_exact_while_not, q_n_other_exact_name)]
  src <- "within-identity aggregates over all candidates (no labels)"
  dict <- .mf_dict("J",
    c("q_n_cand_eins", "count", "log1p(distinct candidate EINs for the identity, full candidate set)", src),
    c("q_n_exact_name_eins", "numeric", "Candidate EINs whose matched name_key equals the grant name_key", src),
    c("q_n_any_exact_eins", "numeric", "Candidate EINs with SOME reference row whose name_key equals the grant name_key", src),
    c("q_rule_rank", "numeric", "Rank of this EIN by rule score (1 = best, ties = min)", src),
    c("q_rule_gap_top", "numeric", "Identity's top rule score minus this EIN's", src),
    c("q_rule_margin", "numeric", "Top minus runner-up rule score among non-vetoed candidates", src),
    c("q_top_score", "numeric", "Identity's top rule score", src),
    c("q_n_close", "numeric", "Non-vetoed candidates within 0.05 of the top (npmatch's tie band)", src),
    c("q_n_same_city_eins", "count", "log1p(candidate EINs with a row in the grant's city)", src),
    c("q_n_same_zip_eins", "count", "log1p(candidate EINs with ZIP5 agreement)", src),
    c("q_other_exact_while_not", "binary", "Another candidate has an exact-name row while this one has none (npmatch's q_other_legal_exact, without the legal/alias split)", src),
    c("q_n_other_exact_name", "numeric", "Other candidates whose matched name_key equals the grant name_key", src),
    c("q_family_size", "numeric", "Other candidates in the same brand cluster", "not built here: see P6 (dyads and Schedule A/R links)"))
  .mf_out(d, dict)
}

# K. NCCS BMF organization attributes, by candidate EIN (as npmatch).
pf_f_bmf <- function(P, ctx, ref_year = 2026) {
  b <- ctx$bmf; i <- match(P$ein_d, b$ein); f <- function(v) b[[v]][i]
  sub <- f("subsection_code"); aff <- f("affiliation_code"); fc <- f("foundation_code")
  ry <- suppressWarnings(as.integer(substr(f("ruling_date"), 1, 4))); ry[!is.na(ry) & (ry < 1900 | ry > ref_year)] <- NA
  rev <- f("revenue_amount"); ly <- f("last_year_in_bmf"); fy <- f("first_year_in_bmf")
  ntee <- substr(toupper(ifelse(is.na(f("ntee_code_clean")), "", f("ntee_code_clean"))), 1, 1); ntee[!grepl("^[A-Z]$", ntee)] <- ""
  med_ly <- as.numeric(median(ly, na.rm = TRUE))
  d <- data.table(
    bmf_found = .mf_b(!is.na(i)),
    bmf_subsection = .mf_fac(fifelse(is.na(sub), NA_character_, fifelse(sub %in% c(3L, 4L, 6L, 7L), paste0("c", sub), "other")),
                             levels = c("c3", "c4", "c6", "c7", "other")),
    bmf_affiliation = .mf_fac(fifelse(is.na(aff), NA_character_, fifelse(aff == 3L, "independent",
                      fifelse(aff == 6L, "central", fifelse(aff == 9L, "subordinate", "other")))),
                      levels = c("independent", "central", "subordinate", "other")),
    bmf_group = .mf_b(!is.na(f("group_exemption_number")) & f("group_exemption_number") > 0),
    bmf_foundation = .mf_fac(fifelse(is.na(fc), NA_character_, fifelse(fc == 0L, "not_c3",
                     fifelse(fc %in% 2:4, "private_fdn", fifelse(fc >= 10L, "public_charity", "other")))),
                     levels = c("public_charity", "private_fdn", "not_c3", "other")),
    bmf_has_dba = .mf_b(.mf_nz(f("dba_name_raw"))), bmf_has_care_of = .mf_b(.mf_nz(f("in_care_of_name_raw"))),
    bmf_ruling_age = .mf_num0(ref_year - ry, 0), bmf_ruling_missing = .mf_b(is.na(ry)),
    bmf_log_revenue = .mf_l1p(rev), bmf_revenue_zero_or_missing = .mf_b(is.na(rev) | rev <= 0),
    bmf_log_assets = .mf_l1p(f("asset_amount")),
    bmf_last_year = .mf_num0(ly, med_ly), bmf_years_present = .mf_num0(ly - fy + 1, 0),
    bmf_ntee_major = .mf_fac(ntee, levels = c("missing", LETTERS)),
    bmf_filing_req = .mf_fac(as.character(f("filing_requirement_code")), min_n = 30))
  src <- "../npmatch/data-raw/bmf_unified_geocoded.csv by EIN"
  dict <- .mf_dict("K",
    c("bmf_found", "binary", "The EIN is present in the NCCS unified BMF CSV", src),
    c("bmf_subsection", "factor", "501(c) subsection: c3/c4/c6/c7/other/missing", src),
    c("bmf_affiliation", "factor", "Affiliation code: independent / central / subordinate / other / missing", src),
    c("bmf_group", "binary", "Group exemption number > 0", src),
    c("bmf_foundation", "factor", "Foundation code: public_charity / private_fdn / not_c3 / other / missing", src),
    c("bmf_has_dba", "binary", "The BMF lists a DBA name", src),
    c("bmf_has_care_of", "binary", "The BMF lists an in-care-of name", src),
    c("bmf_ruling_age", "numeric", "2026 - ruling year (0 when missing)", src),
    c("bmf_ruling_missing", "binary", "Ruling date missing or invalid", src),
    c("bmf_log_revenue", "count", "log1p(revenue_amount)", src),
    c("bmf_revenue_zero_or_missing", "binary", "Revenue missing or <= 0", src),
    c("bmf_log_assets", "count", "log1p(asset_amount)", src),
    c("bmf_last_year", "numeric", "last_year_in_bmf (median-filled when absent); the activity signal REF-augmented lacks", src),
    c("bmf_years_present", "numeric", "last - first year in BMF + 1 (0 when absent)", src),
    c("bmf_ntee_major", "factor", "NTEE major group letter A-Z (missing)", src),
    c("bmf_filing_req", "factor", "Filing-requirement code (levels < 30 rows -> other)", src))
  .mf_out(d, dict)
}

# Q. Grant-side group context (replaces npmatch's SAM family L). Constant within
#    an identity; cross-checks against the candidate's BMF record vary by EIN.
pf_f_grant <- function(P, ctx) {
  Gq <- .mf_group(P, ctx); i <- match(P$grant_id, Gq$grant_id); f <- function(v) Gq[[v]][i]
  b <- ctx$bmf; ib <- match(P$ein_d, b$ein)
  fc <- b$foundation_code[ib]; sub <- b$subsection_code[ib]
  rt <- as.character(f("rtype"))
  pb <- ctx$labels_cases$purpose_band[match(P$grant_id, ctx$labels_cases$grant_id)]
  d <- data.table(
    g_rtype = .mf_fac(rt, na = "missing"),
    g_looks_personal = .mf_b(f("looks_personal")), g_flag_individual = .mf_b(f("flag_individual")),
    g_flag_government = .mf_b(f("flag_government")), g_is_foreign = .mf_b(f("is_foreign")),
    g_name_truncated = .mf_b(f("name_truncated")), g_has_street = .mf_b(f("has_street")),
    g_n_grants = .mf_l1p(f("n_grants")), g_n_funders = .mf_l1p(f("n_funders")),
    g_log_dollars = .mf_l1p(f("dollars")), g_n_years = .mf_num0(f("n_years")),
    g_min_year = .mf_num0(f("min_year"), 2020), g_n_renderings = .mf_l1p(f("n_renderings")),
    g_purpose_stated = .mf_b(f("purpose_any")), g_relationship = .mf_b(f("rel_any")),
    g_purpose_band = .mf_fac(pb, na = "missing"),
    x_pf_declared_vs_bmf = .mf_tri(grepl("private|foundation", rt, ignore.case = TRUE), fc %in% 2:4),
    x_pc_declared_vs_bmf_c3 = .mf_tri(grepl("public", rt, ignore.case = TRUE), sub %in% 3L & fc >= 10L),
    x_govt_declared_vs_kw = .mf_tri(f("flag_government") %in% TRUE,
                                    grepl("(^| )(CITY|COUNTY|TOWN|STATE|DEPARTMENT|DEPT|BOARD|COMMISSION|DISTRICT|AUTHORITY)( |$)", .mf_clean(P$name_y))))
  src <- "TRI-V2 grant rows of the identity (pf_prepare() fields)"
  dict <- .mf_dict("Q",
    c("g_rtype", "factor", "Filer-declared recipient type, modal over the identity's grants (pfmatch recipient_type)", src),
    c("g_looks_personal", "binary", "Any grant row flagged looks_personal (individual payee shape)", src),
    c("g_flag_individual", "binary", "Any grant row flagged individual", src),
    c("g_flag_government", "binary", "Any grant row flagged government", src),
    c("g_is_foreign", "binary", "Any grant row with a foreign address", src),
    c("g_name_truncated", "binary", "Any rendering truncated at the e-file field limit", src),
    c("g_has_street", "binary", "Some grant row carries a street address", src),
    c("g_n_grants", "count", "log1p(grant rows collapsed into the identity) (repeat vs one-off)", src),
    c("g_n_funders", "count", "log1p(distinct funders)", src),
    c("g_log_dollars", "count", "log1p(total dollars to the identity)", src),
    c("g_n_years", "numeric", "Distinct tax years", src),
    c("g_min_year", "numeric", "Earliest tax year (e-file vintage; 2020 when missing)", src),
    c("g_n_renderings", "count", "log1p(distinct cleaned renderings of the name)", src),
    c("g_purpose_stated", "binary", "Some grant purpose survives the boilerplate stoplist", src),
    c("g_relationship", "binary", "Some grant row discloses a relationship between funder and recipient", src),
    c("g_purpose_band", "factor", "The round's purpose band (bare / purpose), from the case file", "round case files"),
    c("x_pf_declared_vs_bmf", "tristate", "x = filer called the recipient a private foundation; y = candidate's BMF foundation code is 2-4", "grants + BMF"),
    c("x_pc_declared_vs_bmf_c3", "tristate", "x = filer called it a public charity; y = candidate is a 501(c)(3) public charity in the BMF", "grants + BMF"),
    c("x_govt_declared_vs_kw", "tristate", "x = grant flagged government; y = candidate name carries a government word", "grants + pairs name_y"))
  .mf_out(d, dict)
}

# P. pfmatch-only families.
pf_f_pfmatch <- function(P, ctx) {
  Gq <- .mf_group(P, ctx); gi <- match(P$grant_id, Gq$grant_id)
  fr <- ctx$frame; n <- nrow(P)
  # P1: funder relationship, from OTHER identities' YES in the TRI-V2 frame
  FU <- data.table(.r = rep(P$.r, lengths(Gq$funders[gi])), ein = rep(P$ein_d, lengths(Gq$funders[gi])),
                   gid = rep(P$grant_id, lengths(Gq$funders[gi])), funder = unlist(Gq$funders[gi], use.names = FALSE))
  fy <- fr$funder_yes   # funder, ein, n_ids, ids (other identities' YES picks)
  FU[fy, on = .(funder, ein), n := i.n_ids]
  same_funder <- FU[, .(k = sum(!is.na(n)), m = sum(n, na.rm = TRUE)), by = .r]
  any_f <- FU[, .(a = any(funder %in% fy$funder)), by = .r]
  gp <- fr$grantee_prior  # ein, n_funders (distinct funders with a YES to the EIN in the frame)
  # leave this identity's own funders out of the grantee prior
  own <- FU[!is.na(n), .(own = .N), by = .r]
  # P1b: address anchors (YES identities sharing an address key)
  KK <- data.table(.r = rep(P$.r, lengths(Gq$keys[gi])), ein = rep(P$ein_d, lengths(Gq$keys[gi])),
                   gid = rep(P$grant_id, lengths(Gq$keys[gi])), akey = unlist(Gq$keys[gi], use.names = FALSE))
  ay <- fr$addr_yes     # key, ein, n_ids
  KK[ay, on = .(akey = key, ein), n := i.n_ids]
  anch <- KK[, .(a = sum(n, na.rm = TRUE)), by = .r]
  ak <- ay[, .(n_eins = uniqueN(ein)), by = key]
  KK[ak, on = .(akey = key), ne := i.n_eins]
  q_anch <- KK[, .(ne = max(fifelse(is.na(ne), 0L, ne))), by = gid]
  g <- function(tab, col, fill = 0) { v <- rep(fill, n); v[match(tab$.r, P$.r)] <- tab[[col]]; v }
  # P2: purpose vs the candidate's own text
  ot <- ctx$orgtext; io <- match(P$ein_d, ot$ein)
  ptxt <- Gq$purpose_text[gi]; doc <- ot$all_text[io]
  cov <- .mf_pairmap(ptxt, ifelse(is.na(doc), "", doc), function(a, b) pf_purpose_coverage(a, b, ctx$text_idf))
  # NTEE: candidate vs funders (any funder with the same major group)
  b <- ctx$bmf; cand_ntee <- substr(b$ntee_code_clean[match(P$ein_d, b$ein)], 1, 1)
  FU[, fntee := substr(b$ntee_code_clean[match(funder, b$ein)], 1, 1)]
  FU[, cn := cand_ntee[match(.r, P$.r)]]
  nt <- FU[, .(eq = any(.mf_nz(fntee) & .mf_nz(cn) & fntee == cn), fh = any(.mf_nz(fntee))), by = .r]
  # P3: amount vs the candidate's size
  rev <- b$revenue_amount[match(P$ein_d, b$ein)]
  ma <- Gq$mean_amt[gi]
  # P4: the funder's own address (BMF) vs the grant address and the candidate's address
  FU[, fzip := substr(.mf_digits(b$org_addr_zip[match(funder, b$ein)]), 1, 5)]
  FU[, fst := .mf_clean(sub(",.*$", "", b$org_addr_full[match(funder, b$ein)]))]
  FU[, czip := substr(.mf_digits(b$org_addr_zip[match(ein, b$ein)]), 1, 5)]
  FU[, cst := .mf_clean(sub(",.*$", "", b$org_addr_full[match(ein, b$ein)]))]
  FU[, xzip := P$zip5_x[match(.r, P$.r)]]
  FU[, xst := .mf_clean(P$street_x[match(.r, P$.r)])]
  fa <- FU[, .(grant_at_funder_zip = any(nzchar(fzip) & fzip == xzip),
               grant_at_funder_street = any(nzchar(fst) & nchar(fst) >= 6 & fst == xst & fzip == xzip),
               cand_at_funder_street = any(nzchar(fst) & nchar(fst) >= 6 & fst == cst & fzip == czip),
               funder_linked = any(paste(funder, ein) %in% paste(ctx$affil$a, ctx$affil$b))), by = .r]
  # P5: arms and siblings
  armx <- .mf_strmap(P$name_raw_x, pf_is_arm); army <- .mf_strmap(P$name_raw_y, pf_is_arm)
  corex <- .mf_strmap(P$name_raw_x, pf_arm_core); corey <- .mf_strmap(P$name_raw_y, pf_arm_core)
  W <- data.table(.r = P$.r, gid = P$grant_id, ein = P$ein_d, core = corey, arm = army)
  W[, q_core_n := uniqueN(ein), by = .(gid, core)]
  W[, q_core_arm_mix := uniqueN(arm) > 1, by = .(gid, core)]
  sibre <- pf_sibling_words()
  tx <- .mf_tok_long(.mf_clean(P$name_raw_x), P$.r); ty <- .mf_tok_long(.mf_clean(P$name_raw_y), P$.r)
  ty[tx, on = .(r, tok), inx := TRUE]
  added <- ty[is.na(inx), .(add = paste(tok, collapse = " ")), by = r]
  sib <- logical(n); sib[match(added$r, P$.r)] <- grepl(sibre, paste0(" ", added$add, " "))
  # P6: dyads and Schedule A/R links among the identity's candidates
  CE <- unique(data.table(gid = P$grant_id, ein = P$ein_d))
  dy <- ctx$dyads
  L <- merge(CE, dy, by.x = "ein", by.y = "ein_a", allow.cartesian = TRUE)
  L <- L[paste(gid, ein_b) %in% paste(CE$gid, CE$ein)]
  L2 <- merge(CE, dy, by.x = "ein", by.y = "ein_b", allow.cartesian = TRUE)
  L2 <- L2[paste(gid, ein_a) %in% paste(CE$gid, CE$ein)]
  DY <- rbind(L[, .(gid, ein, dyad_class)], L2[, .(gid, ein, dyad_class)])
  dyq <- DY[, .(any = TRUE, subst = any(dyad_class == "substitutable")), by = .(gid, ein)]
  AF <- merge(CE, ctx$affil, by.x = "ein", by.y = "a", allow.cartesian = TRUE)
  AF <- AF[paste(gid, b) %in% paste(CE$gid, CE$ein)][, .(n = uniqueN(b)), by = .(gid, ein)]
  k1 <- paste(P$grant_id, P$ein_d)
  d <- data.table(
    fr_same_funder_yes = .mf_l1p(g(same_funder, "m")),
    fr_same_funder_any = .mf_b(g(same_funder, "k") > 0),
    fr_funder_has_yes = .mf_b(g(any_f, "a", FALSE)),
    fr_grantee_prior = .mf_l1p(pmax(0, .mf_num0(gp$n_funders[match(P$ein_d, gp$ein)]) - g(own, "own"))),
    fr_addr_anchor = .mf_l1p(g(anch, "a")),
    q_addr_anchor_eins = .mf_num0(q_anch$ne[match(P$grant_id, q_anch$gid)]),
    pur_cov = .mf_num0(cov), pur_cov_missing = .mf_b(is.na(cov)),
    txt_found = .mf_b(!is.na(io)), txt_has_mission = .mf_b(ot$has_mission[io]),
    txt_has_program = .mf_b(ot$has_program[io]), txt_n_programs = .mf_l1p(ot$n_programs[io]),
    txt_len = .mf_l1p(nchar(paste(ot$mission[io], ot$prog_all[io]))),
    ntee_funder_eq = .mf_b(g(nt, "eq", FALSE)), ntee_funder_missing = .mf_b(!g(nt, "fh", FALSE)),
    amt_vs_rev = fifelse(!is.na(rev) & rev > 0 & !is.na(ma), log1p(pmax(ma, 0)) - log1p(rev), 0),
    amt_gt_rev = .mf_b(!is.na(rev) & rev > 0 & !is.na(ma) & ma > rev),
    amt_vs_rev_missing = .mf_b(is.na(rev) | rev <= 0 | is.na(ma)),
    fd_grant_at_funder_zip = .mf_b(g(fa, "grant_at_funder_zip", FALSE)),
    fd_grant_at_funder_street = .mf_b(g(fa, "grant_at_funder_street", FALSE)),
    fd_cand_at_funder_street = .mf_b(g(fa, "cand_at_funder_street", FALSE)),
    fd_funder_linked = .mf_b(g(fa, "funder_linked", FALSE)),
    arm_state = .mf_tri(armx, army),
    arm_core_eq = .mf_b(nzchar(corex) & corex == corey),
    q_core_twin = .mf_b(W$q_core_n > 1),
    q_core_arm_mix = .mf_b(W$q_core_arm_mix),
    sib_added = .mf_b(sib),
    dy_in_q = .mf_b(!is.na(match(k1, paste(dyq$gid, dyq$ein)))),
    dy_subst_in_q = .mf_b(dyq$subst[match(k1, paste(dyq$gid, dyq$ein))]),
    af_link_in_q = .mf_l1p(AF$n[match(k1, paste(AF$gid, AF$ein))]))
  dict <- .mf_dict("P",
    c("fr_same_funder_yes", "count", "log1p(other identities in the TRI-V2 frame, from one of this identity's funders, that cleared YES to this EIN)", "TRI-V2 frame (other identities only)"),
    c("fr_same_funder_any", "binary", "Some funder of this identity has a YES to this EIN on another identity", "TRI-V2 frame"),
    c("fr_funder_has_yes", "binary", "Some funder of this identity has any YES in the frame (context for the two above)", "TRI-V2 frame"),
    c("fr_grantee_prior", "count", "log1p(distinct OTHER funders with a YES to this EIN in the frame)", "TRI-V2 frame"),
    c("fr_addr_anchor", "count", "log1p(YES identities at the same street+ZIP key that matched this EIN) -- the triangulation anchor as a feature", "TRI-V2 frame (key = street|zip)"),
    c("q_addr_anchor_eins", "numeric", "Identity-level: distinct YES EINs anchored at its address keys", "TRI-V2 frame"),
    c("pur_cov", "numeric", "IDF containment of the grant purpose in the candidate's mission/program/NTEE text (pf_purpose_coverage); 0 when undefined", "ORG-TEXT-BUNDLE + grant purposes"),
    c("pur_cov_missing", "binary", "Purpose coverage undefined (bare purpose or no text)", "ORG-TEXT-BUNDLE"),
    c("txt_found", "binary", "The candidate has an ORG-TEXT row (files a 990/990-EZ with text)", "ORG-TEXT-BUNDLE"),
    c("txt_has_mission", "binary", "The candidate reports a mission statement", "ORG-TEXT-BUNDLE"),
    c("txt_has_program", "binary", "The candidate reports program services", "ORG-TEXT-BUNDLE"),
    c("txt_n_programs", "count", "log1p(program services reported)", "ORG-TEXT-BUNDLE"),
    c("txt_len", "count", "log1p(characters of mission + program text) (a size prior)", "ORG-TEXT-BUNDLE"),
    c("ntee_funder_eq", "binary", "The candidate's NTEE major group equals some funder's", "BMF"),
    c("ntee_funder_missing", "binary", "No funder NTEE available", "BMF"),
    c("amt_vs_rev", "numeric", "log1p(mean grant) - log1p(candidate revenue); 0 when missing", "grants + BMF"),
    c("amt_gt_rev", "binary", "Mean grant exceeds the candidate's annual revenue", "grants + BMF"),
    c("amt_vs_rev_missing", "binary", "Revenue or amount missing", "grants + BMF"),
    c("fd_grant_at_funder_zip", "binary", "The grant address ZIP5 is the funder's own BMF ZIP", "grants + BMF (funder EIN2)"),
    c("fd_grant_at_funder_street", "binary", "The grant address is the funder's own street address (pass-through / related-party shape)", "grants + BMF"),
    c("fd_cand_at_funder_street", "binary", "The CANDIDATE's BMF address is the funder's own street address", "BMF"),
    c("fd_funder_linked", "binary", "Schedule A/R link between a funder and the candidate", "AFFIL-LINKS"),
    c("arm_state", "tristate", "pf_is_arm() on the grant name (x) and the candidate name (y): fundraising/support arm shape", "pfmatch R/affiliation.R"),
    c("arm_core_eq", "binary", "pf_arm_core() of both names equal (same body once arm markers and suffixes are removed)", "pfmatch R/affiliation.R"),
    c("q_core_twin", "binary", "Another candidate of the identity shares this candidate's arm core", "pairs, pf_arm_core()"),
    c("q_core_arm_mix", "binary", "Candidates sharing this core include both an arm and a non-arm (operating entity vs its foundation in the list)", "pairs, pf_is_arm()"),
    c("sib_added", "binary", "The candidate name adds a sibling-entity marker (pf_sibling_words(): STAFF ASSN, ALUMNI, AUXILIARY, PAC ...) absent from the grant name", "pfmatch R/sibling.R"),
    c("dy_in_q", "binary", "The candidate forms a pfmatch dyad with another candidate of the identity", "PF-DYADS-UNIFIED"),
    c("dy_subst_in_q", "binary", "... a substitutable dyad", "PF-DYADS-UNIFIED"),
    c("af_link_in_q", "count", "log1p(other candidates of the identity linked to this one by Schedule A/R)", "AFFIL-LINKS"))
  .mf_out(d, dict)
}

# N. Outputs of the current rules (as npmatch).
pf_f_rule <- function(P, ctx) {
  gi <- function(v) .mf_num0(v, 0)
  d <- data.table(
    cmp_name = .mf_num0(P$name_key), cmp_street = .mf_num0(P$street_key), cmp_city = .mf_num0(P$city), cmp_zip5 = .mf_num0(P$zip5),
    geo_state = gi(P$geo_state), geo_zip5 = gi(P$geo_zip5), geo_zip9 = gi(P$geo_zip9), geo_zip3 = gi(P$geo_zip3),
    geo_stnum = gi(P$geo_stnum), geo_pobox = gi(P$geo_pobox),
    geo_unit = .mf_fac(ifelse(is.na(P$geo_unit), NA, ifelse(P$geo_unit == 1, "match", "mismatch")), na = "na", levels = c("na", "match", "mismatch")),
    veto = .mf_b(P$veto), veto_soft = .mf_b(P$veto_soft),
    name_match_type = .mf_fac(P$name_match_type, na = "none"),
    name_idf = .mf_num0(P$name_idf), name_freq = .mf_l1p(P$name_freq))
  src <- "pairs (npmatch rule outputs)"
  dict <- .mf_dict("N",
    c("rule_score", "numeric", "Current hier rule score (base column)", "pairs score"),
    c("pass", "factor", "Cascade pass that produced the candidate (base column)", "pairs pass"),
    c("cmp_name", "numeric", "npmatch name similarity", src), c("cmp_street", "numeric", "npmatch street similarity", src),
    c("cmp_city", "numeric", "npmatch city similarity", src), c("cmp_zip5", "numeric", "npmatch zip5 similarity", src),
    c("geo_state", "binary", "geo credit: state", src), c("geo_zip5", "binary", "geo credit: zip5", src),
    c("geo_zip9", "binary", "geo credit: zip9", src), c("geo_zip3", "binary", "geo credit: zip3", src),
    c("geo_stnum", "binary", "geo credit: street number", src), c("geo_pobox", "binary", "geo credit: PO box", src),
    c("geo_unit", "factor", "unit comparison: na / match / mismatch", src),
    c("veto", "binary", "Any hard veto fired", src), c("veto_soft", "binary", "Any soft veto fired", src),
    c("name_match_type", "factor", "npmatch name_match_type", src),
    c("name_idf", "numeric", "npmatch name_idf (0 if NA)", src), c("name_freq", "count", "log1p(npmatch name_freq)", src))
  .mf_out(d, dict)
}

# V. Vetoes as features (as npmatch; reasons are the shipped npmatch rule ids).
pf_f_veto <- function(P, ctx) {
  has <- function(col, id) .mf_b(grepl(paste0("(^|;)", id, "(;|$)"), ifelse(is.na(P[[col]]), "", P[[col]])))
  num <- .mf_cache(ctx, "numbers", pf_f_numbers(P, ctx)$data)
  lf <- .mf_nz(P$name_form_x) & .mf_nz(P$name_form_y) & P$name_form_x != P$name_form_y
  d <- data.table(
    veto_number = has("veto_reason", "number_conflict"), veto_ordinal = has("veto_reason", "ordinal_conflict"),
    veto_direction = has("veto_reason", "direction_conflict"), veto_forprofit = has("veto_reason", "forprofit_form"),
    veto_legal_form = .mf_b(lf),
    veto_affiliate = has("veto_soft_reason", "affiliate_suffix"), veto_government = has("veto_soft_reason", "government_entity"),
    veto_roman = .mf_b(num$roman_state == "conflict"),
    veto_number_joined = .mf_b(num$num_state == "conflict" & num$num_joined_eq == 1L))
  dict <- .mf_dict("V",
    c("veto_number", "binary", "number_conflict fired (hard)", "pairs veto_reason"),
    c("veto_ordinal", "binary", "ordinal_conflict fired (hard)", "pairs veto_reason"),
    c("veto_direction", "binary", "direction_conflict fired (hard)", "pairs veto_reason"),
    c("veto_forprofit", "binary", "forprofit_form fired (hard)", "pairs veto_reason"),
    c("veto_legal_form", "binary", "legal_form_conflict (npmatch opt-in): name_form present on both sides and different", "pairs name_form_*"),
    c("veto_affiliate", "binary", "affiliate_suffix fired (soft)", "pairs veto_soft_reason"),
    c("veto_government", "binary", "government_entity fired (soft)", "pairs veto_soft_reason"),
    c("veto_roman", "binary", "Proposed in npmatch: trailing Roman numerals differ", "pairs name_x / name_y"),
    c("veto_number_joined", "binary", "Proposed in npmatch: disjoint numbers equal once joined", "pairs name_nums_*, name_key_*"))
  .mf_out(d, dict)
}

# ============================================================== assemble ====
PF_F_FAMILIES <- list(A = "pf_f_names", B = "pf_f_keywords", C = "pf_f_numbers", D = "pf_f_distances",
                      E = "pf_f_form", F = "pf_f_provenance", G = "pf_f_address", H = "pf_f_place",
                      I = "pf_f_rarity", J = "pf_f_competition", K = "pf_f_bmf", Q = "pf_f_grant",
                      P = "pf_f_pfmatch", N = "pf_f_rule", V = "pf_f_veto")

pf_f_build <- function(P, ctx, families = names(PF_F_FAMILIES), verbose = TRUE) {
  out <- P[, .(.r, grant_id, ein, ein_d, .y, score, pass)]
  dicts <- list(); tim <- list()
  for (fam in families) {
    t0 <- Sys.time()
    r <- get(PF_F_FAMILIES[[fam]])(P, ctx)
    stopifnot(nrow(r$data) == nrow(P))
    dup <- intersect(names(r$data), names(out))
    if (length(dup)) stop("duplicate feature names: ", paste(dup, collapse = ", "))
    out <- cbind(out, r$data)
    dicts[[fam]] <- r$dict
    tim[[fam]] <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
    if (verbose) message(sprintf("  family %s (%s): %d features, %.1fs", fam, PF_F_FAMILIES[[fam]], ncol(r$data), tim[[fam]]))
  }
  setattr(out, "dict", rbindlist(dicts)); setattr(out, "timing", unlist(tim))
  out
}
