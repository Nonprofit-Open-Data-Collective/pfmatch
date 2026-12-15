# Agreement between labelers on the blinded overlap

The gate on a fanned-out round. Reports how often the labelers who saw
the same case reached the same answer, with a Wilson interval, overall
and per labeler.

## Usage

``` r
pf_labeler_agreement(truth, min_n = 20L)
```

## Arguments

- truth:

  A `pf_truth_rows` from
  [`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md),
  or any frame with `grant_id`, `labeler`, `verdict` and `correct_ein`.

- min_n:

  Below this many overlap cases a cell is marked unusable rather than
  read as a rate. Default 20, as
  [`pf_grade_by()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_by.md).

## Value

A list of `summary` (the two rates with intervals) and `by_labeler`
(each labeler's agreement with whoever else saw its overlap cases),
classed `pf_agreement`. `attr(, "detail")` is the per-case frame.

## Agreement is not accuracy, and that is the whole point

Two models that agree can both be wrong, and on this tier they will tend
to be wrong together – a model labeler and the deep arm share a training
distribution and a tool. So a high figure here licenses nothing on its
own. It rules out the cheap failure only: labelers that disagree so
often the truth set cannot support any claim. What converts agreement
into accuracy is a hand-labelled slice scored with
[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md),
and nothing else in this package does it.

## Two rates, because grading uses only one of them

`strict` counts a case agreed when the verdict and the EIN both match.
`effective` collapses the three `NO_ORG_*` reasons together, because
[`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md)
keys on `^NO_ORG` and does not distinguish them – so two labelers who
both found no organisation and differed on why are a disagreement that
changes no downstream figure. Reporting only `strict` understates the
usable truth; reporting only `effective` hides a labeler that cannot
tell an individual payee from an unfindable org.

## See also

[`pf_consolidate_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_consolidate_truth.md),
which marks the disagreements `UNRESOLVED` rather than picking a winner.
