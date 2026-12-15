# Check a frame against the columns its passes block on

Reports, one row per check, whether a reference bundle or a query frame
carries every column the given cascade passes need – and for a bundle,
also whether it is stamped with the installed normalizer and whether it
ships the precomputed companions
([`npmatch::np_cascade()`](https://nonprofit-open-data-collective.github.io/npmatch/reference/np_cascade.html)
recomputes those on every call when they are absent).

## Usage

``` r
pf_check_schema(
  x,
  passes = c(pf_staged_passes("lean"), pf_recovery_passes(state = TRUE)),
  side = c("auto", "reference", "query"),
  recover = TRUE,
  strict = FALSE,
  verbose = TRUE
)
```

## Arguments

- x:

  A reference bundle (a list with a `reference` element), a reference
  frame, or a query frame.

- passes:

  Pass specifications, as
  [`pf_staged_passes()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_staged_passes.md)
  and
  [`pf_recovery_passes()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recovery_passes.md)
  return them. The default is the cascade
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
  runs.

- side:

  Which side of the join `x` is. `"auto"` reads a bundle as the
  reference side and a bare frame as the query side.

- recover:

  Will the caller add the recovery keys itself? See Severity.

- strict:

  When `TRUE`, any `FAIL` raises an error instead of returning.

- verbose:

  Print the report.

## Value

A `data.frame` with columns `check`, `status` (`PASS` / `WARN` / `FAIL`
/ `INFO`) and `detail`, invisibly.

## Why absence is not the same failure as drift

[`pf_check_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_check_reference.md)
compares the bundle's `np_normalize_signature()` to the installed one,
which catches keys that moved under a reference built earlier. A column
that was never written is invisible to that check, and the symptom is
different in kind: the pass blocks on a column that does not exist,
produces no candidates, and the cascade carries on. A pass that finds
nothing is indistinguishable from a pass that had nothing to find.

## Severity

`name_acro`, `name_pre` and `name_is_acro` are derived from `name_key`
by
[`pf_add_recovery_keys()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_add_recovery_keys.md),
so a run that is going to call it can repair them itself: absent, they
are a `WARN` saying the saved bundle is incomplete. With
`recover = FALSE` nothing will repair them and the same absence is a
`FAIL`. Every other column comes out of normalization and cannot be
rebuilt here, so its absence is always a `FAIL`.

A frame with no `name_key` has not been normalized at all, which is not
a defect:
[`npmatch::np_cascade()`](https://nonprofit-open-data-collective.github.io/npmatch/reference/np_cascade.html)
normalizes a reference whose `name_key` is `NULL`, and normalizes the
query on every call. Such a frame gets one `WARN` saying its blocking
columns could not be checked, and the per-pass rows are skipped rather
than reported as failures.

## See also

[`pf_check_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_check_reference.md)
for the normalizer stamp,
[`pf_validate_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_validate_grants.md)
for the grant file.
