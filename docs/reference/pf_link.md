# Stage 3 — run the cascade and propagate to grant rows

Wraps
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
(which applies
[`pf_drop_self_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_drop_self_matches.md)
per batch) and then
[`pf_propagate_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_propagate_matches.md),
so every grant row inherits the result resolved for its identity
cluster. Out-of-scope rows are marked `OOS`.

## Usage

``` r
pf_link(
  prepared,
  ref,
  dir = "data-dev/batches",
  batch_size = 25000L,
  passes = NULL,
  config = npmatch::np_config(),
  method = "hier",
  dyads = NULL,
  dyad_config = pf_dyad_config(),
  resume = TRUE,
  verbose = TRUE,
  variant_screen = FALSE,
  variant_scope = c("unresolved", "all"),
  sibling_guard = FALSE,
  not_exempt_guard = FALSE,
  refine = NULL
)
```

## Arguments

- prepared:

  Output of
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md).

- ref:

  Output of
  [`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md).

- dir:

  Checkpoint directory. Completed batches are skipped on re-run.

- batch_size:

  Identities per checkpoint.

- passes, config, method:

  Passed to
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md).

- dyads:

  Optional dyad table from
  [`pf_build_dyads()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_dyads.md).
  When supplied, the substitutable pairs inside each candidate list are
  collapsed before selection, which is what removes ties a grant has
  with itself. `NULL` disables it. See
  [pf_dyads](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyads.md)
  and `dev/DYAD-FINDINGS.md`.

- dyad_config:

  Settings for that collapse; see
  [`pf_dyad_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyad_config.md).

- resume:

  Reuse checkpoints in `dir` whose run stamp matches this call. A
  checkpoint written under different settings stops the run;
  `resume = FALSE` recomputes and overwrites. See
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md),
  *Checkpoints are stamped*.

- verbose:

  Print progress.

- variant_screen:

  Also run the exact-name passes on every other distinct spelling of
  each multi-variant cluster, and fold what they resolve into the
  identity's result; see
  [`pf_screen_variants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_screen_variants.md).
  Off by default.

- variant_scope:

  `"unresolved"` screens identities that ended `NO` or `MAYBE`; `"all"`
  also audits `YES` identities. Passed to
  [`pf_screen_variants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_screen_variants.md)
  as `scope`.

- sibling_guard:

  Turn a `YES` whose BMF name is the query plus a sibling marker
  (`STAFF ASSOCIATION`, `ALUMNI`, `AUXILIARY`, ...) into `MAYBE`; see
  [`pf_sibling_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_guard.md).
  Off by default.

- not_exempt_guard:

  Move a `MAYBE` whose name reads as a public school or a person care of
  a school to `NO`, recording why in `route`; see
  [`pf_not_exempt_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_not_exempt_guard.md).
  `FALSE` (the default) is off, `TRUE` uses that function's default
  kinds, and a character vector names the
  [`pf_recipient_kind()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipient_kind.md)
  kinds to act on. Runs after the sibling guard.

- refine:

  Optional
  [`pf_refine_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_refine_config.md):
  re-rank and/or promote the `MAYBE` identities inside each batch, with
  `prepared$grants` as their grant rows; see
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md).
  `NULL` (the default) is off.

## Value

A list of class `pf_linked` with identity-level `status`, row-level
`grants`, and `timing`.

## Order of the optional steps

Inside each batch
([`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)):
cascade,
[`pf_drop_self_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_drop_self_matches.md),
[`pf_dyad_collapse()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyad_collapse.md)
(`dyads`),
[`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md)
then
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
(`refine`),
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md).
Then, over the whole status frame:
[`pf_screen_variants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_screen_variants.md)
(`variant_screen`),
[`pf_sibling_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_guard.md)
(`sibling_guard`),
[`pf_not_exempt_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_not_exempt_guard.md)
(`not_exempt_guard`), and propagation to grant rows. So the not-exempt
guard sees the promote head's output: a `MAYBE` the head left alone can
still go to `NO`, while one it promoted is now `YES` and is not touched.

## The refinement frame

`refine`'s `frame` is a *prior* run (an earlier `pf_link()` result). Its
`YES` picks are the address anchors and funder lookups both refinements
read, and they have to cover the whole file, which the batch in progress
cannot provide. See
[`pf_refine_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_refine_config.md).
