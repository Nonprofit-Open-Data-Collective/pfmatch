# Recipient-kind detectors and the not-exempt guard, ported from the model lab
# (data-dev/model-lab/05-detectors). The false alarms below are the ones the lab
# read and narrowed its patterns against (05-detectors/build-log.txt).

test_that("true public schools and districts are public_school", {
  k <- pf_recipient_kind(c("KERSHAW COUNTY SCHOOL DISTRICT",
                           "SIEGEL ELEMENTARY SCHOOL",
                           "CRESCENTA VALLEY HIGH SCHOOL",
                           "Austin ISD"))
  expect_true(all(k$public_school))
  expect_true(all(k$public_body))
  expect_equal(k$kind, rep("public_school", 4))
})

test_that("a person care of a university is person_care_of_edu", {
  k <- pf_recipient_kind(c("ALEX VANDI CO WEBER STATE UNIVERSIT",
                           "JOHN SMITH C/O OHIO STATE UNIVERSITY"))
  expect_true(all(k$person_care_of_edu))
  expect_equal(k$kind, rep("person_care_of_edu", 2))
})

test_that("the lab's false alarms do not fire", {
  k <- pf_recipient_kind(c("CITY OF HOPE", "KERSHAW COUNTY FREE CLINIC",
                           "WEDDINGTON MIDDLE SCHOOL PTSO",
                           "FRIENDS OF THE MOON TOWNSHIP LIBRARY",
                           "ENFIELD YOUTH SERVICES",
                           "KIPP KC LEGACY HIGH SCHOOL",
                           "EMERGENCY FOOD PANTRY OF KERSHAW COUNTY"))
  expect_false(any(k$public_body))
  expect_false(any(k$public_school))
  expect_true(all(is.na(k$kind)))
  expect_true(k$support_word[3])                    # PTSO is a support word
  expect_true(k$private_school[6])                  # KIPP is a charter
})

test_that("other kinds and the priority order", {
  k <- pf_recipient_kind(c("MOON TOWNSHIP PUBLIC LIBRARY", "CITY OF AUSTIN",
                           "PTA MINNESOTA CONGRESS", "FIRST BAPTIST CHURCH",
                           "UNIVERSITY OF ALASKA", NA, ""))
  expect_true(k$library[1]); expect_equal(k$kind[1], "public_body")
  expect_true(k$gov_agency[2]); expect_equal(k$kind[2], "public_body")
  expect_equal(k$kind[3], "pta_state")
  expect_equal(k$kind[4], "church")
  expect_true(k$public_univ[5])
  expect_true(all(is.na(k$kind[6:7])))
  expect_equal(nrow(k), 7L)
})

test_that("the guard moves only MAYBE rows of the chosen kinds, and says why", {
  st <- data.frame(
    grant_id = paste0("G", 1:6),
    recip_name = c("SIEGEL ELEMENTARY SCHOOL", "ALEX VANDI CO WEBER STATE UNIVERSIT",
                   "WEDDINGTON MIDDLE SCHOOL PTSO", "SIEGEL ELEMENTARY SCHOOL",
                   "MOON TOWNSHIP PUBLIC LIBRARY", "CITY OF HOPE"),
    status = factor(c("MAYBE", "MAYBE", "MAYBE", "YES", "MAYBE", "MAYBE"),
                    pf_status_levels()),
    stringsAsFactors = FALSE)
  out <- pf_not_exempt_guard(st)
  expect_equal(as.character(out$status),
               c("NO", "NO", "MAYBE", "YES", "MAYBE", "MAYBE"))
  expect_equal(out$route, c("not_exempt:public_school", "individual:care_of_edu",
                            NA, NA, NA, NA))
  expect_s3_class(out$status, "factor")

  # names from a grants frame, and a wider kind set
  g <- data.frame(grant_id = st$grant_id, recip_name = st$recip_name)
  st2 <- st; st2$recip_name <- NULL
  out2 <- pf_not_exempt_guard(st2, g, kinds = c("public_body"))
  expect_equal(out2$route[c(1, 5)], c("not_exempt:public_body", "not_exempt:public_body"))
  expect_equal(as.character(out2$status[4]), "YES")
  expect_error(pf_not_exempt_guard(st, kinds = "bogus"), "unknown kinds")
})
