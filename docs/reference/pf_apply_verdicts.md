# Reconcile verdicts against the match they were drawn from

Joins a verdict frame onto a `pf_match` and reports what the review
concluded relative to what the cascade concluded. **It accepts
nothing**: no tier changes, and the result frame is returned untouched.
What it produces is the frame an acceptance policy would be written
against, once the tests that would justify one have been run.

## Usage

``` r
pf_apply_verdicts(x, verdicts, verbose = TRUE)
```

## Arguments

- x:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

- verdicts:

  A frame from
  [`pf_read_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_verdicts.md),
  or anything it accepts.

- verbose:

  Print the reconciliation counts.

## Value

`x` with an `adjudication` element: one row per verdict, carrying
`grant_id`, `tier_before`, `verdict`, `ein`, `pick_ein` (what the
cascade chose, `NA` where it chose nothing), `agrees_with_pick`,
`names_new_ein`, `confidence`, `evidence_class`, `evidence` and
`runner_up_ein`; plus an `adjudication_counts` element. Nothing else in
`x` is modified.

## Which tier convention this uses

`tier_before` is
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)'s,
not the result frame's. A verdict can exist for an identity no blocking
pass produced a pair for — that is most of the NO tier — and the result
frame has no row for those, so reading the prior tier from it would
silently drop them. The two conventions and the hazard of mixing them
are documented under
[pf_report](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_report.md);
this function names the one it uses because a comparison that does not
is how 159 identities were once reported as moved where 28 had.

## See also

[`pf_read_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_verdicts.md),
[pf_report](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_report.md)
for the two tier conventions.

## Examples

``` r
if (FALSE) { # \dontrun{
m <- pf_match_grants(grants, ref)
sheet <- pf_adjudicate(m, bmf)
v <- pf_read_verdicts("verdicts.csv", ids = unique(sheet$grant_id))
m <- pf_apply_verdicts(m, v)
table(m$adjudication$agrees_with_pick, m$adjudication$verdict)
} # }
```
