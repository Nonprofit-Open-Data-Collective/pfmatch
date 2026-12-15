# Deduplicate grant recipients

Deduplicate grant recipients

## Usage

``` r
pf_dedup(
  grants,
  method = c("exact", "fuzzy"),
  threshold = 0.92,
  max_block = 2000L,
  verbose = TRUE,
  chain_guard = FALSE
)
```

## Arguments

- grants:

  A prepared frame from
  [`pf_prepare_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare_grants.md).

- method:

  `"exact"` or `"fuzzy"` (fuzzy implies exact first).

- threshold:

  Jaro-Winkler similarity required to join two names in the same
  geographic block. Default 0.92.

- max_block:

  Blocks larger than this are compared exactly only, not fuzzily — a
  guard against a quadratic blow-up on a huge shared ZIP.

- verbose:

  Print the collapse ratio.

- chain_guard:

  Fuzzy only. Single linkage chains: on the TY2021-2024 file 41
  different "CINCINNATI ..." organisations joined one cluster, each
  within 0.08 of a neighbour but not of each other. With
  `chain_guard = TRUE` every member must also clear `threshold` against
  its cluster's **anchor**, the member key with the most grant rows;
  members that do not are detached, the joins between the two sides are
  dropped, and the components are rebuilt, up to five rounds. Off by
  default: it changes the identities, and so the `recipient_id`s, of
  every cluster it splits.

## Value

`grants` with four columns added: `recipient_id` (the identity's stable,
content-derived id — the key the cascade and every label use; see
[`pf_identity_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_identity_id.md)),
`recipient_key` (the canonical dedup key it hashes), `recipient_uid` (an
integer position, kept for cheap within-run grouping and **not** safe to
key a label on) and `recipient_n` (how many grant rows share the
identity).
