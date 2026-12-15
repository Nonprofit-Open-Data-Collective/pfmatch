# Grade a reviewed round against ground truth

Joins verdicts to the truth table and grades each one. Accuracy is
reported with a Wilson interval over the scoreable cases only.

## Usage

``` r
pf_grade_verdicts(
  verdicts,
  truth = NULL,
  population = NULL,
  min_confidence = c("medium", "high", "low"),
  verbose = TRUE
)
```

## Arguments

- verdicts:

  A frame from
  [`pf_read_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_verdicts.md),
  or anything it accepts.

- truth:

  The ground-truth table or a path to it; defaults to
  `data-dev/PF-TRUTH.csv`. Must satisfy
  [`pf_truth_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md).

- population:

  Optional fingerprint to enforce, from
  [`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md).

- min_confidence:

  Drop truth rows weaker than this, as in
  [`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md).

- verbose:

  Print the grade table and the accuracy interval.

## Value

An object of class `pf_graded`: a data frame of one row per verdict with
`grade` and `is_correct` (`NA` where unscoreable), carrying
`attr(, "accuracy")` (`k`, `n`, `rate`, `lo`, `hi`) and
`attr(, "counts")`.

## The population guard, and why it stops rather than warns

`grant_id` is positional, so the same id denotes a different grant in
each grant vintage — measured, ids join across the two known vintages at
96–97% while recipient names agree on **0%**
([`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)).
A round graded against truth from another population is not a weak
result, it is a confident one about nothing, so a mismatch is an error.
Pass `population` whenever the caller knows it.

## What it refuses to compute

Precision on the YES mass (`ADJUDICATION-PREREQS.md` T11) is **not**
derivable here and is not reported. A truth table assembled out of cells
the pipeline failed on cannot measure precision on the cells it cleared;
that needs its own stratified sample, and T11 says so.

## See also

[`pf_grade_by()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_by.md)
for the T3/T4/T8 cuts,
[`pf_grade_layers()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_layers.md)
for T5.

## Examples

``` r
if (FALSE) { # \dontrun{
v <- pf_read_verdicts("round-1-verdicts.csv")
g <- pf_grade_verdicts(v, population = pf_population_id(p$grants))
attr(g, "accuracy")
pf_grade_by(g, "evidence_class")
} # }
```
