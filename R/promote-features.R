# Feature library of the model lab's promote head, ported from
# data-dev/model-lab/00-foundation/features.R (families A-K, Q, P, V) and
# data-dev/model-lab/08-round3/truncation.R. Definitions are unchanged: the
# head (inst/extdata/promote-head) was trained on these exact values, so any
# edit here silently moves its probabilities. Family N (the cascade's own rule
# outputs) is not built because the head does not use it.
#
# Every .pfp_f_<family>(P, ctx) takes the prepared pair table P (one row per
# identity x candidate EIN; `_x` = the grant recipient as filed, `_y` = the
# reference row) and ctx, an environment from .pfp_ctx(), and returns one row
# per row of P, in P's order.
#
# Internal; see pf_promote_context() and pf_promote_maybe().

#' @importFrom data.table data.table as.data.table setorder uniqueN rowid
#'   shift fifelse set setkey copy fread
NULL

utils::globalVariables(c(
  ".r", ".ein", ".row", ".id", ".y", "a", "akey", "amt", "any_city", "any_exact",
  "arm", "b", "c", "cn", "core", "cst", "czip", "dyad_class", "ein", "ein_a",
  "ein_b", "ein_d", "exact", "fntee", "fst", "funder", "fzip", "gid", "i.ein",
  "i.ein_n_cities", "i.ein_n_names", "i.ein_n_rows", "i.idf", "i.n_eins",
  "i.n_ids", "i.pos", "identity", "idf", "idf_sh", "idf_un", "in_shortlist",
  "inx", "iny", "key", "last_year_in_bmf", "mean_amt", "n_ids", "ne", "pos",
  "posy", "prev", "q_n_any_exact_eins", "q_n_exact_name_eins", "q_top_nv",
  "q_2nd_nv", "r", "rank_in_group", "recip_name", "recip_street", "score",
  "sc_nv", "status", "tok", "token", "tr_extends", "tr_q_any_extends",
  "tr_tail_missing", "veto", "xst", "xzip", "yr", "cmp_name", "rule_pick",
  "PF_15_G_PAID_AMT", "TAX_YEAR", "EIN2", "PF_15_G_PAID_PURPOSE",
  "PF_15_G_PAID_RELATIONSHIP", "recipient_type", "looks_personal",
  "flag_individual", "flag_government", "is_foreign", "name_truncated",
  "uid", "p", "grant_id", "place_key", "name_key", "street_key", "zip5", "city",
  "m", "ty", "v", "sim", "tx", "kw_the", "kw_inc", ".tmp", "tok_idf_cov_x",
  "tok_idf_cov_y", "tok_idf_cov_min", "zip", "q_n_cand_eins", "q_n_same_city_eins",
  "q_n_same_zip_eins", "q_other_exact_while_not", "q_n_other_exact_name", "q_core_n",
  "q_core_arm_mix", "add", "n", "k", "own", "subst", "nkx", "cityx", "name_x", "name_y",
  "tr_x_cut_len", "tr_tail_prefix", "tr_head_cov", "tr_drops_while_other_extends",
  "is_po_box", "is_mail_only", "name_placeholder", "name", "rid", "ein_row"))

.pfp_TRI  <- c("neither", "both", "x_only", "y_only")
.pfp_ATOM <- c("both_missing", "equal", "conflict", "x_missing", "y_missing")

# ---------------------------------------------------------------- helpers ----
.pfp_digits <- function(x) gsub("[^0-9]", "", ifelse(is.na(x), "", x))
.pfp_nz     <- function(x) !is.na(x) & nzchar(x)
.pfp_clean  <- function(x) {
  x <- toupper(ifelse(is.na(x), "", as.character(x)))
  trimws(gsub(" +", " ", gsub("[^A-Z0-9 ]", " ", x)))
}
.pfp_l1p    <- function(x) log1p(pmax(0, ifelse(is.na(x), 0, as.numeric(x))))
.pfp_b      <- function(x) as.integer(x %in% TRUE)
.pfp_num0   <- function(x, fill = 0) { x <- as.numeric(x); x[is.na(x)] <- fill; x }
.pfp_tri <- function(xh, yh) {
  xh <- xh %in% TRUE; yh <- yh %in% TRUE
  factor(fifelse(xh & yh, "both", fifelse(xh, "x_only", fifelse(yh, "y_only", "neither"))),
         levels = .pfp_TRI)
}
.pfp_atom <- function(x, y, eq = NULL) {
  xp <- .pfp_nz(x); yp <- .pfp_nz(y)
  e  <- if (is.null(eq)) (x == y) else eq
  factor(fifelse(!xp & !yp, "both_missing", fifelse(!xp, "x_missing", fifelse(!yp, "y_missing",
         fifelse(e %in% TRUE, "equal", "conflict")))), levels = .pfp_ATOM)
}
.pfp_fac <- function(x, levels = NULL, na = "missing", min_n = 0) {
  x <- as.character(x); x[is.na(x) | !nzchar(x)] <- na
  if (min_n > 0) { tb <- table(x); x[x %in% names(tb)[tb < min_n]] <- "other" }
  if (is.null(levels)) levels <- c(na, setdiff(sort(unique(x)), na))
  factor(x, levels = unique(c(levels, setdiff(unique(x), levels))))
}
.pfp_cache <- function(ctx, key, expr) {
  if (is.null(ctx$cache[[key]])) ctx$cache[[key]] <- eval.parent(substitute(expr))
  ctx$cache[[key]]
}
.pfp_pairmap <- function(a, b, f) {
  a[is.na(a)] <- ""; b[is.na(b)] <- ""
  k <- data.table(a = a, b = b); u <- unique(k)
  u[, v := f(a, b)]
  u[k, on = c("a", "b"), v]
}
.pfp_strmap <- function(a, f) { a[is.na(a)] <- ""; u <- unique(a); f(u)[match(a, u)] }
.pfp_tok_long <- function(s, r) {
  s[is.na(s)] <- ""
  tl <- strsplit(s, " ", fixed = TRUE)
  dt <- data.table(r = rep(r, lengths(tl)), tok = unlist(tl, use.names = FALSE))
  dt <- dt[nzchar(tok)]
  dt[, pos := rowid(r)]
  unique(dt, by = c("r", "tok"))
}
.pfp_sd <- function(a, b, ...) stringdist::stringdist(a, b, ...)

# The pair table: ids, EIN forms, row index .r.
.pfp_prepare <- function(pairs) {
  P <- as.data.table(pairs)
  P[, .r := .I]
  P[, grant_id := as.character(.id)]
  P[, ein := .ein]
  P[, ein_d := .pfp_digits(.ein)]
  P[]
}

