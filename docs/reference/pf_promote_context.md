# External tables for the promote head

Gathers, for one
[`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md)
result, every table outside the match that the promote head's features
read, restricted to what that result needs. The output goes to
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md).
The features are the model lab's
(`data-dev/model-lab/00-foundation/features.R`, ported unchanged into
`R/promote-features.R`), and so are these inputs: each one below says
where the lab took it from. Leaving an optional input out does not stop
the head from running, but its features are then set as if nothing were
found, which is not how the head was trained, so its probabilities move.

## Usage

``` r
pf_promote_context(
  m,
  ref,
  bmf,
  orgtext = NULL,
  affil = NULL,
  dyads = NULL,
  frame = NULL,
  grants = NULL,
  verbose = TRUE
)
```

## Arguments

- m:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md)
  (its `result` must carry the `pairs` attribute, as every cascade
  result does).

- ref:

  The reference bundle `m` was matched against (a list with `reference`,
  `token_idf` and `name_freq`, as
  [`pf_build_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_reference.md)
  or
  [`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md)
  returns; the lab used `data-dev/REF-augmented.rds`). It must be the
  same object, in the same row order, because the pairs point into it by
  row (`.y`). Read: the rows of the candidate EINs (names, city, street
  key, PO box / mail-only / placeholder flags), the number of EINs and
  names at each candidate address across the whole reference, the token
  IDF and the name frequencies.

- bmf:

  The NCCS unified BMF: a path to `bmf_unified_geocoded.csv` (the lab's
  `../npmatch/data-raw/bmf_unified_geocoded.csv`) or a data frame with
  its columns `ein`, `org_name_raw`, `dba_name_raw`,
  `in_care_of_name_raw`, `subsection_code`, `ruling_date`,
  `group_exemption_number`, `affiliation_code`, `foundation_code`,
  `ntee_code_clean`, `revenue_amount`, `asset_amount`,
  `filing_requirement_code`, `first_year_in_bmf`, `last_year_in_bmf`,
  `org_addr_state`, `org_addr_zip`, `org_addr_full`. Kept for the
  candidate EINs, the funders (`EIN2`) and the filers (`ORG_EIN`), one
  row per EIN (the latest `last_year_in_bmf`).

- orgtext:

  Optional ORG-TEXT bundle
  ([`pf_build_org_text()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_org_text.md);
  the lab's `data-dev/ORG-TEXT-BUNDLE.rds`), a path or a data frame with
  `ein`, `all_text`, `mission`, `prog_all`, `has_mission`,
  `has_program`, `n_programs`. Gives purpose-versus-mission coverage
  (with token IDF taken over the whole bundle, so pass all of it, not a
  slice) and the text-presence features. `NULL`: no candidate files
  text.

- affil:

  Optional Schedule A/R affiliation links
  ([`pf_build_affiliation_links()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_affiliation_links.md);
  the lab's `data-dev/AFFIL-LINKS.rds`), a path or a data frame with EIN
  columns `a` and `b`. `NULL`: no links.

- dyads:

  Optional dyad table
  ([`pf_build_dyads()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_dyads.md);
  the lab's `data-dev/PF-DYADS-UNIFIED.rds`), a path or a data frame
  with `ein_a`, `ein_b`, `dyad_class`. `NULL`: no dyads.

- frame:

  Optional prior run whose `YES` picks give the funder and address
  lookups (`fr_same_funder_*`, `fr_grantee_prior`, `fr_addr_anchor`): a
  list with grant-level `grants` (`EIN2`, `status`, `ein`, an identity
  id `recipient_uid` or `recipient_id`, and `key` or `recip_street` +
  `recip_zip5`), and optionally an identity-level `status` with
  `grant_id`, `recipient_uid`, `status` and `ein` (the lab's
  `data-dev/TRI-V2-MATCH.rds` has both, and then the identity-level
  status decides). Identities of `m` are left out of it, as the lab left
  the scored identities out of the TRI-V2 frame. `NULL` (the default):
  the `YES` identities of `m` itself, which never include the `MAYBE`
  identities being promoted, so no identity is its own evidence.

- grants:

  Optional grant rows of the identities in `m` (for example
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md)`$grants`),
  carrying the identity id in `recipient_id`. The group features (number
  of grants, funders, years, dollars, purpose text, funders' addresses)
  are read from every grant row of the identity, as in the lab. `NULL`:
  `m$grants`, which holds one representative row per identity when `m`
  was matched on
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md)`$recipients`,
  so the counts are 1 and only that row's funder and purpose are seen.
  Also the source of the default `frame`'s funders.

- verbose:

  Print what was gathered.

## Value

A `pf_promote_context` list, for
[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
on the same `m`.

## See also

[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
