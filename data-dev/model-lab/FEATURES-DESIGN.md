# Feature design (Prompt 1): npmatch's lab features, replicated for pfmatch

*2026-12-13. Library: `00-foundation/features.R`; dictionary: `00-foundation/features.csv`.
Source of the port: `../npmatch/data-dev/model-lab/00-foundation/features.R`
(193 built features in 15 families) and `../npmatch/dev/MODEL-FEATURES.md`.*

pfmatch calls the same npmatch cascade, so the candidate pairs carry the same 73
columns as npmatch's (`name_key_x/y`, `name_nums_*`, `street_norm_*`, `geo_*`,
`addr_*`, `veto_reason`, ...). Everything defined on the pair table ports
unchanged. What does not port is what npmatch read from **matchdb** (variant
class, layer, place flags, clusters) and from **SAM** (the query side). Those are
replaced by what pfmatch has instead.

## Family by family

| npmatch family | pfmatch | What changed and why |
|---|---|---|
| A name tokens (22) | **ported** | IDF from the REF-augmented bundle's `token_idf` instead of matchdb's |
| B keywords (18) | **ported** | same lexicon; arm/sibling shapes added in P |
| C numbers (6) | **ported** | |
| D distances (11) | **ported, 10** | `sim_url_x_y` dropped: a 990-PF grant row has no recipient URL |
| E form (10) | **ported** | `dba_x` here is pfmatch's alternate rendering of the recipient (e.g. the raw `(220) …` line), not a SAM DBA |
| F provenance (11) | **rebuilt, 9** | REF-augmented has no `variant_class`, and `active` is NA on every row. Kept: EIN-level row/name/city counts, any-exact-name, any-city. New: matched row = BMF legal name; grant name = BMF legal name; mail-only / PO box. Activity moves to K (`bmf_last_year`) |
| G address (17) | **ported** | |
| H place (10) | **rebuilt, 4** | no matchdb place table; crowding is counted directly on the whole reference (distinct EINs and names at the matched row's street_key + ZIP5). CMRA / care-of / bank-trust / agent-churn flags not built |
| I rarity (7) | **ported** | name_freq and IDF from the bundle |
| J competition (11) | **ported, 12** | npmatch's legal-vs-alias split (`q_other_legal_exact`) becomes "another candidate has an exact-name row while this one has none"; added `q_n_close` (npmatch's 0.05 tie band, the "second close candidate is fatal" finding of the performance report) and same-ZIP count. Cluster family size moves to P6 |
| K BMF (15) | **ported, 16** | same NCCS unified BMF file (read from `../npmatch/data-raw/`), plus log assets |
| L SAM (22) | **replaced by Q (19)** | the query side is a grant identity: filer-declared recipient type, person / government / foreign flags, number of grants, funders, dollars, years, renderings, purpose stated, relationship disclosed; and cross-checks of the declared status against the candidate's BMF foundation code |
| M clusters (8) | **replaced by P6** | no matchdb clusters; pfmatch has dyads (`PF-DYADS-UNIFIED.rds`) and Schedule A/R links (`AFFIL-LINKS.rds`) |
| N rule outputs (16) | **ported** | |
| V vetoes (9) | **ported** | cross-checked against `../npmatch/R/veto.R` in the build log |

## pfmatch-only families (P), from the framework's draft problem card

