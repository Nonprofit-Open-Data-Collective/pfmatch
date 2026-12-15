# Run the whole pipeline

[`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md)
-\>
[`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md)
-\>
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
-\>
[`pf_report()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_report.md).

## Usage

``` r
pf_run(
  grants,
  bmf = NULL,
  pattern = "grants.*[.]csv$",
  dedup = c("fuzzy", "exact", "none"),
  ref_cache = "data-dev/BMF-REFERENCE-BUNDLE.rds",
  dir = "data-dev/batches",
  batch_size = 25000L,
  dyads = NULL,
  report = TRUE,
  verbose = TRUE,
  ref_source = c("auto", "matchdb", "local"),
  tier = getOption("pfmatch.matchdb_tier", "active-observed"),
  placeholders = TRUE,
  ...
)
```

## Arguments

- grants, pattern, dedup, placeholders:

  Passed to
  [`pf_prepare()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare.md).

- bmf, ref_cache:

  Passed to
  [`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md).
  With no `bmf`, the reference is the matchdb tier, falling back to the
  bundle at `ref_cache`.

- dir, batch_size, dyads:

  Passed to
  [`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md).
  `dyads` may be a table or a path to a cached one.

- report:

  Print the outcome tables when done.

- verbose:

  Print progress.

- ref_source, tier:

  Passed to
  [`pf_reference()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_reference.md)
  as `source` and `tier`.

- ...:

  Further arguments to
  [`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md).

## Value

A list of class `pf_run` with `grants`, `recipients`, `status`, and
`timing`. The reference bundle is deliberately **not** returned — it is
~1.3 GB and is on disk (at `ref_cache`, or in matchdb's cache).
