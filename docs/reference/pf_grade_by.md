# Cut a graded round by a recorded field

The T3, T4 and T8 cuts: accuracy within each level of one column, each
with its own Wilson interval, so a 3-case cell cannot read like a
finding.

## Usage

``` r
pf_grade_by(graded, by, min_n = 20L)
```

## Arguments

- graded:

  A `pf_graded` from
  [`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md).

- by:

  Column name to cut on, e.g. `"confidence"` (T3), `"evidence_class"`
  (T4), a flag column (T8), or `"tier_before"`.

- min_n:

  Cells smaller than this are returned but marked `usable = FALSE`.
  Default 20.

## Value

A data frame with one row per level: `level`, `k`, `n`, `rate`, `lo`,
`hi`, `usable`. `attr(, "monotone")` is set when `by` is an ordered
scale; `attr(, "separated")` says whether the intervals are disjoint.

## On monotonicity, which is reported and never assumed

For `confidence` this orders the levels `high`, `medium`, `low` and
returns a `monotone` attribute distinguishing decreasing, increasing and
neither. An increasing result is a *finding* — the one that forbids
using confidence as an acceptance gate — not a bug.

It is reported rather than assumed in **either** direction, and an
earlier version of this paragraph got that wrong in the pessimistic
direction: it stated, on the authority of a sentence in
`dev/adjudicate-15-no-arms.R`, that the MAYBE search arm's confidence
had risen as accuracy fell. That sentence is prose in a NO-tier script,
not a measurement in it. Measured over the two MAYBE-tier rounds in
`data-dev/` (`ADJ-CAL-*`, `ADJ-EXP-*`), confidence is monotone
*decreasing* in **5 of 5 arms** and steeply — 100/81/25% in one of them,
with disjoint intervals. See `dev/ADJUDICATION-PREREQS.md` §6b.1. Those
rounds used the unenriched packet, so the levels do not transfer; the
direction is what the correction is about.

## Examples

``` r
if (FALSE) { # \dontrun{
pf_grade_by(g, "confidence")
pf_grade_by(g, "evidence_class")
} # }
```
