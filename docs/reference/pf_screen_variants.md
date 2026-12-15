# Screen every spelling of a multi-variant cluster

The cascade matches one representative per cluster
([`pf_recipients()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipients.md))
and copies that result to every member. When the representative fails,
the cluster's other spellings, which are often exact BMF names, are
never tried. This runs the exact-name passes of stage A on **every other
distinct spelling** of each multi-variant cluster and folds what they
find back into the identity's result.

## Usage

``` r
pf_screen_variants(
  grants,
  status,
  ref,
  scope = c("unresolved", "all"),
  dir = NULL,
  batch_size = 25000L,
  config = npmatch::np_config(),
  method = "hier",
  resume = TRUE,
  verbose = TRUE
)
```

## Arguments

- grants:

  Every grant row, deduplicated: `pf_prepare()$grants`.

- status:

  The identity-level status frame from
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md).

- ref:

  A reference bundle from
  [`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md).

- scope:

  `"unresolved"` (default) screens identities whose main result is `NO`
  or `MAYBE`. `"all"` screens `YES` identities too, which can only turn
  them into `MAYBE`: it is an audit of the dedup, not a recall pass.

- dir:

  Checkpoint directory for the variant batches, or `NULL` for a
  temporary one.

- batch_size:

  Variants per checkpoint.

- config, method:

  Passed to
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md).

- resume:

  Passed to
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md).

- verbose:

  Print a summary.

## Value

`status`, with the decisions applied and five columns added:
`variant_screen` (`NA` when the identity was not screened), `variant_n`
(spellings screened), `variant_eins` (the distinct EINs they resolved
to, `;`-separated), `variant_name` (the spelling the reported EIN came
from, when it came from a variant) and `status_main` (the result before
the screen).

## Why the exact passes, and not a name screen

`dev/REPRESENTATIVE-NAME-NOTE.md` offers two cheap shapes: screen the
variants' names against the reference's names within the state (option
3), or run pass A on every variant (option 4). This is option 4. Pass A
is already a name lookup within ZIP5 and state (`A1`-`A5`), so it finds
what the name screen would find, and it goes on to score and tier the
candidate with the same comparator, vetoes and thresholds as the main
cascade. A name screen would only hand back candidates, which then need
that scoring anyway, and it would be a second matching path to keep in
step with the first. Here the variants simply go through
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
with the stage-A pass list, so they inherit its checkpointing and run
stamps.

## How the results combine

Only a variant that comes back `YES` counts. For each screened identity
the EINs those variants resolved to are pooled, together with the main
result's EIN when the main result is itself `YES`:

- no variant resolves:

  the main result stands (`variant_screen = "none"`).

- every resolution names one EIN:

  the identity becomes `YES` on that EIN (`"resolved"`), or stays `YES`
  if it already was (`"agree"`).

- they name different EINs:

  the identity becomes `MAYBE` (`"conflict"`), keeping the EIN that most
  grant rows resolved to. A disagreement is the signature of an
  over-merged cluster or of sibling entities, which is a question for
  review, not for a rule.

A `MAYBE` main result's candidate is not counted as a resolution: it did
not clear the cascade, and the MAYBE audit found it wrong 46% of the
time.
