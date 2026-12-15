# Deal a drawn round out to labelers, with a blinded overlap

Takes the frame
[`pf_round_sample()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_round_sample.md)
drew and assigns every case to a shard, dealing round-robin *within*
stratum so each shard carries the same stratum mix. A fraction of cases
is dealt to a second shard as well; those are the overlap, and
inter-labeler agreement on them
([`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md))
is the cheapest available read on whether the round's truth is worth
anything.

## Usage

``` r
pf_truth_shards(
  draw,
  k = 8L,
  overlap = 0.1,
  seed = NULL,
  labelers = NULL,
  population = NULL,
  require_population = TRUE,
  verbose = TRUE
)
```

## Arguments

- draw:

  The frame from
  [`pf_round_sample()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_round_sample.md),
  a path to a CSV of it, or a character vector of `grant_id`s.

- k:

  Number of shards. Mostly this divides by labeler capacity – 6-8 shards
  of 50-60 cases is a working size – but it is not free of the
  statistics: `k` multiplies the overlap the per-labeler cut needs,
  because each labeler only sees `overlap * n / k` of it. Stage 1 went
  to five labelers rather than eight for that reason
  (`dev/ADJUDICATION-PREREQS.md` 6b.6), trading 92 cases a labeler for
  an overlap that clears `min_n`.

- overlap:

  Fraction of cases dealt to a second shard as well. Default `0.1`. `0`
  turns the agreement read off, which is worth doing deliberately rather
  than by default. Size it against
  [`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)'s
  `min_n` rather than by taste: the per-labeler cut needs
  `overlap * n / k >= min_n / 2` cases on every shard, so 400 cases over
  8 labelers need `0.2` and over 5 need `0.15`. The deal prints what
  each labeler got and says when it is short.

- seed:

  Required. Recorded on the result.

- labelers:

  Optional character vector of length `k` naming who gets each shard,
  and **required to be distinct** when there is an overlap: two shards
  under one name make the overlap between them unreadable, since
  [`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)
  needs two different names on a case and
  [`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md)
  refuses one labeler answering a case twice. When given, it is written
  onto the key and the templates, and
  [`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md)
  refuses a shard that comes back under a name the key did not deal it
  to. When absent, a stamp is still required of the returned rows and
  what arrived is reported rather than checked. Naming them is a
  **re-stamp, not a redeal**: `labelers` decorates an assignment the
  seed already fixed, so a round dealt without one can be re-dealt with
  one and nothing moves.

- population:

  The fingerprint these ids are valid in. Taken from
  `attr(draw, "population")` when the draw still carries it.

- require_population:

  Set `FALSE` only for a dry run whose labels will be thrown away.

- verbose:

  Print the allocation.

## Value

A data frame of one row per (case, shard) – so an overlap case has two –
carrying `grant_id`, `stratum`, `shard`, `labeler`, `overlap` and
`primary`, classed `pf_shards`. Attributes: `population`, `frame_id` and
`normalizer` (all carried from the draw, `NA` where it did not record
one), `seed`, `k`, `overlap_n`, `sizes`.

## Why round-robin within stratum, and not a split of the row order

A contiguous split hands one labeler the strata that happen to sort
first. If that labeler is weaker – a different model, a different day, a
prompt that drifted – the weakness arrives as a *stratum* effect, and a
stratum effect is exactly what the round is being run to measure.
Dealing within stratum makes a bad labeler show up as a labeler, where
[`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)
can see it.

## The overlap is dealt on the same principle

Each shard gives up its own share of the overlap cases and the second
copies travel on a rotation of lags, so every shard both gives and
receives the same number – exactly when `k` divides the overlap, within
one otherwise. Sampling both halves uniformly, which is what this did
first, is balanced only in expectation: the 400-case stage-1 deal landed
one labeler 7 overlap cases and another 15 against an expectation of 10,
and
[`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)
reads a per-labeler cell under `min_n` as unusable – leaving only the
pooled rate, which is where a single bad labeler hides.

## What it refuses, and why each is a stop

- **No `seed`.** The same refusal as
  [`pf_round_sample()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_round_sample.md),
  for the same reason: an assignment that cannot be redealt cannot be
  audited, and these labels outlive the session that dealt them.

- **No population fingerprint.** `grant_id` is positional, and a CSV
  does not carry attributes – so a draw read back from
  `ADJ-ROUND-STAGE1.csv` has lost its fingerprint and must be given one.
  Labels dealt without it cannot be re-attached to anything later.

- **An overlap with `k = 1`.** There is no second labeler to be the
  second opinion, so the request is not a small overlap; it is none.

- **A duplicated `grant_id`.** One case in two shards by accident is the
  overlap arriving unmarked, which is the one thing it must not be.

## See also

[`pf_write_shards()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_write_shards.md)
to put it on disk blinded,
[`pf_labeler_agreement()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_labeler_agreement.md)
for what the overlap buys.

## Examples

``` r
d <- data.frame(grant_id = sprintf("R%03d", 1:60),
                stratum = rep(c("a", "b", "c"), 20))
s <- pf_truth_shards(d, k = 4, seed = 1, population = "deadbeefdeadbeef",
                     verbose = FALSE)
table(s$shard, s$stratum)
#>    
#>     a b c
#>   1 5 6 5
#>   2 5 6 6
#>   3 6 6 5
#>   4 5 5 6
```
