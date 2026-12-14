# pf_refine_config() and the refinements inside pf_run_batches():
# pf_rerank_maybe() then pf_promote_maybe(), per batch.

skip_if_not_installed("xgboost")
skip_if_not_installed("stringdist")

# test-promote.R's fixture, with the result columns pf_status() reads.
# G1 and G2 MAYBE (G2 a person care of a university), G3 YES, G4 NO.
rf_fixture <- function() {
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
                    overall_name_sim = c(0.8, 0.6, 1, 0.7), overall_margin = 0.1, n_close = 1L,
                    stringsAsFactors = FALSE)
  attr(res, "pairs") <- pairs
  grants <- data.frame(grant_id = c("G1", "G2", "G3", "G4"), recipient_id = c("G1", "G2", "G3", "G4"),
                       recip_name = qx, recip_street = "12 MAIN ST", recip_zip5 = "43604",
                       EIN2 = "EIN-31-1111111", ORG_EIN = "31-1111111", TAX_YEAR = "2021",
                       PF_15_G_PAID_PURPOSE = c("ARTS EDUCATION", "SCHOLARSHIP", "HUNGER RELIEF", "GENERAL"),
                       PF_15_G_PAID_AMT = "5000", PF_15_G_PAID_RELATIONSHIP = "NONE",
                       recipient_type = "public_charity", looks_personal = FALSE, flag_individual = FALSE,
                       flag_government = FALSE, is_foreign = FALSE, name_truncated = FALSE, in_scope = TRUE,
                       recip_name_alt = NA_character_, recip_city = "TOLEDO", recip_state_raw = "OH",
                       recipient_type_detail = NA_character_, oos_reason = NA_character_,
                       stringsAsFactors = FALSE, row.names = NULL)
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
  # A prior run, grant-level: P1 cleared YES to 100000001 at G1's address, so
  # 100000001 is anchored there; G1's own earlier YES must not count.
  frame <- data.frame(grant_id = c("p1", "p2", "g1"), recipient_uid = c("1", "1", "9"),
                      recipient_id = c("P1", "P1", "G1"), status = "YES",
                      ein = c("100000001", "100000001", "100000002"),
                      EIN2 = c("31-1111111", "31-2222222", "31-1111111"),
                      recip_street = "12 MAIN ST", recip_zip5 = "43604", stringsAsFactors = FALSE)
  orgtext <- data.frame(ein = c("100000001", "300000001"), all_text = c("ARTS EDUCATION CENTER", "FOOD BANK"),
                        mission = c("ARTS", "FOOD"), prog_all = c("ARTS", "FOOD"), has_mission = TRUE,
                        has_program = TRUE, n_programs = 1, stringsAsFactors = FALSE)
  list(m = m, ref = ref, bmf = bmf, frame = frame, orgtext = orgtext)
}

rf_config <- function(fx, ...) suppressMessages(
  pf_refine_config(frame = fx$frame, bmf = fx$bmf, orgtext = fx$orgtext, verbose = FALSE, ...))

# pf_run_batches() over the fixture, with the cascade itself stubbed out: the
# driver, not the cascade, is under test.
rf_run <- function(fx, dir, refine = NULL, resume = TRUE) {
  testthat::local_mocked_bindings(pf_match_grants = function(grants, ...) fx$m,
                                  .package = "pfmatch")
  pf_run_batches(fx$m$grants, fx$ref, dir = dir, batch_size = 100L,
                 passes = pf_staged_passes("lean"), recover = FALSE, self_guard = FALSE,
                 check_reference = "ignore", verbose = FALSE, resume = resume,
                 refine = refine, grant_rows = if (is.null(refine)) NULL else fx$m$grants)
}

## pf_refine_config() --------------------------------------------------------

