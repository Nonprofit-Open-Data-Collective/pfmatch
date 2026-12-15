# The verdict contract

The columns and levels a reviewed adjudication sheet comes back with,
whether the reviewer was a person or a model. `dev/adjudicate-lib.R`
builds the same set for the API request schema; this is the package's
copy, and the one
[`pf_read_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_verdicts.md)
validates against.

## Usage

``` r
pf_verdict_cols()

pf_verdict_levels()
```

## Value

`pf_verdict_cols()`: the column names in order. `pf_verdict_levels()`: a
named list of the permitted values per column.

## The levels, and why each exists

- `verdict` — `MATCH` names an EIN, `NONE` declines, `AMBIGUOUS` says
  the candidates cannot be separated. `NONE` is first-class on purpose:
  a reviewer with no good answer must be able to say so, and a schema
  without it collects a guess instead.

- `confidence` — the reviewer's own `high` / `medium` / `low`. Collected
  so that it can be tested, not because it is trusted. Measured over the
  two MAYBE-tier rounds in `data-dev/`, accuracy falls monotonically
  with it in **5 of 5 arms** (100/81/25% in the steepest, intervals
  disjoint), which makes a high-confidence acceptance gate the policy
  worth testing — on the *enriched* packet, which those rounds are not.
  An earlier version of this line asserted the opposite from a
  dev-script sentence; see `dev/ADJUDICATION-PREREQS.md` §6b.1.

- `evidence_class` — `QUOTE` (a sentence in the packet says so), `NTEE`
  (the classification implies it), `INFER` (neither, but the reviewer
  concluded it), `NONE`. Whether these rank by accuracy is unmeasured;
  the class is collected so that it can be tested.

## Examples

``` r
pf_verdict_cols()
#> [1] "grant_id"       "verdict"        "ein"            "confidence"    
#> [5] "evidence_class" "evidence"       "runner_up_ein" 
pf_verdict_levels()$verdict
#> [1] "MATCH"     "NONE"      "AMBIGUOUS"
```
