# Run the cascade over a large grant file in checkpointed batches

Run the cascade over a large grant file in checkpointed batches

## Usage

``` r
pf_run_batches(
  grants,
  ref,
  dir = "data-dev/batches",
  batch_size = 25000L,
  passes = c(pf_staged_passes("lean"), pf_recovery_passes(state = TRUE)),
  config = npmatch::np_config(),
  method = "hier",
  recover = TRUE,
  self_guard = TRUE,
  dyads = NULL,
  dyad_config = pf_dyad_config(),
  resume = TRUE,
  verbose = TRUE,
  check_reference = c("auto", "stop", "warn", "ignore"),
  refine = NULL,
  grant_rows = NULL
)
```

## Arguments

- grants:

  A prepared frame from
  [`pf_prepare_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare_grants.md),
  ideally already deduplicated by
  [`pf_dedup()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup.md)
  and reduced with
  [`pf_recipients()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipients.md).

- ref:

  A reference bundle from
  [`pf_build_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_reference.md).

- dir:

  Checkpoint directory. Created if absent.

- batch_size:

  Identities per batch. Smaller batches checkpoint more often and lose
  less on an interrupt; larger ones amortise per-batch overhead.

- passes, config, method, recover:

  Passed to
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

- self_guard:

  Apply
  [`pf_drop_self_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_drop_self_matches.md)
  to each batch.

- dyads:

  Optional dyad table from
  [`pf_build_dyads()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_dyads.md).
  When given,
  [`pf_dyad_collapse()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyad_collapse.md)
  runs on each batch before the status frame is built, and the status
  gains `dyad_collapsed`, `dyad_id`, `dyad_class`, `dyad_alt_ein` and
  `dyad_from_ein`. See *Where the collapse runs*.

- dyad_config:

  Settings for that collapse; see
  [`pf_dyad_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyad_config.md).

- resume:

  Reuse batches whose checkpoint file already exists **and whose run
  stamp matches this call**. A checkpoint written under different
  settings is an error, not a cache hit; see *Checkpoints are stamped*.

- verbose:

  Per-batch progress.

- check_reference:

  How hard to insist that the reference is usable, from
  [`pf_check_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_check_reference.md)
  and
  [`pf_check_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_check_schema.md).
  `"auto"` (the default) stops on a bundle stamped by a different
  normalizer, warns on an unstamped one, and refuses the run outright
  when a pass blocks on a column the reference does not have. `"stop"`
  and `"warn"` force the severity of the stamp check; `"ignore"` skips
  both checks, which is what the per-batch calls to
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md)
  pass, since this function has already run them once for the whole run.

- refine:

  Optional
  [`pf_refine_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_refine_config.md):
  the opt-in `MAYBE` refinements,
  [`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md)
  then
  [`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md),
  applied to each batch after the dyad collapse. The status gains
  `rerank`, `rerank_from_ein`, `promote_p`, `promote_reason` and
  `promote_from_ein`. `NULL` (the default) runs neither. See *Where the
  refinements run*.

- grant_rows:

  Optional grant rows of the identities in `grants` (for example
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md)`$grants`),
  linked by `recipient_id` to `grants$grant_id`. Read only by `refine`:
  the promote head's group features count every grant row of an
  identity, and re-rank rule E1 checks every address it filed under.
  `NULL`: the one row per identity in `grants`.
  [`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
  passes its prepared grant rows.

## Value

A data frame: the concatenated per-identity
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
frames, with a `batch` column. Timings are attached as
`attr(, "timing")`.

## Where the collapse runs

Between
[`pf_drop_self_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_drop_self_matches.md)
and
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md),
because that is the only point at which the scored pairs still exist —
the status frame keeps just the winning candidate. Collapsing is
resolved **within one grant's candidate list only**, so a per-batch
collapse is identical to a whole-file one; batching cannot change the
answer.

## Where the refinements run

With `refine` set, each batch runs, in order: the cascade,
[`pf_drop_self_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_drop_self_matches.md),
[`pf_dyad_collapse()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dyad_collapse.md),
[`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md),
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md),
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md).
Both refinements need the scored pairs, so they run in the loop for the
same reason the collapse does. The re-rank comes first so the promote
head judges the re-ranked pick. Only `MAYBE` identities are touched.
Everything that does not depend on the batch (the BMF, the ORG-TEXT IDF,
the prior run's `YES` picks) is prepared once by
[`pf_refine_config()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_refine_config.md);
each batch's own identities are left out of the prior run's evidence
before it is counted.

## Checkpoints are stamped

Every checkpoint carries a `pf_stamp` attribute recording what produced
it: reference size and column set, the normalizer signature, the pass
table, the
[`npmatch::np_config()`](https://nonprofit-open-data-collective.github.io/npmatch/reference/np_config.html),
`method`, `recover`, `self_guard`, and the shape of `dyads` with its
`dyad_config`, and, when given, the `refine` settings (which steps,
edits, mode, threshold, head, and the size of each input table, with
`grant_rows`). A run without `refine` stamps exactly as before it
existed, so its checkpoints stay valid. On resume the stamp must match
this call or `pf_run_batches()` stops.

This guards a specific silent failure, measured in
`dev/REFIT-1K-FINDINGS.md` §3a: calling
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
twice on one directory, first with `policy = "query"` and then with
`policy = "operating"`, returned **identical EINs both times** — every
batch came off disk and the changed config was never applied. Nothing in
the output distinguishes that from a real run. A wasted recomputation
costs hours; an unnoticed stale one costs the result.

Checkpoints written before stamping existed carry no stamp and cannot be
verified, so they are refused for the same reason. To recompute and
overwrite, pass `resume = FALSE`; to start clean, delete `dir`.
