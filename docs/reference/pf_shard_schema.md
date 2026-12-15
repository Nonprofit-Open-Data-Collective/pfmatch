# The shard-file contract

What a labeler's returned truth file has to carry:
[`pf_truth_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md)
plus the four columns that make a fanned-out round auditable.

## Usage

``` r
pf_shard_schema()
```

## Value

A character vector of required column names.

## Why this is a second schema and not an extension of the first

[`pf_truth_schema()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_schema.md)
is the *minimum for grading*, and `data-dev/PF-TRUTH-V2.csv` meets it
exactly. Adding `labeler` there would make that file, and every figure
measured against it, unreadable by
[`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md)
the moment this merged. So the stricter contract is required of new
shard output only, and a merged shard set is a superset of the grading
schema – which means
[`pf_evaluate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_evaluate.md)
and
[`pf_grade_verdicts()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_grade_verdicts.md)
accept it untouched.

## See also

[`pf_truth_shards()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_shards.md)
to deal the cases out,
[`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md)
to read them back.

## Examples

``` r
pf_shard_schema()
#>  [1] "truth_id"    "grant_id"    "population"  "verdict"     "correct_ein"
#>  [6] "wrong_ein"   "basis"       "confidence"  "labeler"     "shard"      
#> [11] "source_url"  "note"       
```
