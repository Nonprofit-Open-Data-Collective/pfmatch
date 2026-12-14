# pfmatch model lab: plan and problem card

> **2026-12-14:** this is the round-1 problem card, kept as the record of how
> the lab started. The standing method (labels, samples, holdouts, shipping
> form) and the stage-by-stage plan now live in `dev/DEVELOPMENT-PLAN.md`
> Part A (§A3 method, §A5 next steps). The decision costs and deployment
> constraints below still apply.

*Started 2026-12-13 under `dev/REFINEMENT-LAB-FRAMEWORK.md` (pfmatch copy of the
canonical npmatch note). Tier 1 (foundation) plus a first tier-2 experiment.
Modeled on `../npmatch/data-dev/model-lab/` (same contract, same file names).*

## 0. Problem card (Prompt 0), verified against the data

| Field | Value |
|---|---|
| Group | One deduplicated **recipient identity** of the TRI-V2 production frame (`data-dev/TRI-V2-MATCH.rds`, `status$grant_id` = `PFI-…`), i.e. all grant rows that `pf_prepare()` collapsed to one recipient. Population `cb3c78ff0f1a9546`, normalizer `v1-5e901add4a04a5d6`, reference `REF-augmented.rds` (3,880,431 rows) |
| Items | Candidate EINs from the cascade the TRI-V2 run used: `pf_staged_passes("lean", concat = TRUE)` + `pf_recovery_passes(state = TRUE)`, `recover = TRUE`, self-matches dropped. The saved run kept only the top pick, so the foundation **re-runs the cascade** on the labeled identities and keeps `attr(result, "pairs")` |
| Choose | 0 or 1 EIN. NONE is a real answer: individual payee, government / not exempt, or unfindable |
| Task registry | `pick` (group = identity, item = EIN, label = EIN equals `correct_ein`, cardinality 0-or-1, NONE allowed) |
| Baseline | The cascade's tier and pick (`status`, `ein` of the TRI-V2 frame), replayed on the re-run |
| Labels (gold) | The stage-1 round (400 MAYBE identities, `data-dev/round-stage1-labelled/`, shard 1 fable, shards 2-5 gated haiku-high / fable) and the B2 top-up (50, `data-dev/round-b2-topup-labelled/`). Read with `pf_read_truth()` and `pf_consolidate_truth()`. **Model-made with web search** (status MEASURED-vs-MODEL in `dev/PERFORMANCE-REPORT-20261106.md`); no hand labels in this frame |
| Labels (silver) | `data-dev/PF-TRUTH-V2-TRIANGULATED.csv`: 56,791 grant rows / 14,308 MAYBE+NO identities, all `ORG_FOUND`, `basis = triangulated`, `confidence = low`, made from a YES rendering at the same street+ZIP. **Positive-only and built from the cascade's own YES output**: used for a label audit, never as the headline |
| Sample design | The round is a stratified draw from the **MAYBE tier only** (strata = pass × purpose band, `data-dev/ADJ-ROUND-STAGE1.csv`), with B2 topped up. Inclusion probabilities are recoverable from the strata sizes; this first lab reports unweighted figures and says so |
| Slices to test | blocking pass (the strata); purpose bare vs stated; dollar band; repeat vs one-off recipient (`n_grants`); funder count; address present vs missing; e-file vintage |

### What the decision is, and its costs (draft: confirm with the user)

Today **every MAYBE goes to review** (`dev/ADJUDICATION-PLAN.md` §1: no safe
auto-accept exists; the ZIP5+margin rule fell from 18/18 to 72% on fresh cases).
The cascade's MAYBE pick is right 48.6% of the time on this frame (§4b of the
performance report). So the lab asks three things of each MAYBE identity:

1. **Promote**: can a subset be auto-accepted (with the cascade's pick or a
   re-pick) at the YES tier's standard? Headline: auto-accept recall at
   precision ≥ 95% (and at 98%), with Beta upper bounds. With 450 groups, 98%
   cannot be certified (rule of three needs ~150 clean accepts for 98%); the
   report says so.
2. **Re-pick**: when the correct EIN is in the list but not on top
   (`correct_rank > 1`), does a model rank it first?
3. **Abstain**: can NONE identities (17.75% of MAYBE) be routed to a reject /
   search queue rather than review?

Costs used for the utility operating point, provisional: wrong accept = 10,
review = 1, miss (a correct EIN left in review) = 0. Review capacity is not
binding (the LLM cascade prices review at well under $0.01 a case).

### Deployment constraints

- Inputs available at run time: the grant rows, the reference bundle, the
  candidate pairs, the BMF, ORG-TEXT, dyads and affiliation links. The labels
  and the triangulation anchors of *other* renderings are run-time inputs only
  if the pipeline computes them in the same run (the anchors are: they come from
  other identities' YES at the same address).
- Shipping form: rules or a demote/promote layer compiled into package code
  (framework §10, option 1).

## 1. Layout

| Folder | Owner | What |
|---|---|---|
| `00-foundation/` | main session | candidates, features, folds, eval, baseline, rule reliability |
| `01-logit/` | agent | penalized logit (hand-rolled ridge/lasso; `glmnet` is not installed on R 4.4.2) and family ablation |
| `02-choice/` | agent | conditional logit with a NONE alternative, xgboost ranker + abstain |
| `03-boosting/` | agent | xgboost pointwise, SHAP, depth sweep |
| `RESULTS.csv` | append-only | one row per (approach, variant, sample, operating point) |

## 2. Ground rules for agents

- Write only inside your own folder, plus appends to `RESULTS.csv` through
  `pf_lab_evaluate()`. Do not modify `R/`, `tests/`, `dev/`, the labels or any
  other folder. **No git commands** (other sessions share this checkout).
- R: `"C:/Program Files/R/R-4.4.2/bin/Rscript.exe"` (the only R on this
  machine). Write scripts to files; quote paths (they contain spaces). In the
  Bash tool use character classes like `[.]` rather than backslashes.
- Installed: data.table, arrow, xgboost 3.2 (new API: `xgb.DMatrix`,
  `xgb.train(params, data, nrounds)`), ranger, rpart, survival, stringdist.
  **Not installed: glmnet.** Do not install anything.
- At most 4 threads (`setDTthreads(4)`, `nthread = 4`).
- Out of fold only: fit on 4 folds, predict the 5th; thresholds chosen inside
  training folds where the method tunes them. Never use `label`, `correct_ein`,
  `verdict`, `truth_*` as features.
- Small data: ~450 groups, ~200 positives. Prefer few, stable features. Any
  mined rule needs support ≥ 15 groups.
- Report failures by `grant_id`, with names, so a person can read them.
