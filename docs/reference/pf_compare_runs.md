# Compare two runs case by case

The population accounting and tier flow between two runs, computed on
the cases the two runs share and refusing rather than returning when the
two frames cannot be joined.

## Usage

``` r
pf_compare_runs(
  before,
  after,
  by = c("id", "name"),
  labels = c("before", "after")
)

# S3 method for class 'pf_compare'
print(x, ...)
```

## Arguments

- before, after:

  Two
  [`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)-shaped
  frames, or paths to `.rds` files holding one, or any list with a
  `status` component holding one.

- by:

  `"id"` joins on `grant_id` and requires content-derived ids on both
  sides. `"name"` joins on normalized recipient name, city and state,
  drops keys that are not unique on both sides, and marks the result
  approximate.

- labels:

  Names for the two sides.

- x:

  A `pf_compare`.

- ...:

  Unused.

## Value

An object of class `pf_compare`: a list of `ids` (the population
accounting), `flow` (the tier matrix on the intersection),
`transitions`, `net`, `moved` (one row per case whose tier or EIN
changed), `same_tier_new_ein`, `stamp` (a
[`pf_stamp_diff()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_stamp_diff.md)
when both sides carry one, else `NULL`) and `approximate`.

## What it refuses, and why

Three refusals, each closing a measured failure.

**Positional ids.** Identity ids have been content-derived
(`PFI-`/`PFX-`) since 2026-11-03. Before that they were a position among
the deduplicated recipients, so rebuilding the same grant file
renumbered everything after the first merge: joined on `R<k>` across two
such runs the recipient names agreed on nothing, while the population
fingerprint was identical both times because the grants really were the
same file. An id join across that boundary returns a base rate shaped
like a result, so this stops unless both sides are content-keyed.
`by = "name"` is the deliberate way through, and marks the comparison
approximate.

**An empty intersection.** Two frames with no id in common produce a
flow matrix of zeroes and a tidy table of nothing, which reads as "no
case moved".

**Mixed conventions.**
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
labels an identity with no candidate anywhere `NO` and an out-of-scope
one `OOS`; the result frame underneath omits both. Reading one side in
each convention once reported 159 identities moved where 28 had. Both
sides must arrive here in the
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
convention, which is checked by requiring the levels of
[`pf_status_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_report.md)
and nothing else.

## What it reports that a tier table cannot

A case that stays `YES` and changes its EIN has not moved in the flow
matrix and has changed its answer completely. Those are counted
separately as `same_tier_new_ein`, and they belong in any section
claiming a modification was inert.

## See also

[`pf_stamp_diff()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_stamp_diff.md)
for what changed between the two runs,
[`pf_check_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_check_schema.md)
for whether a reference can run a pass table at all.
