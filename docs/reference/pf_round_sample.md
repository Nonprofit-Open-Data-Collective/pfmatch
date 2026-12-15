# Draw a stratified labelling round

Builds the case frame for `ADJUDICATION-PREREQS.md` T1 and draws a
reproducible stratified sample from it.

## Usage

``` r
pf_round_sample(
  x,
  n = 1000L,
  tiers = "MAYBE",
  by = c("tier", "pass"),
  oversample = NULL,
  extra = NULL,
  stage = "stage1",
  seed = NULL,
  grants = NULL,
  require_population = TRUE,
  verbose = TRUE
)
```

## Arguments

- x:

  A `pf_match`, or a
  [`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)-shaped
  data frame, or a list with a `status` component holding one (how the
  production runs on disk are serialized). From a status frame the case
  features are read off its own `match_pass`, `margin` and `n_close`
  columns; note that
  [`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
  rounds `margin` to three decimals, so a `pf_match` gives the unrounded
  value and a status frame the rounded one.

- n:

  Target size. §6b.2: 250–300 per arm is what a "high-confidence
  precision ≥ 95%, lower bound ≥ 90%" claim costs, so 1,000 over four
  arms.

- tiers:

  Which tiers to draw from. Default `"MAYBE"`.

- by:

  Case-feature columns to stratify on. Must exist in the frame. Measured
  on the real frame (§6b.5), `tier · pass · purpose` is as fine as a
  400-case stage 1 can carry; §6b.3's full five-way cross leaves 54 of
  141 cells with less than one case.

- oversample:

  Named list of `column = floor`: logical columns whose `TRUE`
  population is drawn up to at least `floor` cases. For the T8 flags and
  T7 shapes, which do not arrive by chance. Both flags compare the pick
  to the runner-up, so they can only be supplied from a pair-complete
  run.

- extra:

  Optional frame keyed by `grant_id` with further case features (the
  flags, a purpose band, a dollar band) to join before drawing.

- stage:

  Label recorded on every row, for the staged design.

- seed:

  Required. Recorded on the result.

- grants:

  Grant frame to fingerprint, when `x` does not carry one.

- require_population:

  Stop when the frame cannot be fingerprinted.

- verbose:

  Print the allocation.

## Value

A data frame of one row per drawn case: `grant_id`, `stratum`, `stage`,
plus the `by` columns and anything from `extra`. Carries
`attr(, "population")`, `attr(, "frame_id")`, `attr(, "normalizer")`,
`attr(, "seed")`, `attr(, "allocation")`, `attr(, "frame_size")` and
`attr(, "oversample")` — the last a frame of `column`, `floor` and
`realized`, which differ whenever one floor's draw already satisfied
another's.

## What it refuses, and why each is a stop

- **No `seed`.** A round that cannot be redrawn cannot be audited, and
  the labels outlive the session that drew them.

- **A frame that cannot be fingerprinted**, unless
  `require_population = FALSE`. See below.

- **A `by` column that is not in the frame**, or that is present but
  entirely `NA`. Reading an absent column gives `NULL`, and either way
  every case lands in one cell: an unstratified draw that reports
  strata.

- **`n` larger than the population**, or an `oversample` floor larger
  than the population it names. Silently returning fewer cases turns a
  power calculation into a wish — §6b.2 sizes the round from the cell
  that has to separate, so a short cell is the one thing that must not
  pass unnoticed.

## Why the fingerprint is required rather than recorded

`grant_id` is positional. The same id denotes a different grant in
another grant vintage, and names agree on **0%** of ids joined across
the two known vintages
([`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)).
Labels are the expensive part and they outlive the frame, so an
unfingerprintable frame is a stop: its labels could never be re-attached
to a grant. `require_population = FALSE` is for a dry run whose labels
will be thrown away — the archived GT extracts have no `OBJECTID` and
are the case it exists for.

## Why a population is not enough on its own

The population fingerprints the grant *file*, and a label also has to
name an organisation within it. Identity ids used to be `R<k>` —
positions among the deduplicated recipients — so they were local to the
run: rebuilding one population after a normalizer change merged 682
duplicates and renumbered everything downstream, leaving the population
identical (`cb3c78ff0f1a9546` both times) while `R10000` moved from
`Childrens Guardian` to `CONGREGATION ATERES YESHAYA`. A label from the
first run passed the population check against the second and attached to
the wrong organisation.

[`pf_identity_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_identity_id.md)
replaced that: an id is now a hash of the identity's own dedup key, so
an id that matches names the same organisation by construction and one
whose identity changed is **absent** rather than wrong. A frame still
carries
[`pf_frame_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_frame_id.md)
as `attr(, "frame_id")`, which fingerprints the whole id-to-name pairing
— a cheap check that two artifacts are the same run, and the thing that
catches a frame built before the ids were content-derived.

## Why the normalizer is recorded but not required

The population says which grant file these ids mean something in. It
does not say which normalizer produced the `tier` and `pass` the draw
stratifies on, and those move with it: rematching one population under
npnormalize 0.1.9 gave 23,340 `MAYBE` identities where 0.1.6 gave
24,107, which is a different frame and so a different draw. The
signature is therefore recorded as `attr(, "normalizer")`, taken from
the run stamp
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
leaves on the status frame.

It is recorded rather than required because the two failures are not the
same size. An unfingerprinted population makes the labels unattachable
to any grant, so they are worthless – hence a stop. An unstamped
normalizer leaves the labels perfectly attachable; what it costs is the
ability to show that this draw's strata could be redrawn, which is a
weaker claim and a recoverable one. `NA` is reported where the frame
predates stamping, and is never filled in from the installed signature:
that would assert the frame was matched under whatever happens to be
installed at draw time, which is the one thing it cannot be known to
have been.

## See also

[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md)
for scoring the round once it comes back.

## Examples

``` r
if (FALSE) { # \dontrun{
r <- pf_round_sample(m, n = 400, by = c("tier", "pass", "purpose_band"),
                     extra = features, stage = "stage1", seed = 20261102)
attr(r, "allocation")
} # }
```
