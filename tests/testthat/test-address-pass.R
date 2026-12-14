# D3-address: an opt-in recovery pass blocking on house number + ZIP5
# (data-dev/model-lab/12-retrieval/, 13-address/).

test_that("the address key is house number + ZIP5, blank for PO boxes and gaps", {
  d <- data.frame(street_num = c("12", "12", NA, "7", "B12"),
                  zip5 = c("10001", "10001", "10001", "1000", "10001"),
                  is_po_box = c(FALSE, TRUE, FALSE, FALSE, FALSE))
  expect_identical(pf_address_key(d), c("12 10001", NA, NA, NA, NA))
})

test_that("a crowded address loses its key on a reference frame only", {
  d <- data.frame(.ein = c("1", "2", "3", "4"), street_num = c("12", "12", "12", "5"),
                  zip5 = rep("10001", 4), is_po_box = FALSE)
  expect_identical(pf_address_key(d, addr_max = 2), c(NA, NA, NA, "5 10001"))
  expect_identical(pf_address_key(d, addr_max = 3)[1], "12 10001")
  expect_identical(pf_address_key(d[, -1], addr_max = 2)[1], "12 10001")   # query: never capped
})

test_that("the pass is off by default and blocks on addr_key when asked for", {
  expect_false("D3-address" %in% vapply(pf_recovery_passes(), `[[`, "", "name"))
  p <- pf_recovery_passes(address = TRUE)
  a <- p[[which(vapply(p, `[[`, "", "name") == "D3-address")]]$args
  expect_identical(c(a$by_x, a$by_y), c("addr_key", "addr_key"))
  expect_false(a$token)
})

test_that("a YES reached only by the address pass is capped at MAYBE", {
  res <- data.frame(.id = c("a", "b", "c"), tier = factor(c("YES", "YES", "MAYBE"), c("YES", "MAYBE", "NO")),
                    pass = c("D3-address", "A1-name-zip5", "D3-address"))
  out <- pfmatch:::.pf_cap_address_yes(res)
  expect_identical(as.character(out$tier), c("MAYBE", "YES", "MAYBE"))
  expect_identical(attr(out, "address_capped"), 1L)
  expect_identical(pfmatch:::.pf_cap_address_yes(res[2, ]), res[2, ])
})
