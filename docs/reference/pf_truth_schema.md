# Ground-truth table columns

The schema `data-dev/PF-TRUTH.csv` is written in by `dev/build-truth.R`.

## Usage

``` r
pf_truth_schema()

pf_truth_levels()
```

## Value

A character vector of required column names.

## Details

A row records the *correct answer for a grant*, never a judgement about
some run's pick. That distinction is the whole reason this table exists:
a label saying "the pipeline's choice was right" cannot score a
different configuration, because a different configuration chooses
differently.

## The levels, and why they are not the verdict levels

A truth row answers "what is the right answer for this grant", so its
verdicts are states of the world: `ORG_FOUND`, three distinct reasons no
organisation exists, and `UNRESOLVED`.
[`pf_verdict_levels()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_verdicts.md)
answers a different question — what a reviewer concluded from a
five-candidate packet — so its `MATCH` / `NONE` / `AMBIGUOUS` are
deliberately not these. Mapping one onto the other is
[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md)'s
job and nothing else's: a round that conflates them scores `NONE` as
wrong wherever the organisation exists and is simply not among the
candidates, which was 24 of 82 hard cases.
