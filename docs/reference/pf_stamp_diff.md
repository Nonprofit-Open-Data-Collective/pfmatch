# Say what differs between two run stamps

Every checkpoint and every result from
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
carries a `pf_stamp` recording what produced it.
[`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)
compares stamps to refuse a stale resume; this reports the same
comparison instead of throwing it, which is what a before/after section
needs as its heading.

## Usage

``` r
pf_stamp_diff(a, b, labels = c("before", "after"))

# S3 method for class 'pf_stamp_diff'
print(x, ...)
```

## Arguments

- a, b:

  Two stamps, or two objects carrying one: a frame or list with a
  `pf_stamp` attribute, or a path to an `.rds` file holding one.

- labels:

  Names for the two sides, used in printing.

- x:

  A `pf_stamp_diff`.

- ...:

  Unused.

## Value

A data frame of class `pf_stamp_diff`, one row per setting and one
further row per decomposed difference inside a changed setting:

- key:

  The stamp setting — `config`, `passes`, `ref_cols`, ...

- item:

  `NA` on the setting's own row; otherwise the component that moved,
  e.g. `distinct_name_min_idf` or `B2-token / min_pair_idf`.

- status:

  `same`, `changed`, `added` or `removed`.

- before,after:

  The two values, formatted for printing.

## Details

A section heading derived from the two artifacts cannot claim a change
the artifacts do not show. That is the whole point of reading it from
here rather than typing it.

## See also

[`pf_compare_runs()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_compare_runs.md),
which calls this when both sides are stamped.

## Examples

``` r
a <- structure(data.frame(x = 1), pf_stamp = list(method = "fast", recover = TRUE))
b <- structure(data.frame(x = 1), pf_stamp = list(method = "full", recover = TRUE))
pf_stamp_diff(a, b)
#> <pf_stamp_diff>  before  ->  after
#>   method      fast  ->  full   CHANGED
#>   recover     TRUE  ==  TRUE
#> 
#>   1 of 2 settings moved: method
```