# shared intermediates ---------------------------------------------------------
.pfp_tokens <- function(P, ctx) .pfp_cache(ctx, "tokens", {
  idf <- ctx$idf; max_idf <- max(idf$idf)
  Tx <- .pfp_tok_long(P$name_key_x, P$.r); Ty <- .pfp_tok_long(P$name_key_y, P$.r)
  Tx[idf, on = c(tok = "token"), idf := i.idf]; Tx[is.na(idf), idf := max_idf]
  Ty[idf, on = c(tok = "token"), idf := i.idf]; Ty[is.na(idf), idf := max_idf]
  Tx[Ty, on = c("r", "tok"), `:=`(iny = TRUE, posy = i.pos)]; Tx[is.na(iny), iny := FALSE]
  Ty[Tx, on = c("r", "tok"), inx := TRUE];                    Ty[is.na(inx), inx := FALSE]
  list(Tx = Tx, Ty = Ty, max_idf = max_idf)
})

.pfp_refrow <- function(P, ctx) .pfp_cache(ctx, "refrow", {
  ctx$ref[data.table(.row = P$.y), on = ".row",
          list(name, street_key, zip5, is_po_box, is_mail_only, name_placeholder)]
})

.pfp_ein_facts <- function(P, ctx) .pfp_cache(ctx, "ein_facts", {
  ref <- ctx$ref
  E <- ref[, list(ein_n_rows = .N, ein_n_names = uniqueN(name_key), ein_n_cities = uniqueN(city)), by = .ein]
  out <- data.table(.r = P$.r, .ein = P$.ein, nkx = P$name_key_x, cityx = P$city_x)
  out[E, on = ".ein", `:=`(ein_n_rows = i.ein_n_rows, ein_n_names = i.ein_n_names, ein_n_cities = i.ein_n_cities)]
  AE <- unique(ref[nzchar(name_key), list(.ein, name_key)])
  AC <- unique(ref[nzchar(city), list(.ein, city)])
  out[AE, on = c(".ein", nkx = "name_key"), any_exact := TRUE]
  out[AC, on = c(".ein", cityx = "city"), any_city := TRUE]
  for (v in c("any_exact", "any_city")) set(out, j = v, value = out[[v]] %in% TRUE)
  for (v in c("ein_n_rows", "ein_n_names", "ein_n_cities")) set(out, j = v, value = .pfp_num0(out[[v]]))
  out
})

# group-level helpers: the identity's grant rows and funders
.pfp_group <- function(P, ctx) .pfp_cache(ctx, "group", {
  gc <- ctx$grant_ctx
  gc[, amt := suppressWarnings(as.numeric(PF_15_G_PAID_AMT))]
  gc[, yr := suppressWarnings(as.integer(TAX_YEAR))]
  gc[, funder := .pfp_digits(EIN2)]
  Gq <- gc[, list(n_grants = .N, n_funders = uniqueN(funder), dollars = sum(amt, na.rm = TRUE),
               mean_amt = mean(amt, na.rm = TRUE), n_years = uniqueN(yr),
               min_year = suppressWarnings(min(yr, na.rm = TRUE)),
               max_year = suppressWarnings(max(yr, na.rm = TRUE)), n_renderings = uniqueN(.pfp_clean(recip_name)),
               has_street = any(.pfp_nz(recip_street)),
               purpose_any = any(pf_purpose_is_contentful(PF_15_G_PAID_PURPOSE)),
               purpose_text = paste(unique(PF_15_G_PAID_PURPOSE[pf_purpose_is_contentful(PF_15_G_PAID_PURPOSE)]), collapse = " "),
               rtype = names(sort(table(as.character(recipient_type)), decreasing = TRUE))[1],
               looks_personal = any(looks_personal %in% TRUE), flag_individual = any(flag_individual %in% TRUE),
               flag_government = any(flag_government %in% TRUE), is_foreign = any(is_foreign %in% TRUE),
               name_truncated = any(name_truncated %in% TRUE),
               rel_any = any(.pfp_nz(PF_15_G_PAID_RELATIONSHIP) & !toupper(PF_15_G_PAID_RELATIONSHIP) %in% c("NONE", "N/A", "NA", "NO", "0")),
               keys = list(unique(key[.pfp_nz(key)])), funders = list(unique(funder[nzchar(funder)]))),
           by = list(grant_id = identity)]
  Gq[!is.finite(mean_amt), mean_amt := NA]
  Gq
})

# ============================================================ families ======

# A. Name tokens.
.pfp_f_names <- function(P, ctx) {
  tk <- .pfp_tokens(P, ctx); Tx <- tk$Tx; Ty <- tk$Ty; n <- nrow(P)
  Tx[, `:=`(idf_sh = idf * iny, idf_un = fifelse(iny, 0, idf))]
  Ty[, `:=`(idf_sh = idf * inx, idf_un = fifelse(inx, 0, idf))]
  ax <- Tx[, list(nx = .N, shx = sum(iny), idfx = sum(idf), idfshx = sum(idf_sh), unmax_x = max(idf_un)), by = r]
  ay <- Ty[, list(ny = .N, shy = sum(inx), idfy = sum(idf), idfshy = sum(idf_sh), unmax_y = max(idf_un)), by = r]
  rx <- Tx[order(r, -idf, pos)][!duplicated(r), list(r, rarest_in = iny)]
  ry <- Ty[order(r, -idf, pos)][!duplicated(r), list(r, rarest_in = inx)]
  S <- Tx[iny == TRUE][order(r, pos)]
  S[, prev := shift(posy)]; S[r != shift(r), prev := NA]
  so <- S[, list(bad = any(!is.na(prev) & posy < prev)), by = r]
  C <- merge(Tx[, list(r, tx = tok)], Ty[, list(r, ty = tok)], by = "r", allow.cartesian = TRUE)
  C[, sim := 1 - .pfp_sd(tx, ty, method = "jw", p = 0.1, nthread = 4)]
  C <- C[sim >= 0.92]
  fx <- C[, list(f = uniqueN(tx)), by = r]; fy <- C[, list(f = uniqueN(ty)), by = r]; rm(C)
  g <- function(tab, col, fill = 0) { v <- rep(fill, n); v[tab$r] <- tab[[col]]; v }
  nx <- g(ax, "nx"); ny <- g(ay, "ny"); shx <- g(ax, "shx"); shy <- g(ay, "shy")
  idfx <- g(ax, "idfx"); idfy <- g(ay, "idfy")
  sx <- .pfp_clean(P$name_key_x); sy <- .pfp_clean(P$name_key_y)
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
  d
}

