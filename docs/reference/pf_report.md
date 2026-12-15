# Report on a grant-recipient match run

Turns a
[`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md)
result into the four-way outcome every grant lands in, and crosstabs it
against the standardized recipient type.

## Usage

``` r
pf_status_levels()

pf_report(x, file = NULL)
```

## Arguments

- x:

  A `pf_match`.

- file:

  Optional path; when given, the outcome frame and crosstab are also
  written as CSVs next to it.

## Value

`pf_status_levels()`: the outcome levels in report order.

Invisibly, a list of the report tables.

## Outcome levels

- `YES` — one candidate cleared the auto-accept threshold with a clear
  lead

- `MAYBE` — candidates surfaced but need adjudication (below threshold,
  a near-tie with the runner-up, or a soft veto)

- `NO` — no candidate surfaced, or the best one scored below the review
  floor

- `OOS` — out of sample: the recipient is not the kind of entity the BMF
  contains (a natural person, a government unit, a foreign
  organization), so there is nothing to find and the grant is not
  counted as a miss

## Two conventions for "no candidate"

`NO` is the one level that covers two populations at once: an identity
no candidate ever surfaced for, and an identity whose best candidate
scored below the review floor. Both are reported as `NO` because a
per-grant outcome frame has to account for every grant, and from a
reader's position the distinction is not the point — nothing was
accepted either way.

The result frame underneath (`x$result`) does not work that way. It
holds a row only for identities a scored pair was found for, so an
identity with no pair anywhere is `NO` here and simply absent there; an
out-of-scope grant is `OOS` here and, never having entered the cascade,
absent there too. Neither convention is wrong. Each is the right shape
for what it is for.

The hazard is in comparing across them. A count of `NO` from
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
and a count of absences from the result frame are not the same quantity,
and a before/after comparison that reads one side from each will charge
the difference between the conventions to whatever it is measuring — a
regression check written that way once reported 159 identities moved
where 28 had. So a comparison has to read one convention on both sides,
and say which.
[`pf_result_tiers()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_result_tiers.md)
exists so that choosing the result-frame convention can be done on
purpose and read at the call site.
