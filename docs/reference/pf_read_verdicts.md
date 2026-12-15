# Read a reviewed adjudication sheet

Validates a verdict frame against
[`pf_verdict_cols()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_verdicts.md)
and
[`pf_verdict_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_verdicts.md)
and returns it with stable columns and a normalized EIN. Everything it
refuses, it refuses loudly: the failure mode this guards against is a
review that looks complete and is quietly over a different set of cases
than the one it was asked about.

## Usage

``` r
pf_read_verdicts(v, ids = NULL)
```

## Arguments

- v:

  A data frame of verdicts, or a path to a CSV of them.

- ids:

  Optional character vector of the identities that were sent for review.
  When given, a verdict for an identity that was not sent is an error,
  and identities sent but not returned are reported in the `missing`
  attribute rather than passing unnoticed.

## Value

A data frame with
[`pf_verdict_cols()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_verdicts.md)
first and any extra columns after, one row per `grant_id`, with
`attr(, "missing")` listing requested identities that came back without
a verdict.

## What it rejects, and why each one is a stop

- **A missing required column.** Reading an absent column returns
  `NULL`, and a count over `NULL` is `0` rather than an error, so a
  renamed `verdict` column would report every case as undecided.

- **An unknown level.** A value outside
  [`pf_verdict_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_verdicts.md)
  is a schema that moved, and every count below it is then over a
  smaller frame than the one reported.

- **A duplicated `grant_id`.** Two verdicts for one identity
  double-count it in one direction and leave the disagreement invisible.

- **A `MATCH` with no EIN.** The verdict claims an answer it does not
  carry.

Optional columns (`search_confirmed`, anything a particular run added)
are carried through untouched.

## See also

[`pf_apply_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_apply_verdicts.md)
to reconcile these against the match.
