# pfmatch model lab, round 1: summary and problem map

*2026-12-13. Task: pick the right EIN (or NONE) for a 990-PF grant recipient that
the cascade left at MAYBE. 435 gold identities (web-labelled by a model), 5-fold
out of fold by identity. Per-agent detail: `01-logit/`, `02-choice/`,
`03-boosting/`, `04-rules/` (`REPORT.txt` in each); every row in `RESULTS.csv`.*

**Caveats on every number here.**
- There is no locked holdout. Operating-point thresholds were chosen on the same
  out-of-fold scores they are reported on. The 95% point rests on about 5–8 errors.
- The labels are model-made, and the labelers saw the cascade's top pick. That
  pick is partly echoed back.
- The next fresh labelled MAYBE draw is the holdout. Nothing ships before it.

## Headline (all 435 groups, free mode; recall = correct YES / 354 linkable)

| Approach | Uses cascade outputs? | Top-1 | YES at 95% precision (wrong) | Safe NO at 95% |
|---|---|---:|---:|---:|
| Cascade (current replay) | – | 58.5 | 23 at 91.3% (2) | 7 at 85.7% |
| 01 ridge logit, all features | yes | 76.6 | 171, recall 46.1 (8) | weak |
| 01 ridge logit, no N family / rule score | no | 74.6 | recall 39.0 | – |
| 03 xgboost, no cascade outputs (`xgb_noN`) | no | 76.3 | 166, recall 44.9 (7) | 20 |
| 03 ranger, same features | no | 73.2 | 166 | – |
| 02 pairwise ranker + abstain head | rule score only | 74.6 | 141, recall 37.9 (7) | 27 (1 wrong) |
| 02 conditional logit with NONE | rule score only | 70.3 | recall 22.6 | 10 |
| 04 cascade + mined rule edits | yes (imitation) | 66.1 (63.0 strict OOF) | 112, recall 30.2 (5) | 8 (0 wrong) |