test_that("the constructor validates its arguments", {
  fx <- rf_fixture()
  expect_error(pf_refine_config(promote = "free", verbose = FALSE), "needs `bmf`")
  expect_error(pf_refine_config(rerank = NA, verbose = FALSE), "TRUE or FALSE")
  expect_error(pf_refine_config(promote = "yes", verbose = FALSE))
  expect_error(pf_refine_config(rerank = TRUE, rerank_edits = "E9", verbose = FALSE))
  expect_error(pf_refine_config(promote = "free", bmf = fx$bmf, promote_threshold = "high",
                                verbose = FALSE), "one number")
  # a status frame without the street cannot give anchors
  expect_error(pf_refine_config(rerank = TRUE, frame = data.frame(status = "YES", ein = "1"),
                                orgtext = fx$orgtext, verbose = FALSE), "recip_street")
  expect_error(pf_refine_config(promote = "free", bmf = fx$bmf[, 1:3], verbose = FALSE), "lacks")
})

test_that("E1 without a frame or org text is dropped with a message", {
  fx <- rf_fixture()
  expect_message(cfg <- pf_refine_config(rerank = TRUE, orgtext = fx$orgtext), "E1 skipped")
  expect_false(cfg$e1)
  expect_equal(cfg$rerank_edits, "E2")
  expect_message(cfg <- pf_refine_config(rerank = TRUE, frame = fx$frame), "E1 skipped")
  cfg <- rf_config(fx, rerank = TRUE)
  expect_true(cfg$e1)
  expect_equal(cfg$rerank_edits, c("E1", "E2"))
  expect_s3_class(cfg, "pf_refine_config")
  expect_output(print(cfg), "rerank: E1\\+E2")
})

## the prepared inputs give what pf_promote_context() computes itself ---------

test_that("a prepared frame gives the same lookups as the raw one", {
  fx <- rf_fixture()
  gc <- pfmatch:::.pfp_grant_ctx(fx$m$grants, c("G1", "G2", "G3", "G4"))
  ids <- c("G1", "G2")
  # grant-level frame
  raw <- pfmatch:::.pfp_frame_tabs(fx$m, fx$frame, gc, ids)
  pre <- pfmatch:::.pfp_frame_tabs(fx$m, pfmatch:::.pfp_frame_prep(fx$frame), gc, ids)
  expect_equal(pre, raw)
  # G1's own YES is left out, P1's is kept
  expect_equal(raw$addr_yes$ein, "100000001")
  # identity-level status + grant rows
  st <- data.frame(grant_id = c("P1", "G1"), recipient_uid = c("1", "9"), status = "YES",
                   ein = c("100000001", "100000002"), stringsAsFactors = FALSE)
  fr2 <- list(status = st, grants = fx$frame)
  raw2 <- pfmatch:::.pfp_frame_tabs(fx$m, fr2, gc, ids)
  pre2 <- pfmatch:::.pfp_frame_tabs(fx$m, pfmatch:::.pfp_frame_prep(fr2), gc, ids)
  expect_equal(pre2, raw2)
  expect_equal(pfmatch:::.pfp_frame_anchors(pfmatch:::.pfp_frame_prep(fr2), ids),
               data.frame(key = "12MAINST|43604", ein = "100000001"))
})

test_that("a prepared BMF and org text give the same context", {
  fx <- rf_fixture()
  cfg <- rf_config(fx, promote = "free")
  a <- pf_promote_context(fx$m, fx$ref, fx$bmf, orgtext = fx$orgtext, frame = fx$frame, verbose = FALSE)
  b <- pf_promote_context(fx$m, fx$ref, cfg$bmf, orgtext = cfg$orgtext, frame = cfg$frame, verbose = FALSE)
  expect_equal(b, a)
})

## the run stamp ---------------------------------------------------------------

stamp <- function(...) pfmatch:::.pf_run_stamp(list(reference = data.frame(a = 1:3)),
                                               pf_staged_passes("lean"), npmatch::np_config(),
                                               "hier", TRUE, TRUE, NULL, pf_dyad_config(), ...)

