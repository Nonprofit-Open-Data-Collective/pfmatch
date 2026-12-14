# pf_promote_context() / pf_promote_maybe(): the model lab's promote head
# (data-dev/model-lab/08-round3), on a small synthetic match.

skip_if_not_installed("xgboost")
skip_if_not_installed("stringdist")

# Four identities: G1 and G2 MAYBE, G2 a person care of a university; G3 YES;
# G4 NO. Two candidates each.
pm_fixture <- function() {
  ids <- rep(c("G1", "G2", "G3", "G4"), each = 2)
  ein <- c("100000001", "100000002", "200000001", "200000002",
           "300000001", "300000002", "400000001", "400000002")
  qx <- c(G1 = "LAKE ARTS CENTER", G2 = "JOHN SMITH C/O OHIO STATE UNIVERSITY",
          G3 = "RIVER VALLEY FOOD BANK", G4 = "HOPE HOUSE")
  ny <- c("LAKE ARTS CENTER INC", "LAKE ARTS CENTER FOUNDATION",
          "OHIO STATE UNIVERSITY FOUNDATION", "OHIO STATE UNIVERSITY ALUMNI ASSN",
          "RIVER VALLEY FOOD BANK", "RIVER VALLEY FOOD BANK FOUNDATION",
          "HOPE HOUSE OF TOLEDO", "HOPE HOUSE MINISTRIES")
  key <- function(s) trimws(gsub("\\b(INC|THE)\\b", "", s))
  n <- length(ids)
  pairs <- data.frame(
    .x = rep(1:4, each = 2), .y = 1:8, .id = ids, .ein = ein,
    name_key = c(0.95, 0.8, 0.6, 0.55, 1, 0.8, 0.7, 0.65),
    name_raw_x = qx[ids], name_raw_y = ny, name_x = qx[ids], name_y = ny,
    dba_x = NA_character_, name_key_x = key(qx[ids]), name_key_y = key(ny),
    name_form_x = NA_character_, name_form_y = c("INC", NA, NA, "ASSN", NA, NA, NA, NA),
    name_nums_x = NA_character_, name_nums_y = NA_character_,
    name_ord_x = NA_character_, name_ord_y = NA_character_,
    name_dir_x = NA_character_, name_dir_y = NA_character_,
    name_gen_rank_x = NA_character_, name_gen_rank_y = NA_character_,
    name_ver_x = "MAIN", name_ver_y = "MAIN",
    street_norm_x = "12 MAIN ST", street_norm_y = c("12 MAIN ST", "40 OAK AVE", "1 UNIVERSITY DR", "2 UNIVERSITY DR",
                                                     "5 RIVER RD", "5 RIVER RD", "9 ELM ST", "77 PINE ST"),
    street_unit_id_x = NA_character_, street_unit_id_y = NA_character_,
    unit_x = NA_character_, unit_y = NA_character_,
    street_x = "12 MAIN ST", city_x = "TOLEDO", city_y = "TOLEDO",
    state_x = "OH", state_y = "OH", zip5_x = "43604", zip5_y = "43604",
    geo_zip5 = 1, geo_zip3 = 1, geo_zip9 = 0, geo_state = 1,
    addr_shared = 1, addr_units = 0, addr_unit_coverage = 0, addr_top_name_share = 1,
    addr_class = "single",
    score = c(0.92, 0.80, 0.70, 0.65, 0.97, 0.80, 0.50, 0.45),
    veto = FALSE, veto_reason = NA_character_, veto_soft = FALSE, veto_soft_reason = NA_character_,
    stringsAsFactors = FALSE, row.names = NULL)
  res <- data.frame(.id = c("G1", "G2", "G3", "G4"),
                    tier = c("MAYBE", "MAYBE", "YES", "NO"),
                    overall_ein = c("100000002", "200000001", "300000001", "400000001"),
                    overall_name_y = ny[c(2, 3, 5, 7)], overall_score = c(0.80, 0.70, 0.97, 0.50),
                    overall_name_sim = c(0.8, 0.6, 1, 0.7), stringsAsFactors = FALSE)
  attr(res, "pairs") <- pairs
  grants <- data.frame(grant_id = c("G1", "G2", "G3", "G4"), recipient_id = c("G1", "G2", "G3", "G4"),
                       recip_name = qx, recip_street = "12 MAIN ST", recip_zip5 = "43604",
                       EIN2 = "EIN-31-1111111", ORG_EIN = "31-1111111", TAX_YEAR = "2021",
                       PF_15_G_PAID_PURPOSE = c("ARTS EDUCATION", "SCHOLARSHIP", "HUNGER RELIEF", "GENERAL"),
                       PF_15_G_PAID_AMT = "5000", PF_15_G_PAID_RELATIONSHIP = "NONE",
                       recipient_type = "public_charity", looks_personal = FALSE, flag_individual = FALSE,
                       flag_government = FALSE, is_foreign = FALSE, name_truncated = FALSE, in_scope = TRUE,
                       stringsAsFactors = FALSE)
  m <- structure(list(result = res, grants = grants), class = "pf_match")
  ref <- list(
    reference = data.frame(.ein = ein, name = ny, dba = NA_character_, name_key = key(ny),
                           city = "TOLEDO", state = "OH", zip5 = "43604",
                           street_key = c("12 MAIN", "40 OAK", "1 UNIVERSITY", "2 UNIVERSITY",
                                          "5 RIVER", "5 RIVER", "9 ELM", "77 PINE"),
                           street_num = NA_character_, is_po_box = FALSE, is_mail_only = FALSE,
                           name_placeholder = FALSE, stringsAsFactors = FALSE),
    token_idf = c(LAKE = 6, ARTS = 5, CENTER = 2, FOUNDATION = 1.5, OHIO = 4, STATE = 2,
                  UNIVERSITY = 2, RIVER = 4, VALLEY = 4, FOOD = 3, BANK = 3, HOPE = 5, HOUSE = 3),
    name_freq = stats::setNames(rep(1L, 8), key(ny)))
  bmf <- data.frame(ein = c(ein, "311111111"), org_name_raw = c(ny, "FUNDER"), dba_name_raw = NA,
                    in_care_of_name_raw = NA, subsection_code = 3L, ruling_date = "199001",
                    group_exemption_number = 0L, affiliation_code = 3L, foundation_code = c(rep(15L, 8), 4L),
                    ntee_code_clean = "A20", revenue_amount = 1e5, asset_amount = 2e5,
                    filing_requirement_code = 1L, first_year_in_bmf = 2000L, last_year_in_bmf = 2024L,
                    org_addr_state = "OH", org_addr_zip = "43604", org_addr_full = "9 FUNDER WAY, TOLEDO",
                    stringsAsFactors = FALSE)
  list(m = m, ref = ref, bmf = bmf)
}

