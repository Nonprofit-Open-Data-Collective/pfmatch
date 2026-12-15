# Re-pick a MAYBE among its own candidates

Applies the model lab's re-rank edits (`data-dev/model-lab/04-rules`,
report section 7, scored in `05-score.R`) to every `MAYBE` identity of a
[`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md)
result. Only the pick moves: the tier stays `MAYBE`. Off unless called;
a fresh labelled draw decides whether to use it.

## Usage

``` r
pf_rerank_maybe(
  m,
  anchors = NULL,
  orgtext_eins = NULL,
  keys = NULL,
  edits = c("E1", "E2"),
  top_n = 10L
)
```

## Arguments

- m:

  A `pf_match` from
  [`pf_match_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_match_grants.md).

- anchors:

  Optional data frame with `key` (from
  [`pf_anchor_key()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_anchor_key.md))
  and `ein`: the YES matches of other identities in the same run,
  usually
  [`pf_address_anchors()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_address_anchors.md)`(m)`.

- orgtext_eins:

  Optional EINs that file ORG-TEXT: a character vector, or a frame with
  an `ein` column such as
  [`pf_build_org_text()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_build_org_text.md)'s.

- keys:

  Optional data frame with `id` (the identity, `result$.id`) and `key`
  ([`pf_anchor_key()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_anchor_key.md)):
  every address key the identity filed under. Added to the key built
  from the grant's own street and ZIP.

- edits:

  Which rules to apply: any of `"E1"`, `"E2"`, `"E4"`. The default
  leaves E4 off.

- top_n:

  How many non-pick candidates, by score, each rule may switch to.

## Value

`m` with `result$overall_ein`, `overall_name_y`, `overall_score` and
`overall_name_sim` rewritten where a rule fired, and two new result
columns: `rerank` (`"E1:anchor_orgtext"`, `"E2:stnum_conflict"`,
`"E2:foundation_word"`, `"E4:sibling_or_booster"`, `NA` otherwise) and
`rerank_from_ein`.

## The rules

For each `MAYBE`, the pick is compared with the `top_n` highest-scoring
non-pick candidates (the *alts*; hard-vetoed pairs are left out). The
rules are tried in this fixed order, and the first that fires decides;
within a rule the highest-scoring qualifying alt becomes the pick.
`edits` only chooses which rules are on.

- E1 (lab R1):

  an alt is address-anchored (another identity in the same run cleared
  `YES` to that EIN from the same street + ZIP key; see
  [`pf_address_anchors()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_address_anchors.md))
  **and** files ORG-TEXT. No condition on the pick. Needs both `anchors`
  and `orgtext_eins`; skipped otherwise. Lab: 41 switched, 26 right, 8
  right picks lost (net +18).

- E2, house number (lab R2):

  an alt's house number equals the grant's and the pick's conflicts with
  it. Lab: net +3 (marginal).

- E2, foundation word (lab R3):

  an alt's house number equals the grant's and the pick adds a
  foundation word (`FOUNDATION`, `FDN`, `FUND`, `ENDOWMENT`, `TRUST`)
  absent from the grant name. Lab: net +4.

- E4:

  the pick adds a sibling marker
  ([`pf_sibling_words()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_words.md))
  or a booster word (`BOOSTER(S)`, `PTA`, `PTO`, `PTSA`, `PARENT`,
  `ALUMNI`; npmatch's `kw_booster` group) absent from the grant name,
  and an alt does not. Proposed in the lab (such candidates were never
  the true EIN in 174 and 117 identities) but not part of its scorer, so
  unmeasured.

There is no score tie band: an alt anywhere in the top `top_n`
qualifies, and so does every alt tied with the `top_n`-th on score (pair
scores tie often; without this the cut falls on row order). E4 is off by
default (`edits = c("E1", "E2")` reproduces the lab's scorer); on the
first locked holdout it fired 5 times that the lab never measured.

House numbers are the leading number of the normalised street (the box
number for a PO box), read from the pairs' `street_norm_x` /
`street_norm_y` as the lab's `stnum_state` was, falling back to
`street_x` / `street_y` and then the grants' `recip_street`. "Adds a
word" means the word is in the candidate name and not in the grant name.

For E1 an identity is anchored if ANY of its address keys carries the
anchor, as in the lab, where an identity's keys came from all of its
grant rows. Pass those in `keys` when the identity filed under more than
one address; by default the key is built from the grant's own street and
ZIP.
