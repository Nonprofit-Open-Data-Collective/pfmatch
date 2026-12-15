# The dollar-sorted review queue

One row per identity to review, ordered by the grant dollars behind it,
with the cumulative share of reviewable dollars at each depth. Cut it
wherever the budget falls: the curve is the point, not any single row
count.

## Usage

``` r
pf_review_queue(
  x,
  grants = NULL,
  tiers = "MAYBE",
  amount_col = "PF_15_G_PAID_AMT",
  verbose = TRUE
)
```

## Arguments

- x:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

- grants:

  The every-row grants frame from
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md).
  Required when `x` was built from deduped identities.

- tiers:

  Which outcomes to queue. Default `"MAYBE"`; `c("MAYBE", "NO")` queues
  the unresolved tier as well.

- amount_col:

  The grant amount column.

- verbose:

  Print the coverage curve.

## Value

A data frame ordered by `dollars` descending: `grant_id`, `tier`,
`n_grants`, `dollars`, `share`, `cum_share`, `rank`. `attr(, "counts")`
carries the reviewable total, the two exclusions with their dollars, and
the identities with no usable amount. `attr(, "coverage")` gives the
review effort needed for 50/70/80/90% of reviewable dollars.

## What counts as reviewable, and what is excluded

Two populations are removed before the queue is built, following
`dev/ADJUDICATION-PLAN.md` section 4, and both are **reported rather
than dropped** — their dollars are in the returned counts, because a
queue that silently excludes a population looks identical to one with
nothing to exclude:

- **non-itemizing returns** — a recipient name that is a pointer
  (`SEE ATTACHED` and its variants,
  [`pf_placeholder_pattern()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_placeholder_pattern.md)).
  No review can resolve a pointer; these need the attachment, see
  [`pf_attached_report()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_attached_report.md).

- **foreign recipients** — no BMF row exists to find, so review cannot
  succeed. Detected from `oos_reason`.

## Why `grants` is usually required

[`pf_recipients()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipients.md)
keeps one representative row per identity and carries no dollar total,
so the amount on a matched identity is one member's amount rather than
the cluster's. Pass the every-row frame from
[`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md)
(`p$grants`, which carries `recipient_uid`) and the dollars are summed
per identity. Where the match was *not* built from deduped identities,
each row is its own identity and the match alone is sufficient — that
case is detected, not guessed.

## See also

[`pf_adjudicate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_adjudicate.md)
for the sheet,
[`pf_apply_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_apply_verdicts.md)
for the answers coming back.

## Examples

``` r
if (FALSE) { # \dontrun{
p <- pf_prepare("inputs")
m <- pf_match_grants(p$recipients, ref)
q <- pf_review_queue(m, grants = p$grants)
attr(q, "coverage")
head(q[q$cum_share <= 0.70, ])
} # }
```
