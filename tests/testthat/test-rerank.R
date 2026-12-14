# pf_rerank_maybe(): the model lab's re-rank edits E1 / E2 / E4
# (data-dev/model-lab/04-rules, REPORT section 7).

# One MAYBE identity per rule, plus a YES that must never move.
rr_match <- function() {
  res <- data.frame(
    .id = c("G1", "G2", "G3", "G4", "G5"),
    tier = c("MAYBE", "MAYBE", "MAYBE", "MAYBE", "YES"),
    overall_ein = c("100000001", "200000001", "300000001", "400000001", "500000001"),
    overall_name_y = c("LAKE ARTS CENTER", "HOPE HOUSE", "VISTA CENTER FOUNDATION",
                       "RIVER HIGH SCHOOL BOOSTERS", "RIVER HIGH SCHOOL BOOSTERS"),
    overall_score = c(0.80, 0.80, 0.80, 0.80, 0.95),
    overall_name_sim = c(0.9, 0.9, 0.9, 0.9, 0.9),
    tier_reason = NA_character_,
    stringsAsFactors = FALSE)
  attr(res, "pairs") <- data.frame(
    .id = c("G1", "G1", "G2", "G2", "G3", "G3", "G4", "G4", "G5", "G5", "G6"),
    .ein = c("100000001", "100000002", "200000001", "200000002",
             "300000001", "300000002", "400000001", "400000002",
             "500000001", "500000002", "600000001"),
    name_y = c("LAKE ARTS CENTER", "LAKE ARTS CENTER INC",
               "HOPE HOUSE", "HOPE HOUSE INC",
               "VISTA CENTER FOUNDATION", "VISTA CENTER FOR THE BLIND",
               "RIVER HIGH SCHOOL BOOSTERS", "RIVER HIGH SCHOOL ALUMNI ASSN",
               "RIVER HIGH SCHOOL BOOSTERS", "RIVER HIGH SCHOOL", "X"),
    score = c(0.80, 0.60, 0.80, 0.70, 0.80, 0.75, 0.80, 0.78, 0.95, 0.70, 0.9),
    name_key = 0.9,
    street_y = c("12 MAIN ST", "12 MAIN ST", # G1: alt is the anchored one
                 "50 ELM ST", "12 ELM ST",   # G2: pick's number conflicts
                 "PINE ST", "12 PINE ST",    # G3: pick adds FOUNDATION, alt agrees
                 "12 RIVER RD", "12 RIVER RD",
                 "12 RIVER RD", "12 RIVER RD", "1 A ST"),
    veto = FALSE,
    stringsAsFactors = FALSE)
  grants <- data.frame(
    grant_id = c("G1", "G2", "G3", "G4", "G5", "G6", "G7"),
    recip_name = c("LAKE ARTS CENTER", "HOPE HOUSE", "VISTA CENTER",
                   "RIVER HIGH SCHOOL", "RIVER HIGH SCHOOL", "X", "LAKE ARTS"),
    recip_street = c("12 MAIN ST", "12 ELM ST", "12 PINE ST", "12 RIVER RD",
                     "12 RIVER RD", "1 A ST", "12 MAIN ST"),
    recip_zip5 = c("59715", "07205", "58102", "10001", "10001", "11111", "59715"),
    in_scope = TRUE, stringsAsFactors = FALSE)
  structure(list(result = res, grants = grants, in_scope = grants$grant_id,
                 out_of_scope = character(0)), class = "pf_match")
}

test_that("E2 and E4 re-pick MAYBEs and say why; YES never moves", {
  m <- rr_match()
  out <- as.data.frame(pf_rerank_maybe(m)$result)
  expect_equal(out$overall_ein, c("100000001", "200000002", "300000002",
                                  "400000001", "500000001"))
  expect_equal(out$rerank, c(NA, "E2:stnum_conflict", "E2:foundation_word", NA, NA))
  expect_equal(out$rerank_from_ein[2], "200000001")
  expect_equal(out$overall_name_y[3], "VISTA CENTER FOR THE BLIND")
  expect_equal(out$tier, c("MAYBE", "MAYBE", "MAYBE", "MAYBE", "YES"))
  # G4: both candidates add a sibling / booster word, so E4 has nowhere to go
  expect_true(is.na(out$rerank[4]))
  expect_false(is.null(attr(pf_rerank_maybe(m)$result, "pairs")))
})

test_that("E4 demotes a pick that adds a booster word when a clean alt exists", {
  m <- rr_match()
  pr <- attr(m$result, "pairs")
  pr$name_y[pr$.id == "G4" & pr$.ein == "400000002"] <- "RIVER HIGH SCHOOL"
  attr(m$result, "pairs") <- pr
  out <- as.data.frame(pf_rerank_maybe(m, edits = "E4")$result)
  expect_equal(out$rerank[4], "E4:sibling_or_booster")
  expect_equal(out$overall_ein[4], "400000002")
  expect_true(all(is.na(out$rerank[-4])))
})