**Keep-pick mode** (the cascade's pick is kept; the model only decides YES):
- ridge logit: 154 YES with 7 wrong at p95; 132 YES with 2 wrong at the cost-10 point;
- xgboost: 142 YES with 7 wrong at p95.

That is the safe first deployment: it promotes MAYBEs without changing any pick.

## Problem map

| Region (of 435) | Size | Cascade | Best models | Note |
|---|---:|---|---|---|
| Recoverable, the true EIN is the rule's top pick | 212 | right | right; most now promotable to YES | the bulk of the YES gain |
| Recoverable, the true EIN is ranked 2nd or lower | ~88 | wrong | ~59–71 fixed | re-picking: address anchor, house number, foundation word |
| Entity vs its own foundation / arm | ~37 | wrong | 28 fixed (logit) | arm × operating-twin interaction adds nothing (3.4% vs 3.4%) |
| Exact-name collision at another address | ~16 wrong of ~60 | 46 right | 61 right | still the largest residual error |
| Sibling / sub-unit / booster word added | 13 | wrong | fixed | `sib_added` and `kw_booster y_only` are never the true EIN (174 and 117 groups) |
| True EIN never retrieved or outside shortlist | 54 | wrong | wrong | a retrieval problem; no ranker can fix it |
| NONE: not exempt (government, school, university, library) | 39 | – | **weak** | public bodies that look like exempt namesakes get promoted |
| NONE: unfindable | 30 | – | weak | best cue is a crowded generic name (many EINs at `cmp_name` ≥ 0.9) |
| NONE: individual payee | 12 | – | partly | flags catch 7 of the 12 |

NONE-side AUC is about 0.82 (logit). At most ~25 groups go to NO at 95%: the
reject side is where the frame is weakest.

## What carries the signal

- **Family P (pfmatch-only) is the most valuable family.** Dropping it costs
  3.1 top-1 and 11.6 recall at p95. The pieces that carry it are the address
  anchor (`fr_addr_anchor`), funder history, and arms and siblings. Next come
  B keywords, J competition, K BMF and V vetoes; C, E, H and I add nothing
  measurable.
- **The models do not need the cascade's outputs.** Removing them costs ≤2
  top-1 points (logit), and boosting without them is *better* (76.3 vs 72.6).
  The rule rank anchors the model to the cascade's mistakes. So the gain is
  not just the labelers' echo of the rule score.
- **The rule score is not monotone.** Pairs at 0.7–0.8 are true 8.3% of the
  time, against 1.7% at 0.8–0.9.
- **The model family matters less than the features.** Logit, xgboost and
  ranger land within 3 points of each other.

## Proposed cascade edits (from 04-rules and the SHAP probes)

1. **E1:** prefer another candidate that is address-anchored and files ORG-TEXT
   over the rule pick. Net +18 picks; mined in 5 of 5 folds.
2. **E2:** break ties on a matching house number. Prefer a house-number match over
   a conflict, or over a candidate that only adds a foundation word. Net +7.
3. **E4:** demote candidates that add a sibling marker or a booster word. These
   have never been the true EIN.
4. **Promote rule P4:** house number equal, program text present, no rival
   anchored. 92/96 in-sample; gate it on the next draw.
5. **Route to review rather than NO:** 4+ near-tied candidates around a small
   unanchored pick, or a government flag.

## Round 2: recipient-type detectors (`05-detectors/`)

There are 20 group-level detectors (`05-detectors/detectors.R`):
- a person name, using peopleparser's org-vs-person score on the part
  before "c/o"; a person "c/o" a school;
- public school or district, public university, library, government agency;
- church; PTA state congress;
- a crowded generic name.

Cue coverage of the 81 NONE groups rose from 19 to 60. Precision when each
detector fires:
- public school: 95% (19 of 20);
- any public body: 80% (33 of 41);
- PTA state congress: 83%;
- person c/o a school: 100% (4 of 4);
- church: only 26%, because churches are usually found.

The patterns were narrowed once after reading their false alarms on these same
groups, so these figures are in-sample.

| Variant | Top-1 | YES at p95 (wrong) | Safe NO at 95% |
|---|---:|---:|---:|
| xgb_noN (round 1) | 76.3 | 166 (7) | 20 |
| xgb_noN + detectors in the pair model | 75.1 | 150 (7) | 34 |
| Group abstain head, no detectors | 76.3 | 132 (6) | 6 |
| **Group abstain head + detectors** (on xgb_noN scores) | 76.3 | 160 (8) | **62** |

- **Where they belong:** detectors go in a **group-level reject head**, not in
  the pair model.
- **Two heads together:** promote from xgb_noN and reject from the head. That
  gives 166 YES (7 wrong) plus 60 NO (3 lose a recoverable answer), with no
  overlap. In total 226 of 435 MAYBEs are decided, against 30 for the cascade.

## Next (round 3)

- **Holdout.** Draw a fresh labelled MAYBE sample as the holdout. Re-measure
  the two-head system, E1/E2/E4, and the detectors' precision on it.
- **Not-exempt bucket.** Port the public-school and person-c/o rules into the
  cascade as a "not an exempt organisation" bucket.
- **PTA state congresses.** Send them to review rather than to a namesake EIN.
- **Recall on the 54 never-retrieved groups.** This is a retrieval-pass
  question, outside the lab.

## Holdout 1 (`06-holdout/`): the round-2 system did not hold

200 fresh MAYBE identities, stratified by tier, pass and purpose; 188 labelled
(Opus 5.5 with web search; no API key for the fable labeller). Thresholds were
frozen on the 435 training groups.

| System | Top-1 | auto YES (wrong) | YES precision | NO (recoverable lost) |
|---|---:|---:|---:|---:|
| Cascade | 56.3 | 6 (2) | -- | 2 (1) |
| Cascade + re-rank R1-R3 | 64.2 | -- | -- | -- |
| xgb_noN, p95 free | 77.5 | 75 (9) | 88.0 | -- |
| xgb_noN, keep pick | -- | 57 (5) | 91.2 | -- |
| Two heads | -- | -- | -- | 18 (2), 88.9 |

- The wrong YES were truncated names (`...FOUN`, `...ASSOCIA`), a person c/o
  a college, parish/school confusions and a Salvation Army division.
- The re-rank rules held (22 right switches vs 10), and the detectors held
  (8 of 9 routes right). Both went into the package, opt-in:
  `pf_rerank_maybe()`, `pf_recipient_kind()`, `pf_not_exempt_guard()`.
  The models were not packaged.
- **Package vs lab re-rank.** The package first agreed with the lab on 178 of
  188 picks. Three causes: (1) house numbers read from raw instead of
  normalised streets; (2) only the grant's own address key, not all of the
  identity's keys; (3) ties. Pair scores tie often, and the lab had sorted
  candidates by the model's p before ranking by rule score. Its top-10 cut
  was therefore partly broken by the model, so the lab's 64.2% "rules only"
  leaned on the model. The package now keeps every alt tied with the 10th.
  It agrees on 186 of 188; the other 2 are YES/NO groups, which the package
  does not touch. Top-1 is 62.9% (63.6% with E4, now off by default). The tie
  rule was chosen after seeing holdout 1, so it is in-sample there.

## Round 3 (`08-round3/`): truncation, person c/o guard, retrain on 621

- **Truncation features** (`truncation.R`): the candidate completes a filed
  name cut at 30-40 characters. They fire on 7 of 621 groups; in all 5
  linkable ones the extending candidate is the true EIN.
- **Person c/o guard:** no YES for a person in care of a school.
- **Retrain** on gold + holdout 1 (621 groups), fixed parameters, OOF by
  group, thresholds at 95% (`TRAIN3-OOF.csv`).

## Holdout 2 (`07-holdout2/`): the promote head holds

200 fresh identities (650 excluded), 185 labelled. Scored once
(`HOLDOUT2-RESULTS.txt`).

| System | Top-1 | auto YES (wrong) | precision | error, 95% upper |
|---|---:|---:|---:|---:|
| Cascade | 61.4 | 8 (2) | 75.0 | 60.0 |
| xgb_noN, p95 free | 79.3 | 57 (3) | 94.7 | 13.0 |
| **xgb_noN_trunc, p95 free** | **80.0** | **52 (1)** | **98.1** | 8.8 |
| xgb_noN_trunc, keep pick | -- | 49 (1) | 98.0 | 9.3 |
| two heads, reject side | -- | -- | NO 20 (3 lost), 85.0 | -- |

- The one wrong YES: SOUTHERN REGIONAL TECHNICAL COLLEGE (public, labelled
  not-exempt) to its foundation. That is the entity-vs-arm convention.
- By label confidence: high 37 (0 wrong), medium 13 (1), low 2 (0).
- The truncation rule (halve non-extenders) adds nothing over the features.
- **Decision:** package the promote head (xgb_noN_trunc plus the guard) as an
  opt-in step. Do not package the reject head (85% < 95%).

## Next (round 4)

- A larger labelled draw to narrow the 8.8% error bound, and a simple random
  MAYBE draw to estimate the share of the tier it clears.
- Settle the entity-vs-foundation convention for public bodies before more
  labelling; it is the remaining error class.
- Reject head: below target on both holdouts. Needs different features, not
  a retune.
- Recall on never-retrieved groups (12 of 145 linkable on holdout 2) is a
  retrieval-pass question.

## Simple random draw (`09-random/`): clearance and precision on the tier

400 of the 22,490 MAYBE identities in TRI-V2, one stratum, seed 20261216.
Scored with the frozen head (`CLEARANCE.txt`); the 162 accepted in either
mode were labelled blind (`PRECISION.txt`).

- **Clearance:** the current cascade already clears 27 to YES; the head
  promotes **120 MAYBEs = 30.0% of the draw (95% CI 25.5-34.8)**, about
  6,700 identities. Keep pick: 113.
- **Precision, MAYBE only:** keep pick **95.4%** (108, 5 wrong, err up to
  9.5%); free 92.2% (116, 9 wrong). Re-picks alone: 83% (24, 4 wrong).
- **Error classes:** 4 of 9 are a public body credited to its support arm
  (school -> PTO, county schools -> foundation, fire dept -> friends of).
  This is the same class as holdout 2's only error. If the arm counts, keep
  pick is 98.1% and free 95.7%. The rest are sibling and chapter confusions
  (Camp Judaea, Communities In Schools chapter, a temple vs its preschool,
  CarePartners, a center vs its foundation).
- **Blunt public-body guard (in-sample):** stops 6 promotions, only 2 of them
  wrong, and misses `ELEM SCHOOL`. Not adopted.
- **Decision needed:** the entity-vs-support-arm convention for public
  bodies. It now decides whether the default mode meets 95%.

## Convention settled (2026-12-14): a public body links to its support arm

- Decided by the project owner: a grant to a public body (public school or
  system, public college, fire/police department, public library) is
  `ORG_FOUND` with its support organisation's EIN (PTO/PTA, foundation,
  "friends of", boosters); `NO_ORG_NOT_EXEMPT` only when none exists.
  Written into `dev/TRUTH-LABELING-PROTOCOL.md` and
  `dev/LLM-REVIEW-INSTRUCTIONS.md`.