test_that("without refine the stamp is what it was before refine existed", {
  s0 <- pfmatch:::.pf_run_stamp(list(reference = data.frame(a = 1:3)), pf_staged_passes("lean"),
                                npmatch::np_config(), "hier", TRUE, TRUE, NULL, pf_dyad_config())
  expect_identical(stamp(refine = NULL, grant_rows = data.frame(x = 1)), s0)
  expect_identical(names(s0), c("ref_rows", "ref_cols", "normalizer", "passes", "config",
                                "method", "recover", "self_guard", "dyads", "dyad_config"))
})

test_that("refine settings change the stamp", {
  fx <- rf_fixture()
  a <- stamp(refine = rf_config(fx, promote = "free"))
  expect_false(is.null(a$refine))
  expect_false(identical(a, stamp(refine = rf_config(fx, promote = "keep_pick"))))
  expect_false(identical(a, stamp(refine = rf_config(fx, promote = "free", promote_threshold = 0.5))))
  expect_false(identical(a, stamp(refine = rf_config(fx, promote = "free", rerank = TRUE))))
  expect_false(identical(a, stamp(refine = rf_config(fx, promote = "free"), grant_rows = fx$m$grants)))
  expect_identical(a, stamp(refine = rf_config(fx, promote = "free")))
})

## in the batch loop -------------------------------------------------------------

test_that("refine touches only MAYBE rows and adds its columns", {
  fx <- rf_fixture()
  d0 <- withr::local_tempdir(); d1 <- withr::local_tempdir()
  s0 <- rf_run(fx, d0)
  expect_false(any(c("rerank", "promote_p") %in% names(s0)))
  s1 <- rf_run(fx, d1, refine = rf_config(fx, rerank = TRUE, promote = "free",
                                          promote_threshold = 0))
  expect_true(all(c("rerank", "rerank_from_ein", "promote_p", "promote_reason",
                    "promote_from_ein") %in% names(s1)))
  keep <- s0$status != "MAYBE"
  for (v in names(s0)) expect_identical(s1[[v]][keep], s0[[v]][keep], info = v)
  # E1: G1's alt 100000001 is anchored at its address by P1 and files text
  g1 <- s1[s1$grant_id == "G1", ]
  expect_equal(g1$rerank, "E1:anchor_orgtext")
  expect_equal(g1$rerank_from_ein, "100000002")
  # promoted at threshold 0, unless the head re-picked; G2 is guarded
  expect_equal(as.character(g1$status), "YES")
  g2 <- s1[s1$grant_id == "G2", ]
  expect_equal(as.character(g2$status), "MAYBE")
  expect_equal(g2$promote_reason, "guard:person_care_of_edu")
  expect_true(all(is.na(s1$promote_reason[s1$grant_id %in% c("G3", "G4")])))
  # the same refinements applied outside the loop agree
  m <- pf_rerank_maybe(fx$m, anchors = data.frame(key = "12MAINST|43604", ein = "100000001"),
                       orgtext_eins = fx$orgtext$ein)
  expect_equal(m$result$overall_ein[1], "100000001")
})

test_that("resume refuses a checkpoint written with other refinements", {
  fx <- rf_fixture()
  d <- withr::local_tempdir()
  cfg <- rf_config(fx, promote = "free", promote_threshold = 0)
  s1 <- rf_run(fx, d, refine = cfg)
  # the same settings resume from disk
  expect_identical(rf_run(fx, d, refine = rf_config(fx, promote = "free", promote_threshold = 0))$grant_id,
                   s1$grant_id)
  expect_error(rf_run(fx, d, refine = rf_config(fx, promote = "keep_pick")),
               "differs in: refine")
  expect_error(rf_run(fx, d, refine = NULL), "differs in: refine")
  # and a run without refine refuses nothing it wrote itself
  d0 <- withr::local_tempdir()
  rf_run(fx, d0)
  expect_error(rf_run(fx, d0, refine = cfg), "differs in: refine")
  expect_silent(rf_run(fx, d0))
})
