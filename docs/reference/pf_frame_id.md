# Fingerprint the identity numbering of a run

[`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)
fingerprints the grant *file*. This fingerprints the *run*, and the two
are not substitutes.

## Usage

``` r
pf_frame_id(status)
```

## Arguments

- status:

  A
  [`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)-shaped
  frame, or a list with a `status` component holding one.

## Value

A 16-character hash of the `grant_id`-to-recipient-name pairing, lightly
normalized so that case and spacing do not move it.

## What it is for

Identity ids used to be `R<k>`, a position among the deduplicated
recipients, so the numbering was local to the run. Rebuilding the same
grant population under npnormalize 0.1.9 merged 682 duplicate identities
and renumbered everything after the first merge: joined on `grant_id`
across the two runs the recipient names did not agree at all
(`Childrens Guardian` against `CONGREGATION ATERES YESHAYA`), while
joined on the recipient name the tier was unchanged on 97.5% of
identities. The population fingerprint was **identical** across both —
`cb3c78ff0f1a9546` — because the grants really were the same file, so a
label from the first run passed every check available and attached to a
different organisation.

[`pf_identity_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_identity_id.md)
fixed that at the source, and this remains for the two jobs it still
does: telling cheaply whether two artifacts are the same run, and
catching a frame or draw built **before** the ids were content-derived,
whose `R<k>` ids will re-attach silently and wrongly. A frame whose ids
are not `PFI-`/`PFX-` shaped is that case.

## See also

[`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)
for the grant file,
[`pf_round_sample()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_round_sample.md)
which records both on a draw.

## Examples

``` r
st <- data.frame(grant_id = c("R1", "R2"), recip_name = c("A ORG", "B ORG"))
pf_frame_id(st)
#> [1] "affa9f203af86c99"
```