- Re-read under it: holdout 2 free **52/52 (100%, err up to 5.6%)**, keep
  49/49; random draw keep pick **106/108 = 98.1% (err up to 5.7%)**, free
  111/116 = 95.7% (8.8%). The default mode now clears the 95% target on both.
- Holdout 2 split (cascade + promote, keep / free): matchable 146 -> YES 51 /
  54 with 2 wrong (both the cascade's own), right EIN among candidates 125,
  model top-1 right 117; not a nonprofit 24 -> none promoted, none sent to
  NO, all left MAYBE; unfindable 15 -> none promoted.
- Consequences: (1) training labels predate the rule and teach the model to
  avoid support arms; relabel public-body groups before round 4 and measure
  on a fresh draw. (2) `pf_not_exempt_guard()` public-school routing now
  conflicts with the rule; leave it off or limit it to `person_care_of_edu`
  until it spares support-arm candidates.

## Round 4 (`10-round4/`, `11-random2/`): relabel public bodies, retrain, fresh random draw

- **Relabel** (`10-round4/relabel-0N-*.csv`, Opus 5.5 web-search labellers):
  81 groups (every NO_ORG_NOT_EXEMPT in gold + both holdouts, plus public-body
  UNFINDABLE). 42 -> ORG_FOUND (31 EIN among candidates), 28 stay
  NOT_EXEMPT, 9 UNRESOLVED (dropped), 1 -> INDIVIDUAL. Several support orgs
  were ruled exempt after the grant year (flagged low confidence, kept).
- **Retrain** (`frame4.R`, `train4.R`): 797 groups; same features/params.
  OOF noN_trunc: 295 YES at 95.3% (t95 0.8500), keep pick 303 YES with 15
  wrong (tk 0.6787). Relabelled public-body groups: free accepts 5, all right
  (round 3 OOF: 0).
- **Fresh simple random draw** (`11-random2/`, seed 20261217, 400 of the
  MAYBE frame, disjoint from every labelled id): both heads frozen and
  scored; the 190 accepted by either labelled blind under the new rule.

| head | mode | MAYBE promoted | wrong / labelled | precision | err up95 |
|---|---|---:|---:|---:|---:|
| r3 | keep | 120 (30.0%) | 3/115 | 97.4 | 6.6 |
| r3 | free | 122 (30.5%) | 4/116 | 96.6 | 7.7 |
| **r4** | **keep** | **146 (36.5%)** | **4/138** | **97.1** | 6.5 |
| r4 | free | 135 (33.8%) | 4/128 | 96.9 | 7.0 |

- **Decision:** package r4 (`inst/extdata/promote-head`, `head.dcf`), keep
  pick stays the default. `package-check4.R` compares the package with the lab.
- No public-body errors on this draw for either head, so it does not test
  the relabelling's fix for that class directly; it shows +26 promotions at
  equal precision. Remaining errors: BMF-absent churches/foundations, sibling
  camp, chapter, society vs foundation.

## Retrieval profile (`12-retrieval/`): the matchable cases nobody matches

On the 797 round-4 groups, 692 matchable: right EIN on top 444 (64.2%), on the
shortlist below the top 142 (20.5%), **retrieved but buried** below the
shortlist 28 (4.0%, median rule rank 48: national brands and university units
fanning out to hundreds of candidates), **never retrieved** 78 (11.3%).
Of the 78: 6 EINs not in the reference, 3 out of state, 5 near-identical names
(blocking misses), 21 partly similar, 43 different names (acronyms, renames,
support organisations, PTAs filed under the state congress). **46 of the 72
with a reference row sit at the filing's own house number + ZIP5**; no blocking
pass keys on the address. Routes R1-R5 and the next steps are in
`dev/DEVELOPMENT-PLAN.md` §A4-A5.

## Retrieval routes (`12-retrieval/routes.R`, `routes2.R`): first pass

Each route proposes EINs from the reference (`REF-augmented`, 3.88M rows) for
the 799 round-4 identities; no re-match, no new labels.

| Route | Fires | New pairs / firing identity | Never-retrieved reached (of 78) | Buried reached (of 28) |
|---|---:|---:|---:|---:|
| **R1a address: house number + ZIP5** | 665 | 5.6 | **47** | 13 |
| R1a, address fan-out <= 20 EINs | 620 | 3.8 | 41 | 12 |
| R1b address + any shared name token | 535 | 0.9 | 33 | – |
| R2 acronym (same city/ZIP3) | 76 | 73 | 9 | – |
| R3 support organisation of a public body | 60 | 12 | 4 (0 beyond R1a) | – |
| R4 local-first shortlist, ZIP5 + all filed tokens | 8 | 1.0 | – | 4 |
| R1a + R2 + R3 | | | 51 | |

- **The address is a retrieval key, not an accept rule.** When the address
  yields exactly one EIN it is right 64% of the time (75% with a shared name
  token); 23-26 of those fire on NONE groups. It has to feed the ranker and
  the promote head, not decide.
- **R1a alone closes about half of the 15.3% gap**: 47 + 13 = 60 of 106
  (57%) uncapped, 53 (50%) with a fan-out cap of 20, at a few candidate pairs
  per identity (the cascade already scores hundreds).
- R3 adds nothing beyond R1a (support organisations sit at the body's
  address); R2 adds 4 at 73 pairs per identity, not worth it as built; R4's
  tight forms rescue 4 of 28.
- Not reachable by any route: 6 EINs absent from the reference, 3 out of
  state, and about 20 renamed or differently named bodies at another address
  (`Kirksville College of Osteopathic`, `Medford Leas`, `Tarrant County Comm
  Foundation`): a reference-expansion and alias problem (Phase 0b, R5).

## Address pass, end to end (`13-address/`)

`pf_recovery_passes(address = TRUE)` adds D3-address (house number + ZIP5,
capped at 20 EINs per address); the three labelled sets were re-matched and
rebuilt with it (`run.sh`), framed with the round-4 relabels and folds
(`frame5.R`) and retrained with the round-4 recipe (`train5.R`).
Comparison in `COMPARE.txt` (`compare.R`), noN_trunc, out of fold, 797 groups:

| | Round 4 | Round 5 (+address) | Router (r5 only where its pick came via the address) |
|---|---:|---:|---:|
| right EIN among candidates | 586 | **624** (+39, -1) | 624 |
| top-1 on matchable | 74.9% | 76.7% | 77.0% |
| promote, free (wrong) | 295 (14) | 304 (15) | 302 (16) |
| promote, keep pick (wrong) | 303 (15) | 291 (14) | 308 (16) |
| safe NO | 65 | 24 | – |

- **Retrieval works; acceptance barely moves.** Of the 39 newly reachable
  identities, 25 now rank first, but only 5 are promoted. They are hard cases
  and stay in MAYBE, where they feed the review layer with the right
  candidate.
- **The extra candidates cost something elsewhere.** Among groups reachable
  in both rounds, top-1 fell 516 -> 504 (address neighbours compete), and
  the reject side lost most of its safe NOs, because NONE groups now have
  plausible address candidates.
- **The cascade must not accept on the address.** With the pass on, the
  cascade itself promoted 13 address-reached picks to YES, 3 of them right
  (co-located siblings such as SACRED HEART CHURCH -> SACRED HEART CONFERENCE).
  `pf_match_grants()` now caps such picks at MAYBE.
- A one-rule router (round-5 decision only where its top pick came via the
  address pass) keeps most of both rounds' strengths, but it was designed on
  these scores and needs a fresh draw. This is the genomic-cascade pattern:
  address-reached candidates want a node of their own, not a mixed model.

## Node probe, retrospective test (`14-probe/`)

A fixed generic ensemble (xgboost, ranger, linear booster; no tuning) run on
five moments of lab history, with a decision rule registered before the run
(`probe.R` header). **Failed: 3 of 5 calls matched hindsight (bar: 4).**
Headroom and the learning curve behaved as hoped (M1 accept node: +32 points
of groups at 95%, where search later paid; M5 detectors: inside the interval;
M4: the only rising curve, where labels were the lever). The reachability rule
(95% *lower bound*) declared every node unreachable, including M1, and
overrode the rest; the disagreement count flagged nodes indiscriminately; and
node-only ensembles at 50-70 groups scored below the parent head. Revisions
and the next test are in `dev/GENOMIC-CASCADE.md` section 9b.

## Node probe, second test (`15-probe2/`)

The revised probe (no reachability gate; partial pooling at small nodes; a
blind subagent read in place of the shared-error count) was tested on twelve
**planted** moments built from the round-4 frame. The 797 groups were split
into a probe sample and a label reserve. Each moment hid half the labels, a
feature family or a better model. An oracle then measured each lever's real
vol95 gain. The rule was pre-registered in `dev/GENOMIC-CASCADE.md` section 9c.

**Failed: 6 of 12 (bar 10).** A constant "buy labels" rule scores 7.

- **Labels are the lever at this size.** Doubling about 400 groups to 800
  added 10–14 points of vol95 at most pick moments. The probe's learning
  curve missed three of these by tenths of a point.
- **Headroom is reliable only when large.** It caught the +42-point case;
  elsewhere its interval was about 20 points wide.
- **vol95 is lumpy at 400 groups.** It moves when the ninth error crosses the
  cut-off. Restoring a hidden family *lowered* it in 5 of 7 moments, so the
  oracle's small gains are noise as well.
- **Reads found errors the model should have caught.** HAVE was 11–14 of 20:
  same-name candidates in the wrong city or state, and no "none" pick when
  the right EIN was absent. RECORD was almost never found. The registered
  rule sent these to STOP; they point to search or labels.
- **Label leads for an audit:**
  - national NAACP labelled unfindable;
  - Kirk Highlander Foundation and PTA Hawaii Congress at the filed address,
    labelled unfindable;
  - public universities labelled reject although their foundation is a
    candidate;
  - Salvation Army Indiana Division at the exact filed street.

## Yardstick re-scoring (`15-probe2/rescore.R`, `yard.R`)

Every score table behind the twelve moments was rebuilt (it reproduced 9c
exactly) and scored on five metrics. Each comparison used a paired group
bootstrap, and a gain counted only if its 90% interval excluded 0.
Pre-declared in `dev/GENOMIC-CASCADE.md` section 9d.

- **No cut-off metric resolves small gains at ~400 groups.** Paired SE of a
  lever gain: vol95 6.3 points, bootstrap-averaged vol95 4.2, U95 4.4. Seeing
  +3 points of accept volume would need about 1,700 groups per comparison.
- **The ranking metric** (top-1 among findable groups; AUC for rejects) is the
  most sensitive: 9 of 31 lever gains were significant, against 1 for vol95.
  Use it to compare models and structures. Report bv95 and utility with
  intervals.
- **Most of 9c's hindsight was noise.** Under significance, 8–10 of 12
  moments become "nothing measurable" on the volume metrics. Only the large
  search case (moment 2) and the half-label case (moment 4) hold.
- **Restoring a hidden family** neither significantly hurt nor helped on any
  metric. The value of a feature family can't be measured at this size.
