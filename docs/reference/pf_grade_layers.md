# Compare layers or arms on the same cases

T5 and T6. Takes one verdict frame per layer and refuses to compare them
unless they cover the *same* cases.

## Usage

``` r
pf_grade_layers(layers, truth = NULL, by = NULL, ...)
```

## Arguments

- layers:

  A named list of verdict frames, one per layer or arm.

- truth:

  Passed to
  [`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md).

- by:

  Optional column to cut each layer by, usually `"tier_before"`, which
  is what turns Phase 4b's routing table from an extrapolation into a
  measurement.

- ...:

  Passed to
  [`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md).

## Value

A data frame of one row per layer (or layer x level), with Wilson
intervals, carrying `attr(, "cases")`: the common case count.

## Why unequal case sets are an error and not a caveat

`ADJUDICATION-PREREQS.md` §3 is that the layers must run over the same
enriched cases, because two packets produce "another pair of
incomparable denominators" — the specific failure `dev/assert-lib.R` was
written to stop and the one that once reported 159 identities moved
where 28 had. A function that quietly intersected, or quietly did not,
would make that failure look exactly like a working comparison. So the
case sets must match, and the message names what is missing from which
layer.

## Examples

``` r
if (FALSE) { # \dontrun{
pf_grade_layers(list(layer0 = v0, layer1 = v1, layer3 = v3),
                by = "tier_before")
} # }
```
