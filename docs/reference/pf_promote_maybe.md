# Promote MAYBE identities with the model lab's head

Scores every candidate on the shortlist of each `MAYBE` identity with
the gradient-boosted head the model lab trained (round 4, variant
`noN_trunc`: all lab features except the cascade's own rule outputs,
plus the truncation features; `inst/extdata/promote-head`), and moves
the `MAYBE` to `YES` when the head's top candidate clears the threshold.
Opt-in: nothing in the pipeline calls it.

## Usage

``` r
pf_promote_maybe(m, context, mode = c("keep_pick", "free"), threshold = NULL)
```

## Arguments

- m:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

- context:

  The
  [`pf_promote_context()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_context.md)
  of the same `m`.

- mode:

  `"keep_pick"` (the default) or `"free"`.

- threshold:

  Probability the head's top must reach; `NULL` uses the lab's `tk` for
  `keep_pick` and `t95` for `free`.

## Value

`m` with promoted identities' `result$tier` set to `"YES"` and three new
result columns: `promote_p` (the head's top probability, `NA` for
identities not scored), `promote_reason` (`"keep_pick"`, `"free"`,
`"free:repick"` for a promotion; otherwise `"below_threshold"`,
`"top_not_pick"`, `"guard:person_care_of_edu"`, `"no_candidates"`; `NA`
for `YES` and `NO`), and `promote_from_ein` (the cascade's pick where
`free` replaced it).

## What it does, per MAYBE identity

The shortlist is the lab's: the 30 best candidates by rule score, plus
any with `cmp_name >= 0.5`, plus the cascade's pick. Each gets a
probability `p` that it is the right EIN; the head's top is the highest
`p`.

- guard:

  An identity whose name reads as a person care of a school
  ([`pf_recipient_kind()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipient_kind.md)
  `person_care_of_edu`) is never promoted: the true recipient is a
  student or teacher, not an exempt body.

- `mode = "keep_pick"`:

  `YES` when the head's top candidate is the cascade's own pick and its
  `p` is at least the threshold (default `tk`). The pick never changes.

- `mode = "free"`:

  `YES` when the head's top `p` is at least the threshold (default
  `t95`), with the head's top as the pick; the `overall_*` columns are
  rewritten from that pair when it differs.

`YES` and `NO` identities are never touched.

## Thresholds and what they were measured on

Fixed in `data-dev/model-lab/10-round4/train4.R` on 797 labelled `MAYBE`
identities (out of fold), with a grant to a public body labelled as its
support organisation's (PTO, foundation, "friends of"): `t95` is the
lowest threshold with precision of at least 95% for the free pick, `tk`
the same for the kept pick (`head.dcf` in the head's folder has the
values and the out-of-fold counts). On a simple random draw of 400
`MAYBE` identities the head promoted 146 in keep_pick (4 wrong of 138
labelled, 97.1%) and 135 in free mode (4 of 128, 96.9%).

## See also

[`pf_promote_context()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_context.md)

## Examples

``` r
if (FALSE) { # \dontrun{
ctx <- pf_promote_context(m, ref, bmf = "bmf_unified_geocoded.csv",
                          orgtext = "ORG-TEXT-BUNDLE.rds",
                          affil = "AFFIL-LINKS.rds", dyads = "PF-DYADS-UNIFIED.rds",
                          grants = prep$grants)
m2 <- pf_promote_maybe(m, ctx, mode = "keep_pick")
table(m2$result$promote_reason)
} # }
```
