# Collapse grant rows to distinct recipient identities

The main scale lever for the full grant file. Grants repeat heavily —
the same foundation funds the same charity every year, and thousands of
foundations fund the same large charities — so matching distinct
*recipient identities* rather than grant rows removes work without
removing recall.

## Details

It can also buy recall, but only as far as the matching step lets it.
The cascade runs on **one representative row per cluster**
([`pf_recipients()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipients.md)),
and
[`pf_propagate_matches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_propagate_matches.md)
copies that one result to every member. A truncated, misspelled or
acronymic variant therefore inherits an EIN only when the representative
resolves. A poor representative takes every member down with it, and the
variants it merged contribute nothing. The variants are tried in their
own right only when
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
runs with `variant_screen = TRUE`. See
`dev/REPRESENTATIVE-NAME-NOTE.md`.

## Two levels

- `"exact"`:

  group by the normalized key `(name_key, street_key, zip5)`. A hash
  group-by; linear and safe.

- `"fuzzy"`:

  additionally cluster the *surviving distinct keys* — a much smaller
  set — within a geographic block, joining names whose Jaro-Winkler
  similarity clears `threshold`. Absorbs `ST JUDES` /
  `ST JUDE CHILDRENS RESEARCH HOSP`.

## Guarding against over-merging

Two different organizations can share an address
(`FIRST PRESBYTERIAN CHURCH` and `FIRST PRESBYTERIAN FOUNDATION` at one
Boca Raton ZIP). Fuzzy clustering therefore requires high name
similarity **and** applies npmatch's hard veto predicates — conflicting
embedded numbers, ordinals, or directions — so `LOCAL 32` never merges
with `LOCAL 45`, nor `FIRST` with `SECOND`. Inspect the result with
[`pf_dedup_report()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup_report.md)
before trusting it.
