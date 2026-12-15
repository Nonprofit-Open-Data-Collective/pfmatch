# Address anchors from the YES matches of a run

One row per (address key, EIN) that some identity cleared `YES` to, for
rule E1 of
[`pf_rerank_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_rerank_maybe.md).
Because the identities being re-ranked are `MAYBE`, an identity never
anchors itself.

## Usage

``` r
pf_address_anchors(m)
```

## Arguments

- m:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

## Value

A data frame with `key`
([`pf_anchor_key()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_anchor_key.md)),
`ein` and `n_ids` (distinct YES grants at that key that matched that
EIN).
