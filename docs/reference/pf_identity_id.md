# The stable id of a recipient identity

Hashes an identity's canonical dedup key into the id the cascade, the
round and every label are keyed on.
[`pf_dedup()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup.md)
calls this; it is exported so that an id can be recomputed from a key
without re-running a match.

## Usage

``` r
pf_identity_id(key, prefix = "PFI-")
```

## Arguments

- key:

  Canonical dedup key(s) — for an identity, the lexicographically
  smallest exact key in its cluster, which is what
  [`pf_dedup()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup.md)
  records as `recipient_key`.

- prefix:

  Id prefix. `"PFI-"` for a content-identified identity;
  [`pf_dedup()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup.md)
  uses `"PFX-"` for a row with neither name nor address, which has no
  content to hash and is keyed on `OBJECTID` instead.

## Value

A character vector of ids, one per `key`.

## Why an identity is not numbered

It used to be. `R<k>` was `k = match(key, unique(key))` — a position
among the deduplicated recipients — and the fuzzy pass renumbered again
by taking each component's smallest `k`. Both depend on which rows are
present, so merging one pair of duplicates renumbers every identity
after it.

Two builds of the same grant population, the second after a normalizer
change merged 682 duplicates, measured that: joined on `R<k>` the
recipient names did not agree at all, while
[`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)
was identical both times — correctly, the grant file was the same. A
label keyed on a position passed every check that existed and attached
to a different organisation.

A content hash cannot do that. If the id matches, the key matches, so
the organisation matches by construction. If the identity's key set
changed, the id changed and the old label is **visibly absent** rather
than silently re-attached — which is the property worth having, and the
reason this is preferred over trying to keep a number stable across
rebuilds.

## See also

[`pf_frame_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_frame_id.md)
for the numbering a run used,
[`pf_population_id()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_population_id.md)
for the grant file.

## Examples

``` r
pf_identity_id(c("SMITH FAMILY\r100 MAIN ST\r59715", "OTHER\r\r"))
#> [1] "PFI-c1406100a6665a51" "PFI-8e601102462e26f0"
```
