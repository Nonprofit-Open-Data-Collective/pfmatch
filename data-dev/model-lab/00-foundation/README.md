# 00-foundation: shared inputs for the pfmatch model lab

Contract: `../LAB-PLAN.md`. Feature design: `../FEATURES-DESIGN.md`. Everything here
is read-only for the approach folders (01–04).

```r
setwd("<pfmatch root>")
library(data.table)
cand  <- readRDS("data-dev/model-lab/00-foundation/candidates.rds")   # shortlist
folds <- fread("data-dev/model-lab/00-foundation/folds.csv")
dict  <- fread("data-dev/model-lab/00-foundation/features.csv")
source("data-dev/model-lab/00-foundation/eval.R")
cand  <- merge(cand, folds, by = "grant_id")
# ... fit on 4 folds, predict the 5th -> oof data.table(grant_id, ein, p)
pf_lab_evaluate(oof, label = "03-boosting", variant = "xgb_all", mode = "free")
pf_lab_evaluate(oof, label = "03-boosting", variant = "xgb_all", mode = "keep_pick")
```

Rebuild: `Rscript data-dev/model-lab/00-foundation/01-match.R` (~1 h, re-runs the
cascade), then `Rscript data-dev/model-lab/00-foundation/build.R` (minutes).
Every number below is in `build-log.txt` / `match-log.txt`.

## Numbers (2026-12-13 build)

- Re-match: 449 of 450 gold ids reproduced; 219,519 pairs, 448 identities, 130,041 EINs.
  Current tiers YES 23 / MAYBE 420 / NO 6 (+1 missing id).
- Features: 205 built in 15 families, 13 not built; vetoes agree with `npmatch/R/veto.R` on all 7.
- Gold: 435 groups; 354 linkable, 312 recoverable, 42 never retrieved, 81 NONE.
- Shortlist: 74,151 rows; 12 true EINs fall outside it. True-EIN rank by rule score 1:212, 2:39, 3:9, 4:9, 5:4, 6+:39.
- Baselines (all 435): frozen 0 YES, top1 55.9%; current 23 YES at 91.3% (2 wrong),
  recall_auto 5.9%, top1 58.5%, 7 NO at 85.7%.
- Silver labels agree with gold on 40 of 117 identities (34%): not used.

## Files

| File | What |
|---|---|
| `candidates.rds` | Shortlist: one row per (`grant_id`, EIN): top 30 by rule score, plus `cmp_name` ≥ 0.5, plus the current pick |
| `candidates_full.rds` | Every candidate pair, same columns + `in_shortlist` |
| `features.csv` | `feature, family, type, description, source` (built and `not built: <reason>`) |
| `groups.csv` | One row per gold identity (UNRESOLVED dropped): truth, current and frozen decisions. Read by `eval.R` |
| `folds.csv` | `grant_id, fold`: 5 folds stratified on sample × {recoverable, linkable-not-retrieved, none}, seed 20261213 |
| `eval.R` | `pf_lab_evaluate()`, `pf_lab_decisions()`, `pf_lab_groups()`, `pf_lab_baseline_rows()` |
| `RULE-RELIABILITY.csv` | Vetoes and candidate demote/support rules: fires, fires on the true EIN, precision |
| `SILVER-AUDIT.csv` | Triangulated (silver) labels against gold, per identity |
| `01-match.R`, `build.R`, `features.R` | The re-match, the build, the library (`pf_f_*()`, one per family) |

### Columns of `candidates.rds`

- **Base (not features):** `grant_id ein ein_d label sample verdict rule_score
  rule_pick rule_tier pass`. `label` = 1 when the EIN equals the gold
  `correct_ein` and the verdict is ORG_FOUND. `rule_pick`/`rule_tier` are the
  **current** pipeline's own decision (replayed); using them as inputs makes a
  model a rule imitator.
- **Info:** `ref_row`, `name_x`, `name_y`, `rank_in_group`.
- **Features:** everything in `features.csv` except `rule_score`/`pass`. No NA.
  Tri-states are factors `neither/both/x_only/y_only`; atoms
  `both_missing/equal/conflict/x_missing/y_missing`; counts are `log1p`.
- Group-level features (family Q and `q_*`) are constant within a group: they
  matter for the NONE / reject decision and in choice models.