# B. Keyword tri-states (npmatch's lexicon).
.pfp_KW <- list(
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
.pfp_INC_FORMS <- c("INC", "CORP", "LLC", "CO", "LTD", "LP", "PLLC")

.pfp_f_keywords <- function(P, ctx) {
  sx <- paste0(" ", .pfp_clean(P$name_x), " | ", .pfp_clean(P$name_key_x), " ")
  sy <- paste0(" ", .pfp_clean(P$name_y), " | ", .pfp_clean(P$name_key_y), " ")
  d <- data.table(.tmp = seq_len(nrow(P)))
  for (g in names(.pfp_KW)) {
    re <- paste0(" (", paste(.pfp_KW[[g]], collapse = "|"), ") ")
    set(d, j = g, value = .pfp_tri(.pfp_strmap(sx, function(u) grepl(re, u)), .pfp_strmap(sy, function(u) grepl(re, u))))
  }
  rawx <- .pfp_clean(P$name_raw_x); rawy <- .pfp_clean(P$name_raw_y)
  d[, kw_the := .pfp_tri(grepl("^THE ", rawx), grepl("^THE ", rawy))]
  d[, kw_inc := .pfp_tri(P$name_form_x %in% .pfp_INC_FORMS | grepl(" NFP$", rawx),
                         P$name_form_y %in% .pfp_INC_FORMS | grepl(" NFP$", rawy))]
  d[, .tmp := NULL]
  d
}

# C. Numbers, ordinals, identifiers.
.pfp_ROMAN <- c("I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII",
                "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX")
.pfp_SUFFIX <- c("INC", "INCORPORATED", "CORP", "CORPORATION", "LLC", "CO", "COMPANY", "LTD",
                 "LIMITED", "LP", "NFP", "PLLC", "THE")
.pfp_trailing_serial <- function(s) {
  tl <- strsplit(.pfp_clean(s), " ", fixed = TRUE)
  last <- vapply(tl, function(t) {
    t <- t[nzchar(t)]
    while (length(t) > 1 && t[length(t)] %in% .pfp_SUFFIX) t <- t[-length(t)]
    if (length(t) < 2) return("")
    t[length(t)]
  }, character(1))
  list(roman = match(last, .pfp_ROMAN),
       arabic = suppressWarnings(as.integer(ifelse(grepl("^[0-9]{1,3}$", last), last, NA))))
}
.pfp_num_sets <- function(a, b) {
  a <- strsplit(ifelse(is.na(a), "", a), " ", fixed = TRUE); b <- strsplit(ifelse(is.na(b), "", b), " ", fixed = TRUE)
  mapply(function(x, y) { x <- x[nzchar(x)]; y <- y[nzchar(y)]
    if (!length(x) || !length(y)) NA else length(intersect(x, y)) > 0 }, a, b)
}
.pfp_f_numbers <- function(P, ctx) {
  num_eq <- .pfp_pairmap(P$name_nums_x, P$name_nums_y, .pfp_num_sets)
  jx <- .pfp_digits(P$name_nums_x); jy <- .pfp_digits(P$name_nums_y)
  kx <- .pfp_digits(P$name_key_x); ky <- .pfp_digits(P$name_key_y)
  joined_eq <- (nzchar(jx) & jx == jy) | (nzchar(kx) & kx == ky)
  rx <- .pfp_strmap(P$name_x, function(u) { z <- .pfp_trailing_serial(u); paste(z$roman, z$arabic) })
  ry <- .pfp_strmap(P$name_y, function(u) { z <- .pfp_trailing_serial(u); paste(z$roman, z$arabic) })
  rom_x <- suppressWarnings(as.integer(sub(" .*", "", rx))); ara_x <- suppressWarnings(as.integer(sub(".* ", "", rx)))
  rom_y <- suppressWarnings(as.integer(sub(" .*", "", ry))); ara_y <- suppressWarnings(as.integer(sub(".* ", "", ry)))
  any_rom <- !is.na(rom_x) | !is.na(rom_y)
  ser_x <- ifelse(any_rom, ifelse(!is.na(rom_x), rom_x, ara_x), NA)
  ser_y <- ifelse(any_rom, ifelse(!is.na(rom_y), rom_y, ara_y), NA)
  data.table(
    num_state = .pfp_atom(P$name_nums_x, P$name_nums_y, eq = num_eq),
    num_joined_eq = as.integer(joined_eq),
    roman_state = .pfp_atom(as.character(ser_x), as.character(ser_y)),
    ord_state = .pfp_atom(P$name_ord_x, P$name_ord_y),
    dir_state = .pfp_atom(P$name_dir_x, P$name_dir_y),
    gen_state = .pfp_atom(P$name_gen_rank_x, P$name_gen_rank_y))
}

# D. String distances on the whole name.
.pfp_initials <- function(s, drop_stop = FALSE) {
  tl <- strsplit(.pfp_clean(s), " ", fixed = TRUE)
  stop <- c("OF", "THE", "AND", "FOR", "IN", "AT", "ON", "A")
  vapply(tl, function(t) { t <- t[nzchar(t)]; if (drop_stop) t <- t[!t %in% stop]
    paste(substr(t, 1, 1), collapse = "") }, character(1))
}
.pfp_f_distances <- function(P, ctx) {
  ax <- P$name_key_x; ay <- P$name_key_y
  sims <- .pfp_pairmap(ax, ay, function(a, b) {
    jw  <- 1 - .pfp_sd(a, b, method = "jw", p = 0.1, nthread = 4)
    lv  <- 1 - .pfp_sd(a, b, method = "lv", nthread = 4) / pmax(1, nchar(a), nchar(b))
    cs  <- 1 - .pfp_sd(a, b, method = "cosine", q = 3, nthread = 4)
    cs[!is.finite(cs)] <- as.numeric(a == b)[!is.finite(cs)]
    lcd <- .pfp_sd(a, b, method = "lcs", nthread = 4)
    lcs <- ((nchar(a) + nchar(b) - lcd) / 2) / pmax(1, nchar(a), nchar(b))
    srt <- function(z) vapply(strsplit(z, " ", fixed = TRUE), function(t) paste(sort(t), collapse = " "), "")
    ts  <- 1 - .pfp_sd(srt(a), srt(b), method = "jw", p = 0.1, nthread = 4)
    paste(jw, lv, cs, lcs, ts)
  })
  m <- matrix(as.numeric(unlist(strsplit(sims, " ", fixed = TRUE))), ncol = 5, byrow = TRUE)
  m[!is.finite(m)] <- 0
  raw_jw <- .pfp_pairmap(.pfp_clean(P$name_raw_x), .pfp_clean(P$name_raw_y),
                         function(a, b) 1 - .pfp_sd(a, b, method = "jw", p = 0.1, nthread = 4))
  dx <- gsub(" ", "", .pfp_clean(ax)); dy <- gsub(" ", "", .pfp_clean(ay))
  ix1 <- .pfp_strmap(ax, .pfp_initials); iy1 <- .pfp_strmap(ay, .pfp_initials)
  ix2 <- .pfp_strmap(ax, function(u) .pfp_initials(u, TRUE)); iy2 <- .pfp_strmap(ay, function(u) .pfp_initials(u, TRUE))
  ntx <- lengths(strsplit(.pfp_clean(ax), " ")); nty <- lengths(strsplit(.pfp_clean(ay), " "))
  tk <- .pfp_tokens(P, ctx)
  code <- function(t) ifelse(grepl("[A-Z]", t), suppressWarnings(stringdist::phonetic(gsub("[^A-Z]", "", t))), t)
  sxl <- unique(tk$Tx[, list(r, c = .pfp_strmap(tok, code))]); syl <- unique(tk$Ty[, list(r, c = .pfp_strmap(tok, code))])
  sxl[syl, on = c("r", "c"), m := TRUE]; syl[sxl, on = c("r", "c"), m := TRUE]
  n <- nrow(P)
  cnt <- function(tab) { a <- tab[, list(k = sum(m %in% TRUE), n = .N), by = r]; o <- matrix(0, n, 2); o[a$r, 1] <- a$k; o[a$r, 2] <- a$n; o }
  cx <- cnt(sxl); cy <- cnt(syl)
  data.table(sim_jw = m[, 1], sim_lv = m[, 2], sim_cos3 = m[, 3], sim_lcs = m[, 4], sim_tsort = m[, 5],
             sim_raw_jw = .pfp_num0(raw_jw),
             acro_x_of_y = .pfp_b(nchar(dx) >= 2 & nty >= 2 & (dx == iy1 | dx == iy2)),
             acro_y_of_x = .pfp_b(nchar(dy) >= 2 & ntx >= 2 & (dy == ix1 | dy == ix2)),
             acro_eq = .pfp_b(ntx >= 2 & nty >= 2 & (ix1 == iy1 | (nchar(ix2) >= 2 & ix2 == iy2))),
             sim_soundex_cov = ifelse(cx[, 2] + cy[, 2] > 0, (cx[, 1] + cy[, 1]) / (cx[, 2] + cy[, 2]), 0))
}

# E. Name form and quality.
.pfp_f_form <- function(P, ctx) {
  rr <- .pfp_refrow(P, ctx)
  rawy <- trimws(ifelse(is.na(P$name_raw_y), "", P$name_raw_y)); cy <- .pfp_clean(rawy)
  dbax <- .pfp_clean(P$dba_x)
  data.table(
    form_x = .pfp_fac(P$name_form_x, na = "none", min_n = 30),
    form_y = .pfp_fac(P$name_form_y, na = "none", min_n = 30),
    trunc_y = .pfp_b(nchar(rawy) >= 35 | grepl(" (OF|THE|AND|FOR|IN|AT|ON|TO|A)$", cy)),
    placeholder_y = .pfp_b(rr$name_placeholder),
    name_len_x = nchar(ifelse(is.na(P$name_key_x), "", P$name_key_x)),
    name_len_y = nchar(ifelse(is.na(P$name_key_y), "", P$name_key_y)),
    name_ver_x = .pfp_fac(P$name_ver_x, na = "none"),
    name_ver_y = .pfp_fac(P$name_ver_y, na = "none"),
    dba_x_has = .pfp_b(nzchar(dbax)),
    dba_eq_legal_x = .pfp_b(nzchar(dbax) & dbax == .pfp_clean(P$name_raw_x)))
}

# F. Reference provenance, EIN level.
.pfp_f_provenance <- function(P, ctx) {
  rr <- .pfp_refrow(P, ctx); ef <- .pfp_ein_facts(P, ctx)
  b <- ctx$bmf; i <- match(P$ein_d, b$ein)
  legal <- .pfp_clean(b$org_name_raw[i])
  data.table(
    ein_n_rows = .pfp_l1p(ef$ein_n_rows), ein_n_names = .pfp_l1p(ef$ein_n_names),
    ein_n_cities = .pfp_l1p(ef$ein_n_cities),
    ein_best_is_legal = .pfp_b(nzchar(legal) & .pfp_clean(rr$name) == legal),
    ein_legal_eq_x = .pfp_b(nzchar(legal) & .pfp_clean(P$name_raw_x) == legal),
    ein_any_name_exact = .pfp_b(ef$any_exact),
    ein_any_city_match = .pfp_b(ef$any_city),
    mail_only_y = .pfp_b(rr$is_mail_only), pobox_y = .pfp_b(rr$is_po_box))
}

# G. Address atoms.
.pfp_STTYPES <- c("ST", "AVE", "AV", "BLVD", "RD", "DR", "LN", "CT", "PL", "WAY", "PKWY", "HWY",
  "CIR", "TER", "TRL", "SQ", "PIKE", "LOOP", "PLZ", "ALY", "ROW", "RUN", "PATH", "XING", "CTR",
  "TPKE", "EXPY", "FWY", "PT", "CV", "BND", "CRES", "HL", "HTS", "LNDG", "MALL", "PASS", "PARK",
  "RDG", "SPUR", "WALK", "GRN", "CMN", "CRK", "VW", "VLG", "ML", "STA", "RTE", "RT", "ROUTE", "TRCE")
.pfp_DIRS <- c("N", "S", "E", "W", "NE", "NW", "SE", "SW", "NORTH", "SOUTH", "EAST", "WEST")
.pfp_street_parse1 <- function(s) {
  s <- .pfp_clean(s)
  pob <- grepl("^(P ?O ?)?BOX [0-9A-Z]|^POB [0-9]|^PO DRAWER|^P O DRAWER|^DRAWER [0-9]", s)
  tl <- strsplit(s, " ", fixed = TRUE)
  out <- vapply(seq_along(tl), function(i) {
    t <- tl[[i]]; t <- t[nzchar(t)]
    if (!length(t)) return(c("", "", ""))
    if (pob[i]) { nm <- t[grepl("[0-9]", t)][1]; return(c(ifelse(is.na(nm), "", nm), "PO BOX", "")) }
    num <- ""; typ <- ""
    if (grepl("^[0-9]", t[1])) { num <- t[1]; t <- t[-1] }
    if (length(t) > 1 && t[1] %in% .pfp_DIRS) t <- t[-1]
    if (length(t) > 1 && t[length(t)] %in% .pfp_DIRS) t <- t[-length(t)]
    if (length(t) > 1 && t[length(t)] %in% .pfp_STTYPES) { typ <- t[length(t)]; t <- t[-length(t)] }
    c(num, paste(t, collapse = " "), typ)
  }, character(3))
  list(num = out[1, ], name = out[2, ], type = out[3, ], pobox = pob)
}
.pfp_unit_norm <- function(u) {
  u <- .pfp_clean(u)
  gsub(" ", "", gsub("^(STE|SUITE|UNIT|APT|RM|ROOM|FL|FLOOR|BLDG|NO|DEPT|PMB|LOT|SPC)( |$)", "", u))
}
.pfp_f_address <- function(P, ctx) {
  sxn <- ifelse(is.na(P$street_norm_x), "", P$street_norm_x); syn <- ifelse(is.na(P$street_norm_y), "", P$street_norm_y)
  ux <- unique(sxn); uy <- unique(syn)
  px <- .pfp_street_parse1(ux); py <- .pfp_street_parse1(uy)
  ix <- match(sxn, ux); iy <- match(syn, uy)
  nx <- px$name[ix]; ny <- py$name[iy]
  stname_sim <- .pfp_pairmap(nx, ny, function(a, b)
    ifelse(nzchar(a) & nzchar(b), 1 - .pfp_sd(a, b, method = "jw", p = 0.1, nthread = 4), 0))
  unx <- .pfp_unit_norm(ifelse(.pfp_nz(P$street_unit_id_x), P$street_unit_id_x, P$unit_x))
  uny <- .pfp_unit_norm(ifelse(.pfp_nz(P$street_unit_id_y), P$street_unit_id_y, P$unit_y))
  cx <- .pfp_clean(P$city_x); cy <- .pfp_clean(P$city_y)
  sfx <- .pfp_clean(P$street_norm_x); sfy <- .pfp_clean(P$street_norm_y)
  data.table(
    stnum_state = .pfp_atom(px$num[ix], py$num[iy]),
    stname_sim = .pfp_num0(stname_sim),
    sttype_state = .pfp_atom(px$type[ix], py$type[iy]),
    unit_state = .pfp_atom(unx, uny),
    pobox_state = .pfp_tri(px$pobox[ix], py$pobox[iy]),
    zip5_eq = .pfp_b(P$geo_zip5 == 1), zip3_eq = .pfp_b(P$geo_zip3 == 1), zip9_eq = .pfp_b(P$geo_zip9 == 1),
    city_eq = .pfp_b(nzchar(cx) & cx == cy),
    city_jw = .pfp_pairmap(cx, cy, function(a, b) ifelse(nzchar(a) & nzchar(b), 1 - .pfp_sd(a, b, method = "jw", p = 0.1), 0)),
    state_eq = .pfp_b(.pfp_nz(P$state_x) & P$state_x == P$state_y),
    street_full_eq = .pfp_b(nzchar(sfx) & sfx == sfy),
    addr_shared = .pfp_l1p(P$addr_shared), addr_units = .pfp_l1p(P$addr_units),
    addr_unit_coverage = .pfp_num0(P$addr_unit_coverage), addr_top_name_share = .pfp_num0(P$addr_top_name_share),
    addr_class = .pfp_fac(P$addr_class, levels = c("single", "cluster", "building", "shared", "federated")))
}

# H. Place: crowding at the matched reference row's address, whole reference.
.pfp_f_place <- function(P, ctx) {
  rr <- .pfp_refrow(P, ctx)
  key <- paste(rr$street_key, rr$zip5)
  i <- match(key, ctx$place$place_key); i[!.pfp_nz(rr$street_key)] <- NA
  ne <- ctx$place$place_n_eins[i]
  data.table(place_n_eins = .pfp_l1p(ne), place_n_names = .pfp_l1p(ctx$place$place_n_names[i]),
             place_multi_ein = .pfp_b(ne >= 2), place_missing = .pfp_b(is.na(i)))
}

# I. Rarity of the name.
.pfp_f_rarity <- function(P, ctx) {
  tk <- .pfp_tokens(P, ctx); n <- nrow(P)
  Nref <- ctx$n_ref
  ax <- tk$Tx[, list(s = sum(idf), mx = max(idf), mn = mean(idf), sh = sum(idf * iny)), by = r]
  rare <- tk$Tx[order(r, -idf)][!duplicated(r), list(r, df = Nref * exp(-idf))]
  g <- function(tab, col) { v <- numeric(n); v[tab$r] <- tab[[col]]; v }
  nf <- ctx$name_freq
  data.table(
    name_freq_y = .pfp_l1p(nf$n[match(P$name_key_y, nf$name_key)]),
    name_freq_x = .pfp_l1p(nf$n[match(P$name_key_x, nf$name_key)]),
    name_idf_sum_x = g(ax, "s"), name_idf_mean_x = g(ax, "mn"), name_idf_max_x = g(ax, "mx"),
    shared_idf_sum = g(ax, "sh"), rare_tok_neighbors = log1p(g(rare, "df")))
}

# J. Competition within the identity (all candidates, before the shortlist).
.pfp_f_competition <- function(P, ctx) {
  ef <- .pfp_ein_facts(P, ctx)
  W <- data.table(.r = P$.r, gid = P$grant_id, ein = P$ein_d, score = P$score, veto = P$veto %in% TRUE,
                  exact = .pfp_b(.pfp_nz(P$name_key_x) & P$name_key_x == P$name_key_y),
                  any_exact = .pfp_b(ef$any_exact), city = .pfp_b(ef$any_city | (P$city_x == P$city_y) %in% TRUE),
                  zip = .pfp_b(P$geo_zip5 == 1))
  W[, q_n_cand_eins := .N, by = gid]
  W[, q_n_exact_name_eins := sum(exact), by = gid]
  W[, q_n_any_exact_eins := sum(any_exact), by = gid]
  W[, q_n_same_city_eins := sum(city), by = gid]
  W[, q_n_same_zip_eins := sum(zip), by = gid]
  W[, q_other_exact_while_not := as.integer((q_n_any_exact_eins - any_exact) > 0 & any_exact == 0)]
  W[, q_n_other_exact_name := q_n_exact_name_eins - exact]
  setorder(W, .r)
  W[, list(q_n_cand_eins = log1p(q_n_cand_eins), q_n_exact_name_eins, q_n_any_exact_eins,
           q_n_same_city_eins = log1p(q_n_same_city_eins), q_n_same_zip_eins = log1p(q_n_same_zip_eins),
           q_other_exact_while_not, q_n_other_exact_name)]
}

# K. NCCS BMF organization attributes, by candidate EIN.
.pfp_f_bmf <- function(P, ctx, ref_year = 2026) {
  b <- ctx$bmf; i <- match(P$ein_d, b$ein); f <- function(v) b[[v]][i]
  sub <- f("subsection_code"); aff <- f("affiliation_code"); fc <- f("foundation_code")
  ry <- suppressWarnings(as.integer(substr(f("ruling_date"), 1, 4))); ry[!is.na(ry) & (ry < 1900 | ry > ref_year)] <- NA
  rev <- f("revenue_amount"); ly <- f("last_year_in_bmf"); fy <- f("first_year_in_bmf")
  ntee <- substr(toupper(ifelse(is.na(f("ntee_code_clean")), "", f("ntee_code_clean"))), 1, 1); ntee[!grepl("^[A-Z]$", ntee)] <- ""
  med_ly <- as.numeric(stats::median(ly, na.rm = TRUE))
  data.table(
    bmf_found = .pfp_b(!is.na(i)),
    bmf_subsection = .pfp_fac(fifelse(is.na(sub), NA_character_, fifelse(sub %in% c(3L, 4L, 6L, 7L), paste0("c", sub), "other")),
                              levels = c("c3", "c4", "c6", "c7", "other")),
    bmf_affiliation = .pfp_fac(fifelse(is.na(aff), NA_character_, fifelse(aff == 3L, "independent",
                      fifelse(aff == 6L, "central", fifelse(aff == 9L, "subordinate", "other")))),
                      levels = c("independent", "central", "subordinate", "other")),
    bmf_group = .pfp_b(!is.na(f("group_exemption_number")) & f("group_exemption_number") > 0),
    bmf_foundation = .pfp_fac(fifelse(is.na(fc), NA_character_, fifelse(fc == 0L, "not_c3",
                     fifelse(fc %in% 2:4, "private_fdn", fifelse(fc >= 10L, "public_charity", "other")))),
                     levels = c("public_charity", "private_fdn", "not_c3", "other")),
    bmf_has_dba = .pfp_b(.pfp_nz(f("dba_name_raw"))), bmf_has_care_of = .pfp_b(.pfp_nz(f("in_care_of_name_raw"))),
    bmf_ruling_age = .pfp_num0(ref_year - ry, 0), bmf_ruling_missing = .pfp_b(is.na(ry)),
    bmf_log_revenue = .pfp_l1p(rev), bmf_revenue_zero_or_missing = .pfp_b(is.na(rev) | rev <= 0),
    bmf_log_assets = .pfp_l1p(f("asset_amount")),
    bmf_last_year = .pfp_num0(ly, med_ly), bmf_years_present = .pfp_num0(ly - fy + 1, 0),
    bmf_ntee_major = .pfp_fac(ntee, levels = c("missing", LETTERS)),
    bmf_filing_req = .pfp_fac(as.character(f("filing_requirement_code")), min_n = 30))
}

# Q. Grant-side group context.
.pfp_f_grant <- function(P, ctx) {
  Gq <- .pfp_group(P, ctx); i <- match(P$grant_id, Gq$grant_id); f <- function(v) Gq[[v]][i]
  b <- ctx$bmf; ib <- match(P$ein_d, b$ein)
  fc <- b$foundation_code[ib]; sub <- b$subsection_code[ib]
  rt <- as.character(f("rtype"))
  # the lab read this from the round's case file; the draws defined it as
  # "purpose" when any grant row's purpose survives the stoplist
  pb <- ifelse(f("purpose_any") %in% TRUE, "purpose", "bare")
  pb[is.na(i)] <- NA_character_
  data.table(
    g_rtype = .pfp_fac(rt, na = "missing"),
    g_looks_personal = .pfp_b(f("looks_personal")), g_flag_individual = .pfp_b(f("flag_individual")),
    g_flag_government = .pfp_b(f("flag_government")), g_is_foreign = .pfp_b(f("is_foreign")),
    g_name_truncated = .pfp_b(f("name_truncated")), g_has_street = .pfp_b(f("has_street")),
    g_n_grants = .pfp_l1p(f("n_grants")), g_n_funders = .pfp_l1p(f("n_funders")),
    g_log_dollars = .pfp_l1p(f("dollars")), g_n_years = .pfp_num0(f("n_years")),
    g_min_year = .pfp_num0(f("min_year"), 2020), g_n_renderings = .pfp_l1p(f("n_renderings")),
    g_purpose_stated = .pfp_b(f("purpose_any")), g_relationship = .pfp_b(f("rel_any")),
    g_purpose_band = .pfp_fac(pb, na = "missing"),
    x_pf_declared_vs_bmf = .pfp_tri(grepl("private|foundation", rt, ignore.case = TRUE), fc %in% 2:4),
    x_pc_declared_vs_bmf_c3 = .pfp_tri(grepl("public", rt, ignore.case = TRUE), sub %in% 3L & fc >= 10L),
    x_govt_declared_vs_kw = .pfp_tri(f("flag_government") %in% TRUE,
                                     grepl("(^| )(CITY|COUNTY|TOWN|STATE|DEPARTMENT|DEPT|BOARD|COMMISSION|DISTRICT|AUTHORITY)( |$)", .pfp_clean(P$name_y))))
}

# P. pfmatch-only families.
.pfp_f_pfmatch <- function(P, ctx) {
  Gq <- .pfp_group(P, ctx); gi <- match(P$grant_id, Gq$grant_id)
  fr <- ctx$frame; n <- nrow(P)
  # P1: funder relationship, from OTHER identities' YES in the frame
  FU <- data.table(.r = rep(P$.r, lengths(Gq$funders[gi])), ein = rep(P$ein_d, lengths(Gq$funders[gi])),
                   gid = rep(P$grant_id, lengths(Gq$funders[gi])), funder = unlist(Gq$funders[gi], use.names = FALSE))
  fy <- fr$funder_yes
  FU[fy, on = c("funder", "ein"), n := i.n_ids]
  same_funder <- FU[, list(k = sum(!is.na(n)), m = sum(n, na.rm = TRUE)), by = .r]
  any_f <- FU[, list(a = any(funder %in% fy$funder)), by = .r]
  gp <- fr$grantee_prior
  own <- FU[!is.na(n), list(own = .N), by = .r]
  # P1b: address anchors
  KK <- data.table(.r = rep(P$.r, lengths(Gq$keys[gi])), ein = rep(P$ein_d, lengths(Gq$keys[gi])),
                   gid = rep(P$grant_id, lengths(Gq$keys[gi])), akey = unlist(Gq$keys[gi], use.names = FALSE))
  ay <- fr$addr_yes
  KK[ay, on = c(akey = "key", "ein"), n := i.n_ids]
  anch <- KK[, list(a = sum(n, na.rm = TRUE)), by = .r]
  ak <- ay[, list(n_eins = uniqueN(ein)), by = key]
  KK[ak, on = c(akey = "key"), ne := i.n_eins]
  q_anch <- KK[, list(ne = max(fifelse(is.na(ne), 0L, ne))), by = gid]
  g <- function(tab, col, fill = 0) { v <- rep(fill, n); v[match(tab$.r, P$.r)] <- tab[[col]]; v }
  # P2: purpose vs the candidate's own text
  ot <- ctx$orgtext; io <- match(P$ein_d, ot$ein)
  ptxt <- Gq$purpose_text[gi]; doc <- ot$all_text[io]
  cov <- .pfp_pairmap(ptxt, ifelse(is.na(doc), "", doc), function(a, b) pf_purpose_coverage(a, b, ctx$text_idf))
  # NTEE: candidate vs funders
  b <- ctx$bmf; cand_ntee <- substr(b$ntee_code_clean[match(P$ein_d, b$ein)], 1, 1)
  FU[, fntee := substr(b$ntee_code_clean[match(funder, b$ein)], 1, 1)]
  FU[, cn := cand_ntee[match(.r, P$.r)]]
  nt <- FU[, list(eq = any(.pfp_nz(fntee) & .pfp_nz(cn) & fntee == cn), fh = any(.pfp_nz(fntee))), by = .r]
  # P3: amount vs the candidate's size
  rev <- b$revenue_amount[match(P$ein_d, b$ein)]
  ma <- Gq$mean_amt[gi]
  # P4: the funder's own address (BMF) vs the grant address and the candidate's address
  FU[, fzip := substr(.pfp_digits(b$org_addr_zip[match(funder, b$ein)]), 1, 5)]
  FU[, fst := .pfp_clean(sub(",.*$", "", b$org_addr_full[match(funder, b$ein)]))]
  FU[, czip := substr(.pfp_digits(b$org_addr_zip[match(ein, b$ein)]), 1, 5)]
  FU[, cst := .pfp_clean(sub(",.*$", "", b$org_addr_full[match(ein, b$ein)]))]
  FU[, xzip := P$zip5_x[match(.r, P$.r)]]
  FU[, xst := .pfp_clean(P$street_x[match(.r, P$.r)])]
  fa <- FU[, list(grant_at_funder_zip = any(nzchar(fzip) & fzip == xzip),
                  grant_at_funder_street = any(nzchar(fst) & nchar(fst) >= 6 & fst == xst & fzip == xzip),
                  cand_at_funder_street = any(nzchar(fst) & nchar(fst) >= 6 & fst == cst & fzip == czip),
                  funder_linked = any(paste(funder, ein) %in% paste(ctx$affil$a, ctx$affil$b))), by = .r]
  # P5: arms and siblings
  armx <- .pfp_strmap(P$name_raw_x, pf_is_arm); army <- .pfp_strmap(P$name_raw_y, pf_is_arm)
  corex <- .pfp_strmap(P$name_raw_x, pf_arm_core); corey <- .pfp_strmap(P$name_raw_y, pf_arm_core)
  W <- data.table(.r = P$.r, gid = P$grant_id, ein = P$ein_d, core = corey, arm = army)
  W[, q_core_n := uniqueN(ein), by = c("gid", "core")]
  W[, q_core_arm_mix := uniqueN(arm) > 1, by = c("gid", "core")]
  sibre <- pf_sibling_words()
  tx <- .pfp_tok_long(.pfp_clean(P$name_raw_x), P$.r); ty <- .pfp_tok_long(.pfp_clean(P$name_raw_y), P$.r)
  ty[tx, on = c("r", "tok"), inx := TRUE]
  added <- ty[is.na(inx), list(add = paste(tok, collapse = " ")), by = r]
  sib <- logical(n); sib[match(added$r, P$.r)] <- grepl(sibre, paste0(" ", added$add, " "))
  # P6: dyads and Schedule A/R links among the identity's candidates
  CE <- unique(data.table(gid = P$grant_id, ein = P$ein_d))
  dy <- ctx$dyads
  L <- merge(CE, dy, by.x = "ein", by.y = "ein_a", allow.cartesian = TRUE)
  L <- L[paste(gid, ein_b) %in% paste(CE$gid, CE$ein)]
  L2 <- merge(CE, dy, by.x = "ein", by.y = "ein_b", allow.cartesian = TRUE)
  L2 <- L2[paste(gid, ein_a) %in% paste(CE$gid, CE$ein)]
  DY <- rbind(L[, list(gid, ein, dyad_class)], L2[, list(gid, ein, dyad_class)])
  dyq <- DY[, list(any = TRUE, subst = any(dyad_class == "substitutable")), by = c("gid", "ein")]
  AF <- merge(CE, ctx$affil, by.x = "ein", by.y = "a", allow.cartesian = TRUE)
  AF <- AF[paste(gid, b) %in% paste(CE$gid, CE$ein)][, list(n = uniqueN(b)), by = c("gid", "ein")]
  k1 <- paste(P$grant_id, P$ein_d)
  data.table(
    fr_same_funder_yes = .pfp_l1p(g(same_funder, "m")),
    fr_same_funder_any = .pfp_b(g(same_funder, "k") > 0),
    fr_funder_has_yes = .pfp_b(g(any_f, "a", FALSE)),
    fr_grantee_prior = .pfp_l1p(pmax(0, .pfp_num0(gp$n_funders[match(P$ein_d, gp$ein)]) - g(own, "own"))),
    fr_addr_anchor = .pfp_l1p(g(anch, "a")),
    q_addr_anchor_eins = .pfp_num0(q_anch$ne[match(P$grant_id, q_anch$gid)]),
    pur_cov = .pfp_num0(cov), pur_cov_missing = .pfp_b(is.na(cov)),
    txt_found = .pfp_b(!is.na(io)), txt_has_mission = .pfp_b(ot$has_mission[io]),
    txt_has_program = .pfp_b(ot$has_program[io]), txt_n_programs = .pfp_l1p(ot$n_programs[io]),
    txt_len = .pfp_l1p(nchar(paste(ot$mission[io], ot$prog_all[io]))),
    ntee_funder_eq = .pfp_b(g(nt, "eq", FALSE)), ntee_funder_missing = .pfp_b(!g(nt, "fh", FALSE)),
    amt_vs_rev = suppressWarnings(fifelse(!is.na(rev) & rev > 0 & !is.na(ma), log1p(pmax(ma, 0)) - log1p(rev), 0)),
    amt_gt_rev = .pfp_b(!is.na(rev) & rev > 0 & !is.na(ma) & ma > rev),
    amt_vs_rev_missing = .pfp_b(is.na(rev) | rev <= 0 | is.na(ma)),
    fd_grant_at_funder_zip = .pfp_b(g(fa, "grant_at_funder_zip", FALSE)),
    fd_grant_at_funder_street = .pfp_b(g(fa, "grant_at_funder_street", FALSE)),
    fd_cand_at_funder_street = .pfp_b(g(fa, "cand_at_funder_street", FALSE)),
    fd_funder_linked = .pfp_b(g(fa, "funder_linked", FALSE)),
    arm_state = .pfp_tri(armx, army),
    arm_core_eq = .pfp_b(nzchar(corex) & corex == corey),
    q_core_twin = .pfp_b(W$q_core_n > 1),
    q_core_arm_mix = .pfp_b(W$q_core_arm_mix),
    sib_added = .pfp_b(sib),
    dy_in_q = .pfp_b(!is.na(match(k1, paste(dyq$gid, dyq$ein)))),
    dy_subst_in_q = .pfp_b(dyq$subst[match(k1, paste(dyq$gid, dyq$ein))]),
    af_link_in_q = .pfp_l1p(AF$n[match(k1, paste(AF$gid, AF$ein))]))
}

# V. Vetoes as features.
.pfp_f_veto <- function(P, ctx) {
  has <- function(col, id) .pfp_b(grepl(paste0("(^|;)", id, "(;|$)"), ifelse(is.na(P[[col]]), "", P[[col]])))
  num <- .pfp_cache(ctx, "numbers", .pfp_f_numbers(P, ctx))
  lf <- .pfp_nz(P$name_form_x) & .pfp_nz(P$name_form_y) & P$name_form_x != P$name_form_y
  data.table(
    veto_number = has("veto_reason", "number_conflict"), veto_ordinal = has("veto_reason", "ordinal_conflict"),
    veto_direction = has("veto_reason", "direction_conflict"), veto_forprofit = has("veto_reason", "forprofit_form"),
    veto_legal_form = .pfp_b(lf),
    veto_affiliate = has("veto_soft_reason", "affiliate_suffix"), veto_government = has("veto_soft_reason", "government_entity"),
    veto_roman = .pfp_b(num$roman_state == "conflict"),
    veto_number_joined = .pfp_b(num$num_state == "conflict" & num$num_joined_eq == 1L))
}

# Truncation features (08-round3/truncation.R), on the shortlist.
.pfp_tr_toks <- function(s) strsplit(trimws(gsub("\\s+", " ", gsub("[^A-Z0-9 ]", " ", toupper(s)))), " ", fixed = TRUE)
.pfp_trunc_features <- function(cand, cut_min = 30L, cut_max = 40L) {
  d <- cand[, list(grant_id, ein_d, name_x, name_y)]
  nx <- nchar(d$name_x)
  tx <- .pfp_tr_toks(d$name_x); ty <- .pfp_tr_toks(d$name_y)
  tail <- vapply(tx, function(t) if (length(t)) t[length(t)] else "", "")
  head_toks <- lapply(tx, function(t) if (length(t) > 1) t[-length(t)] else character())
  pre  <- mapply(function(a, ys) nchar(a) >= 3 && !(a %in% ys) && any(startsWith(ys, a) & nchar(ys) > nchar(a) & ys != paste0(a, "S") & ys != paste0(a, "ES")), tail, ty)
  miss <- mapply(function(a, ys) nchar(a) >= 2 && !(a %in% ys) && !any(startsWith(ys, a)), tail, ty)
  hcov <- mapply(function(h, ys) if (length(h)) mean(h %in% ys) else 1, head_toks, ty)
  cut <- nx >= cut_min & nx <= cut_max
  d[, `:=`(tr_x_cut_len = as.integer(cut),
           tr_tail_prefix = as.integer(pre),
           tr_tail_missing = as.integer(miss),
           tr_head_cov = as.numeric(hcov),
           tr_extends = as.integer(cut & pre & hcov >= 0.75))]
  d[, tr_q_any_extends := as.integer(any(tr_extends == 1L)), by = grant_id]
  d[, tr_drops_while_other_extends := as.integer(tr_q_any_extends == 1L & tr_extends == 0L & tr_tail_missing == 1L)]
  d[, list(grant_id, ein_d, tr_x_cut_len, tr_tail_prefix, tr_tail_missing, tr_head_cov, tr_extends,
           tr_q_any_extends, tr_drops_while_other_extends)]
}

.pfp_FAMILIES <- list(A = .pfp_f_names, B = .pfp_f_keywords, C = .pfp_f_numbers, D = .pfp_f_distances,
                      E = .pfp_f_form, F = .pfp_f_provenance, G = .pfp_f_address, H = .pfp_f_place,
                      I = .pfp_f_rarity, J = .pfp_f_competition, K = .pfp_f_bmf, Q = .pfp_f_grant,
                      P = .pfp_f_pfmatch, V = .pfp_f_veto)

# All pair features (lab build.R lines 36-58 and 116-122), plus the shortlist
# flag: top 30 by rule score, or cmp_name >= 0.5, or the cascade's pick.
.pfp_build <- function(P, ctx, rule_pick, verbose = FALSE) {
  out <- P[, list(.r, grant_id, ein, ein_d, .y, score)]
  for (fam in names(.pfp_FAMILIES)) {
    t0 <- proc.time()[["elapsed"]]
    d <- .pfp_FAMILIES[[fam]](P, ctx)
    stopifnot(nrow(d) == nrow(P))
    dup <- intersect(names(d), names(out))
    if (length(dup)) stop("duplicate feature names: ", paste(dup, collapse = ", "))
    for (nm in names(d)) if (anyNA(d[[nm]])) stop("NA in promote feature ", nm, call. = FALSE)
    out <- cbind(out, d)
    if (verbose) message(sprintf("  family %s: %d features, %.1fs", fam, ncol(d), proc.time()[["elapsed"]] - t0))
  }
  out[, cmp_name := .pfp_num0(P$name_key)]
  out[, `:=`(name_x = P$name_raw_x, name_y = P$name_raw_y)]
  rp <- .pfp_digits(rule_pick[match(out$grant_id, names(rule_pick))])
  out[, rule_pick := as.integer(nzchar(rp) & ein_d == rp)]
  setorder(out, grant_id, -score, -cmp_name, ein_d)
  out[, rank_in_group := rowid(grant_id)]
  out[, in_shortlist := rank_in_group <= 30L | cmp_name >= 0.5 | rule_pick == 1L]
  out
}

# One-hot design matrix against the head's column list: "feature" columns are
# taken as numbers, "feature.level" columns as indicators of that level (the
# lab's design() over the training levels).
.pfp_design <- function(d, cols) {
  X <- matrix(NA_real_, nrow(d), length(cols), dimnames = list(NULL, cols))
  for (j in seq_along(cols)) {
    cn <- cols[j]
    if (!is.null(d[[cn]])) { X[, j] <- as.numeric(d[[cn]]); next }
    f <- sub("[.].*$", "", cn); lv <- substring(cn, nchar(f) + 2L)
    v <- d[[f]]
    if (is.null(v)) stop("promote head column ", cn, " has no feature", call. = FALSE)
    X[, j] <- as.numeric(as.character(v) == lv)
  }
  X
}
