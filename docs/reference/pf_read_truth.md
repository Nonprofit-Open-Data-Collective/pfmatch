# Read filled shard files back, validated

The reader for a fanned-out round. Reads every `shard-NN-truth.csv`,
validates each against
[`pf_shard_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_shard_schema.md)
and
[`pf_truth_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md),
checks the rows against the key, and returns them long – one row per
(case, labeler), so an overlap case has two. Collapsing to one row per
case is
[`pf_consolidate_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_consolidate_truth.md)'s
job, and separating the two steps is deliberate: a disagreement has to
be visible before anything resolves it.

## Usage

``` r
pf_read_truth(x, key = NULL, population = NULL, verbose = TRUE)
```

## Arguments

- x:

  A directory of `shard-NN-truth.csv` files, a single frame, or a list
  of frames.

- key:

  The `pf_shards` assignment or a path to `SHARD-KEY.csv`. Without it
  the per-row checks still run; the cross-checks against what was dealt
  do not. Those are: rows for a (case, shard) pair that was never dealt,
  a case back from two labelers that was dealt to one shard, and – when
  the key carries a roster – a shard returned under a name the key did
  not deal it to. An unrostered key leaves the last of those with
  nothing to check, which is reported rather than treated as a failure.

- population:

  Fingerprint to enforce.

- verbose:

  Print the per-labeler counts.

## Value

A data frame classed `pf_truth_rows`, one row per (case, labeler), with
`attr(, "missing")` listing dealt cases that came back unlabelled and
`attr(, "by_labeler")` the counts.

## What it refuses, and why each is a stop

- **A missing schema column.** The same reason
  [`pf_read_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_verdicts.md)
  stops: a count over an absent column is `0` rather than an error.

- **`basis = "web"` with no `source_url`.** An asserted web basis is an
  inference wearing a web label, and `basis` is what a later analysis
  uses to decide which rows are allowed to grade a model arm.

- **A missing `basis` or `confidence`.** Both are filters downstream,
  and a row that cannot be filtered out is a row that will be used.

- **`ORG_FOUND` with no 9-digit `correct_ein`.** The row claims an
  answer it does not carry.

- **A blank `labeler`.** A fanned-out round whose rows do not say who
  produced them is one undifferentiated pile: a bad labeler cannot be
  cut out of it, and per-labeler accuracy is not computable.

- **Two rows from one labeler for one case.** Two answers from one
  reviewer double-count it in one direction and hide the disagreement.

- **Two labelers on a case the key did not deal twice.** That is a shard
  file that got copied, not an overlap, and it would read as agreement.

- **A row for a (case, shard) the key did not deal**, and **a mixed
  population**.

Rows left entirely blank in the template are *not* an error: they are
cases that came back unlabelled, reported in the `missing` attribute. A
round comes back incomplete far more often than it comes back malformed,
and a stop there would block the agreement read the returned rows
already support.

## See also

[`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md),
[`pf_consolidate_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_consolidate_truth.md).
