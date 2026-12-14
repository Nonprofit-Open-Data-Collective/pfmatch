# Common brief for every paradigm agent (pfmatch model lab, round 1)

Read first: `data-dev/model-lab/LAB-PLAN.md` (ground rules, section 2),
`data-dev/model-lab/00-foundation/README.md`, `data-dev/model-lab/FEATURES-DESIGN.md`,
and `data-dev/model-lab/00-foundation/build-log.txt` (every verified number).
Project root: `C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch` (path has spaces).

## Verified facts

- 435 gold groups (identities); 15 UNRESOLVED already dropped. 354 linkable
  (ORG_FOUND), 312 recoverable (true EIN among candidates), 42 linkable but never
  retrieved, 81 NONE (NO_ORG_*). Labels are model-made (web search), not hand.
- All 435 were cascade **MAYBE** when drawn. The current pipeline replay has
  23 YES (21 right, 91.3%), 405 MAYBE, 7 NO. The cascade's pick is right on
  55.9% of linkable groups (frozen) / 58.5% (current).
- `candidates.rds` (shortlist): 74,151 rows, 219 cols; 300 of the 312 true EINs
  are in it. `candidates_full.rds`: 217,861 rows. Rank of the true EIN by rule
  score: 1:212, 2:39, 3:9, 4:9, 5:4, 6+:39.
- Folds: `folds.csv` (5, by group). No locked holdout in this round: the next
  fresh labelled draw is the holdout; say so in your verdict.
- Evaluator: `source("data-dev/model-lab/00-foundation/eval.R")`, then
  `pf_lab_evaluate(oof, label = "<your folder>", variant = "<name>", mode = "free")`
  and again with `mode = "keep_pick"`. `oof` = data.table(grant_id, ein, p), out
  of fold, EIN as in `candidates.rds$ein_d` (9 digits). Operating points: p95, p90,
  utility (c_fp = 10), reject95. Write at most ~6 variants to RESULTS.csv; use
  `write = FALSE` while exploring.
- Rule reliability (`RULE-RELIABILITY.csv`): `sib_added` and `kw_booster ==
  y_only` never fire on a true EIN but fire on 14 / 13 current picks;
  `fr_addr_anchor > 0` is 73% precise as support (156 true EINs); hard vetoes
  number/ordinal/direction never hit a true EIN; `veto_affiliate` hits 16.
- Silver (triangulated) labels agree with gold on only 40 of 117 identities:
  **do not use them**.
- Constant here (ignore): placeholder_y, dba_eq_legal_x, zip9_eq, bmf_found,
  g_is_foreign, g_has_street, geo_zip9, veto_forprofit, veto_roman.
- Factor columns: tri-states/atoms are factors; one-hot them (model.matrix) for
  xgboost / linear models.

## Environment

- R: `"C:/Program Files/R/R-4.4.2/bin/Rscript.exe"`. Write scripts to files and
  run them; never `Rscript -e` with multi-line code. In Bash, quote paths and use
  `[.]` rather than backslashes in regexes.
- Packages: data.table, xgboost 3.2 (`xgb.DMatrix`, `xgb.train(params, data,
  nrounds)`, `predict(..., predcontrib = TRUE)` for SHAP), ranger, rpart,
  survival (`clogit` for conditional logit), stringdist. **No glmnet**: use
  xgboost `booster = "gblinear"` with `alpha`/`lambda`, or hand-rolled IRLS
  ridge. Install nothing.
- At most 3 threads (`setDTthreads(3)`, `nthread = 3`). Three other agents run
  at the same time.

## Rules

- Write only in your own folder `data-dev/model-lab/<id>/`, plus RESULTS.csv via
  the evaluator. Do not touch `R/`, `dev/`, `tests/`, the labels, or other folders.
  **No git commands.**
- Out of fold only; tune inside the training folds. Never use `label`,
  `verdict`, `correct_ein`, `sample` as features. If you use `rule_pick` /
  `rule_tier`, say so (rule imitation).
- Small data: 312 positives, ~81 NONE groups. Prefer few stable features; any
  mined rule needs support >= 15 groups.
- **Report file: `REPORT.txt`** (subagents cannot write `.md`). Also
  `KEY-FEATURES.csv` (feature|rule, weight, direction, support, precision,
  plain-English description) and `oof_predictions.csv` for your best variant.
- In REPORT.txt: best variant vs both baselines at p95/p90/utility/reject95;
  top 10 features or rules; the groups your best variant gets right that the
  current cascade gets wrong and vice versa, **by grant_id with names**;
  which regions of the problem it handles well and badly (the problem map);
  an honest verdict; up to 5 proposed rules or genome diffs.
- Keep the hand-back under 300 words: verdict, headline numbers, file list.