test_that("E1 needs anchors and org text", {
  m <- rr_match()
  anchors <- data.frame(key = pf_anchor_key("12 MAIN ST", "59715"),
                        ein = c("100000002"))
  out0 <- as.data.frame(pf_rerank_maybe(m, edits = "E1")$result)
  expect_true(all(is.na(out0$rerank)))           # no anchors given: skipped
  out1 <- as.data.frame(pf_rerank_maybe(m, anchors = anchors,
                                        orgtext_eins = "999999999")$result)
  expect_true(is.na(out1$rerank[1]))             # anchored but no org text
  out2 <- as.data.frame(pf_rerank_maybe(m, anchors = anchors,
                                        orgtext_eins = data.frame(ein = "100000002"))$result)
  expect_equal(out2$rerank[1], "E1:anchor_orgtext")
  expect_equal(out2$overall_ein[1], "100000002")
  expect_equal(out2$overall_score[1], 0.60)
})

test_that("top_n limits the alts a rule may switch to", {
  m <- rr_match()
  pr <- attr(m$result, "pairs")
  extra <- pr[pr$.id == "G2" & pr$.ein == "200000002", ]
  extra$.ein <- "200000003"; extra$score <- 0.75; extra$street_y <- "7 ELM ST"
  attr(m$result, "pairs") <- rbind(pr, extra)
  out <- as.data.frame(pf_rerank_maybe(m, edits = "E2", top_n = 1)$result)
  expect_true(is.na(out$rerank[2]))
  out <- as.data.frame(pf_rerank_maybe(m, edits = "E2", top_n = 2)$result)
  expect_equal(out$overall_ein[2], "200000002")
})

test_that("address anchors come from YES picks", {
  a <- pf_address_anchors(rr_match())
  expect_equal(nrow(a), 1L)
  expect_equal(a$key, "12RIVERRD|10001")
  expect_equal(a$ein, "500000001")
  expect_equal(pf_anchor_key(c("12 Main St.", "PO Box 7", NA), c("59715", "1", "1")),
               c("12MAINST|59715", NA, NA))
})

test_that("house numbers parse like the lab's street parser", {
  expect_equal(pfmatch:::.pf_stnum(c("12 MAIN ST", "PO BOX 44", "MAIN ST", NA, "12-B ELM")),
               c("12", "44", "", "", "12"))
})

test_that("E4 is off by default and on when asked", {
  m <- rr_match()
  pr <- attr(m$result, "pairs")
  pr$name_y[pr$.id == "G4" & pr$.ein == "400000002"] <- "RIVER HIGH SCHOOL"
  attr(m$result, "pairs") <- pr
  expect_true(is.na(as.data.frame(pf_rerank_maybe(m)$result)$rerank[4]))
  out <- as.data.frame(pf_rerank_maybe(m, edits = c("E1", "E2", "E4"))$result)
  expect_equal(out$rerank[4], "E4:sibling_or_booster")
})

test_that("E1 reads every address key the identity filed under", {
  m <- rr_match()
  anchors <- data.frame(key = pf_anchor_key("9 OTHER RD", "59715"), ein = "100000002")
  ot <- "100000002"
  out0 <- as.data.frame(pf_rerank_maybe(m, anchors = anchors, orgtext_eins = ot)$result)
  expect_true(is.na(out0$rerank[1]))             # the grant's own key is not anchored
  keys <- data.frame(id = "G1", key = pf_anchor_key("9 OTHER RD", "59715"))
  out1 <- as.data.frame(pf_rerank_maybe(m, anchors = anchors, orgtext_eins = ot, keys = keys)$result)
  expect_equal(out1$rerank[1], "E1:anchor_orgtext")
  expect_equal(out1$overall_ein[1], "100000002")
})

test_that("house numbers come from the normalised streets when the pairs carry them", {
  m <- rr_match()
  pr <- attr(m$result, "pairs")
  # raw streets say G2's pick conflicts; the normalised ones say both agree
  pr$street_norm_y <- pr$street_y
  pr$street_norm_y[pr$.id == "G2"] <- c("12 ELM ST", "12 ELM ST")
  pr$street_norm_x <- "12 ELM ST"
  attr(m$result, "pairs") <- pr
  out <- as.data.frame(pf_rerank_maybe(m, edits = "E2")$result)
  expect_true(is.na(out$rerank[2]))
})

test_that("alts tied with the top_n-th on score stay in", {
  m <- rr_match()
  pr <- attr(m$result, "pairs")
  extra <- pr[pr$.id == "G2" & pr$.ein == "200000002", ]
  extra$.ein <- "200000003"; extra$street_y <- "7 ELM ST"     # same score 0.70, does not qualify
  pr <- rbind(pr[!(pr$.id == "G2" & pr$.ein == "200000002"), ], extra, pr[pr$.id == "G2" & pr$.ein == "200000002", ])
  attr(m$result, "pairs") <- pr
  out <- as.data.frame(pf_rerank_maybe(m, edits = "E2", top_n = 1)$result)
  expect_equal(out$overall_ein[2], "200000002")
})
