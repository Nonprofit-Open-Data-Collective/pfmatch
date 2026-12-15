# The grades a verdict can earn against ground truth

The grades a verdict can earn against ground truth

## Usage

``` r
pf_grade_levels()
```

## Value

A character vector of the grade levels.

## Why these seven and not right/wrong

The costly outcomes are not symmetric, and collapsing them hides the two
the pipeline most needs to count. `FALSE_MATCH` is a reviewer naming an
EIN where the truth table says no organisation exists at all — an
individual payee, a government body, a payee with no exemption of its
own — which
[`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md)
already treats as an unambiguous false accept for a run. `RULED_OUT` is
narrower and worse than `WRONG_EIN`: adjudication had already excluded
that specific EIN, so the review contradicts a recorded negative rather
than merely missing.

`UNSCOREABLE` exists so that an unscoreable case cannot be silently
counted as wrong. A truth row of `UNRESOLVED`, or a `MATCH` against a
row with neither a `correct_ein` nor a `wrong_ein`, carries no answer to
compare with; `is_correct` is `NA` on those rows and every denominator
below excludes them.

## Examples

``` r
pf_grade_levels()
#> [1] "CORRECT"     "WRONG_EIN"   "RULED_OUT"   "FALSE_MATCH" "MISSED"     
#> [6] "AMBIGUOUS"   "UNSCOREABLE"
```