pm_context <- function(fx) pf_promote_context(fx$m, fx$ref, fx$bmf, verbose = FALSE)

test_that("the head loads with its column list and thresholds", {
  hd <- pfmatch:::.pfp_head()
  expect_s3_class(hd$booster, "xgb.Booster")
  expect_length(hd$cols, 364L)
  expect_true(hd$tk > 0 && hd$tk < hd$t95 && hd$t95 < 1)
  p <- stats::predict(hd$booster, xgboost::xgb.DMatrix(matrix(0, 1, length(hd$cols))))
  expect_true(p > 0 && p < 1)
})

test_that("the built features cover every column of the head", {
  fx <- pm_fixture()
  S <- pfmatch:::.pf_promote_score(fx$m, pm_context(fx))
  cols <- pfmatch:::.pfp_head()$cols
  X <- pfmatch:::.pfp_design(S, cols)
  expect_identical(colnames(X), cols)
  expect_false(anyNA(X))
  expect_true(all(S$p > 0 & S$p < 1))
  expect_setequal(unique(S$grant_id), c("G1", "G2", "G3", "G4"))
})

test_that("the design matrix one-hots factor levels and passes numbers through", {
  d <- data.table::data.table(kw_the = factor(c("both", "neither")), tok_n_x = c(2, 3))
  X <- pfmatch:::.pfp_design(d, c("tok_n_x", "kw_the.both", "kw_the.x_only"))
  expect_equal(unname(X[, 1]), c(2, 3))
  expect_equal(unname(X[, 2]), c(1, 0))
  expect_equal(unname(X[, 3]), c(0, 0))
})

test_that("the person care-of guard blocks a promotion", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  out <- pf_promote_maybe(fx$m, ctx, mode = "free", threshold = 0)$result
  expect_equal(out$promote_reason[out$.id == "G2"], "guard:person_care_of_edu")
  expect_equal(as.character(out$tier[out$.id == "G2"]), "MAYBE")
  expect_equal(as.character(out$tier[out$.id == "G1"]), "YES")
})

test_that("keep_pick never changes the pick", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  out <- pf_promote_maybe(fx$m, ctx, mode = "keep_pick", threshold = 0)$result
  expect_equal(out$overall_ein, fx$m$result$overall_ein)
  expect_true(all(is.na(out$promote_from_ein)))
  g1 <- out[out$.id == "G1", ]
  expect_true(g1$promote_reason %in% c("keep_pick", "top_not_pick"))
  expect_equal(as.character(g1$tier), if (g1$promote_reason == "keep_pick") "YES" else "MAYBE")
  # nothing clears an impossible threshold
  none <- pf_promote_maybe(fx$m, ctx, mode = "keep_pick", threshold = 1.1)$result
  expect_equal(as.character(none$tier), c("MAYBE", "MAYBE", "YES", "NO"))
  expect_true(all(none$promote_reason[1:2] %in% c("below_threshold", "guard:person_care_of_edu")))
})

test_that("free mode re-picks to the head's top and records the old pick", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  S <- pfmatch:::.pf_promote_score(fx$m, ctx)
  top1 <- S$ein[S$grant_id == "G1"][1]
  out <- pf_promote_maybe(fx$m, ctx, mode = "free", threshold = 0)$result
  g1 <- out[out$.id == "G1", ]
  expect_equal(g1$overall_ein, top1)
  expect_equal(g1$promote_p, max(S$p[S$grant_id == "G1"]))
  if (top1 != "100000002") {
    expect_equal(g1$promote_reason, "free:repick")
    expect_equal(g1$promote_from_ein, "100000002")
  } else expect_equal(g1$promote_reason, "free")
})

test_that("YES and NO identities are never touched", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  for (md in c("keep_pick", "free")) {
    out <- pf_promote_maybe(fx$m, ctx, mode = md, threshold = 0)$result
    fixed <- out$.id %in% c("G3", "G4")
    expect_equal(as.character(out$tier[fixed]), c("YES", "NO"))
    expect_equal(out$overall_ein[fixed], fx$m$result$overall_ein[fixed])
    expect_true(all(is.na(out$promote_p[fixed])))
    expect_true(all(is.na(out$promote_reason[fixed])))
  }
})

test_that("the default frame reads the run's own YES picks", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  expect_equal(ctx$frame$addr_yes$ein, "300000001")
  expect_equal(ctx$frame$funder_yes$funder, "311111111")
})

test_that("a context built for another match is refused", {
  fx <- pm_fixture(); ctx <- pm_context(fx)
  m2 <- fx$m
  pr <- attr(m2$result, "pairs"); attr(m2$result, "pairs") <- pr[-1, ]
  expect_error(pf_promote_maybe(m2, ctx), "different match")
})
