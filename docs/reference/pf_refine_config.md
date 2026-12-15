# Settings for the opt-in MAYBE refinements in a batched run

Bundles what
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
(and so
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md))
needs to apply the model lab's two `MAYBE` refinements inside the batch
loop, where the scored pairs still exist:
[`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md)
re-picks a `MAYBE` among its own candidates, and
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
moves a `MAYBE` to `YES` when the promote head is confident. Everything
that does not depend on the batch – the BMF, the ORG-TEXT bundle and its
token IDF, the affiliation links, the prior run's `YES` picks – is read
and prepared here, once, so a batch pays only for its own slice.

## Usage

``` r
pf_refine_config(
  rerank = FALSE,
  promote = c("off", "keep_pick", "free"),
  frame = NULL,
  bmf = NULL,
  orgtext = NULL,
  affil = NULL,
  rerank_edits = c("E1", "E2"),
  promote_threshold = NULL,
  dyads = NULL,
  verbose = TRUE
)
```

## Arguments

- rerank:

  Apply
  [`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md)
  to each batch.

- promote:

  `"off"` (the default), or the
  [`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
  mode: `"keep_pick"` or `"free"`.

- frame:

  A prior run; see *The frame, and why it must be a prior run*. Needed
  for rule E1, and strongly advised for the promote head.

- bmf:

  The NCCS unified BMF, as
  [`pf_promote_context()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_context.md)
  takes it (a path to `bmf_unified_geocoded.csv` or a data frame).
  Required when `promote` is on.

- orgtext:

  The ORG-TEXT bundle
  ([`pf_build_org_text()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_org_text.md)),
  a path or a data frame. Rule E1 needs it (an anchored alt must file
  ORG-TEXT); the promote head reads its text features from it.

- affil:

  Optional affiliation links
  ([`pf_build_affiliation_links()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_affiliation_links.md)),
  a path or a data frame, for the promote head.

- rerank_edits:

  Which re-rank rules to apply; see
  [`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md).
  E1 is dropped, with a message, when `frame` or `orgtext` is missing.

- promote_threshold:

  Passed to
  [`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
  as `threshold`; `NULL` uses the head's own (`tk` for `keep_pick`,
  `t95` for `free`).

- dyads:

  Optional dyad table for the promote head's dyad features (the lab's
  `data-dev/PF-DYADS-UNIFIED.rds`), a path or a data frame. `NULL` uses
  the `dyads` given to
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md),
  if any. Giving it here does not switch on the dyad collapse.

- verbose:

  Say what was read.

## Value

A `pf_refine_config` list, for `refine =` of
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
or
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md).

## The frame, and why it must be a prior run

`frame` is the output of an earlier run over the grants (a
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
result, `list(status, grants)` with identity-level `status` and
grant-level `grants`, or a grant-level data frame with `status`, `ein`,
`EIN2` and `recip_street` + `recip_zip5`). Its `YES` picks are the
evidence both steps read: the address anchors of re-rank rule E1
([`pf_address_anchors()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_address_anchors.md):
some other identity at the same street + ZIP cleared `YES` to that EIN)
and the promote head's funder and address lookups (`fr_same_funder_*`,
`fr_grantee_prior`, `fr_addr_anchor`; see
[`pf_promote_context()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_context.md)).

It has to be a *prior* run because the lookups are only meaningful over
the whole file, and a batch sees only itself: the current run's `YES`
picks do not exist yet for the batches still to come. That is how the
lab built them (from the TRI-V2 frame,
`data-dev/model-lab/06-holdout/package-rerun.R` and
`08-round3/package-check.R`). Each batch's own identities are left out
of the frame before the lookups are counted, so no identity is its own
evidence. Without a `frame`, E1 is skipped and the promote head falls
back to the batch's own `YES` picks, which is not how it was trained.

The grants' street and ZIP must be in the frame, since the anchors are
keyed on them; a bare
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
status frame does not carry the street.

## See also

[`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md),
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md),
[`pf_not_exempt_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_not_exempt_guard.md)

## Examples

``` r
if (FALSE) { # \dontrun{
prior <- readRDS("prior-link.rds")              # an earlier pf_link() result
cfg <- pf_refine_config(rerank = TRUE, promote = "keep_pick", frame = prior,
                        bmf = "bmf_unified_geocoded.csv",
                        orgtext = "ORG-TEXT-BUNDLE.rds",
                        affil = "AFFIL-LINKS.rds")
lnk <- pf_link(prep, ref, refine = cfg)
} # }
```
