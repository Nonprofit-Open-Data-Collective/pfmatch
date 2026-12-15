# Tiers in the result-frame convention

The tier of every identity the cascade found a scored pair for, keyed by
grant identity. This is the same information
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)`$status`
carries, read off the other side of the seam that
[pf_report](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_report.md)
describes under its two-conventions section: an identity with no pair
anywhere is absent from this vector rather than labelled `NO`, and an
out-of-scope identity is absent rather than labelled `OOS`.

## Usage

``` r
pf_result_tiers(x)
```

## Arguments

- x:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md),
  or the list
  [`pf_fuzzy_recover()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_fuzzy_recover.md)
  returns, which carries the post-recovery result frame in the same
  shape.

## Value

A named character vector of tiers (`YES`, `MAYBE`, `NO`), one element
per row of the result frame, named by grant identity. Identities the
result frame does not hold are absent, not `NO`.

## Details

It exists to be called deliberately. Both conventions are correct, and
the defect they produce comes from mixing them, so a comparison that
wants the result-frame one should say so at the call site instead of
reaching into `x$result` and arriving there by accident. A reader of
`pf_result_tiers(before)` against `pf_result_tiers(after)` can see from
the two calls alone that both sides agree on what absence means; a
reader of `pf_status(before)` against `as.data.frame(after$result)`
cannot.

Absence is the thing this convention is for, so it is worth naming where
you rely on it:

    tier    <- pf_result_tiers(x)
    no_pair <- setdiff(x$in_scope, names(tier))   # no candidate surfaced at all
    moved   <- names(tier)[tier != pf_result_tiers(y)[names(tier)]]

Both sides of a before/after comparison have to come through here for
that to hold, so this takes the
[`pf_fuzzy_recover()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_fuzzy_recover.md)
return as well as a `pf_match`. The recovery pass hands back a plain
list carrying the same result frame, and a version of this that accepted
only a `pf_match` would send the after side – in the one comparison the
accessor exists for – back to reading `$result$tier` by hand, which is
where the 159-for-28 defect came from.

## See also

[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
for the per-grant convention, where every grant gets a row and absence
is reported as `NO` or `OOS`.
