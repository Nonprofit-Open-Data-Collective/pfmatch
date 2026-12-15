# Collapse a fanned-out round to one row per case

Turns the long frame from
[`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md)
into the one-row-per-case table
[`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md)
and
[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md)
read, which means deciding what a contested case is worth.

## Usage

``` r
pf_consolidate_truth(truth, verbose = TRUE)
```

## Arguments

- truth:

  A `pf_truth_rows` from
  [`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md).

- verbose:

  Print the reconciliation.

## Value

A data frame of one row per `grant_id` with
[`pf_truth_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md)
columns first, then `labeler` (joined with `+` where two agreed), `note`
and `source_url`. Attributes: `contested`, `agreed`, `unresolved`.

## What it does with a disagreement, and why it is not a tie-break

A contested case becomes `UNRESOLVED`, with `correct_ein` dropped and
both answers recorded in `note`. `UNRESOLVED` is already a
[`pf_truth_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md)
verdict and
[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md)
already excludes it from the denominator, so the case costs the round
one row rather than contaminating it. The alternative – keeping the more
confident labeler's answer – produces a truth row whose entire authority
is that two labelers disagreed and one of them sounded surer, and
self-reported confidence is the thing `ADJUDICATION-PREREQS.md` T3
exists to test rather than to rely on.

Where two labelers *agree*, the row keeps the **weaker** `basis` and
`confidence` of the two. Two labelers reaching one answer does not make
either one's evidence stronger than it was, and `min_confidence`
downstream should see the weaker figure.

## See also

[`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)
to read the disagreement rate before collapsing it away.