| Sub-family | Features | Rationale and source |
|---|---|---|
| P1 funder–recipient relationship | `fr_same_funder_yes`, `fr_same_funder_any`, `fr_funder_has_yes`, `fr_grantee_prior` | The same funder granting to this EIN under another rendering, and other funders' grants to it (the grantee prior of `dev/FEATURE-ENGINEERING.md`: AUC 0.877 when it fires). Built from **other identities'** YES picks in the TRI-V2 frame, so an identity never feeds itself. The frame is drawn by address group, not by filer, so funder repeat is partial |
| P1b address anchors | `fr_addr_anchor`, `q_addr_anchor_eins` | A YES identity at the same street+ZIP that matched this EIN: the triangulation anchor, used as a **feature**. This is exactly how the silver labels were made, so silver labels may never be used to evaluate a model with these features |
| P2 purpose vs mission | `pur_cov`, `pur_cov_missing`, `txt_*`, `ntee_funder_eq` | `pf_purpose_coverage()` of the grant purpose in the candidate's mission / program / NTEE text (ORG-TEXT-BUNDLE), IDF over the whole bundle. `dev/PURPOSE-MATCH-FINDINGS.md`: weak globally, useful inside ties. Funder–candidate NTEE agreement is a weak prior (`dev/FUNDER-PROFILE-FINDINGS.md`: concentration ~at chance) and is kept as one atom |
| P3 amount vs size | `amt_vs_rev`, `amt_gt_rev`, `amt_vs_rev_missing` | A grant larger than the candidate's annual revenue is unusual for a tiny namesake |
| P4 funder's own address | `fd_grant_at_funder_zip`, `fd_grant_at_funder_street`, `fd_cand_at_funder_street`, `fd_funder_linked` | Pass-through and related-party grants: the grant address is the foundation's own (BMF address of `EIN2`), or the candidate sits at it, or Schedule A/R links funder and candidate |
| P5 arms and siblings | `arm_state`, `arm_core_eq`, `q_core_twin`, `q_core_arm_mix`, `sib_added` | `pf_is_arm()` / `pf_arm_core()` (R/affiliation.R) and `pf_sibling_words()` (R/sibling.R). The dominant MAYBE error is entity vs its own foundation (`dev/ADJUDICATION-PLAN.md`). `is_arm` alone is not negative (AUC 0.47); the interaction with "an operating twin is in the list" is the one to test |
| P6 dyads and links | `dy_in_q`, `dy_subst_in_q`, `af_link_in_q` | The candidate forms a dyad / Schedule A/R link with another candidate of the same identity (the cluster role npmatch's M family played) |
| Q recipient-type cues | `g_looks_personal`, `g_flag_individual`, `g_flag_government`, `g_is_foreign`, `g_rtype`, `x_*_declared_*` | 17.75% of the MAYBE tier has no exempt organisation (performance report §4b). These are group-level and feed the NONE / reject decision |

## Rejected or deferred

- npmatch's `[later]` items stay deferred (stems, synonyms, embeddings, learned
  lexicon, year in name, geodistance).
- matchdb place flags, clusters, variant class, layer: no counterpart for
  REF-augmented. A matchdb-tier rerun would restore them.
- Funder NTEE *profile* with an entropy gate: measured at chance in
  `dev/FUNDER-PROFILE-FINDINGS.md`; only the single NTEE atom is kept.
- The NB sector classifier on purpose text: measured to degrade ranking
  (`dev/FEATURE-ENGINEERING.md` §3); not built.

## Domain rules (measured in `00-foundation/RULE-RELIABILITY.csv`)

Each rule is a binary condition over the features. The foundation measures how
often it fires and how often it fires on the true EIN; severity is not decided here.

| Kind | Rules |
|---|---|
| Hard veto (npmatch) | number, ordinal, direction, forprofit |
| Soft / opt-in (npmatch) | affiliate suffix, government, legal form, Roman |
| Demote candidates (pfmatch) | foundation word only on the candidate; arm only on the candidate; arm only on the candidate while an operating twin is in the list; sibling marker added; state conflict; another candidate has the exact name; candidate sits at the funder's address |
| Support candidates (pfmatch) | same funder chose this EIN elsewhere; address anchor; grantee prior; exact name + ZIP; grant name = BMF legal name; purpose coverage ≥ 0.5 |
| Route (group level) | individual payee, government, foreign: candidates for straight-to-NO |

## Leakage audit

- `label`, `verdict`, `correct_ein`, `wrong_ein`, `confidence`, `basis` are never features.
- The labelers saw the cascade's top candidate and its score: the gold labels are
  **not independent** of the rule score. A model that only re-weights the rule
  score is partly echoing what the labelers were shown. The labelers also
  searched the web, so the echo is partial.
- P1 / P1b read other identities' **frozen** YES picks. Gold identities are all
  frozen MAYBE, so none feeds its own feature.
- The silver labels are built from the same anchors as P1b: never evaluate on
  silver with P1b in the model.
- `rule_tier`, `rule_pick` (current replay) are the system's own decision; using
  them as inputs makes a model a rule imitator, and agents must say so.
