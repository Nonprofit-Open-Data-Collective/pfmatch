# The placeholder lexicon

The placeholder lexicon

## Usage

``` r
pf_placeholder_lexicon(
  path = system.file("extdata", "placeholder-lexicon.csv", package = "pfmatch")
)
```

## Arguments

- path:

  The rule table. Defaults to the copy shipped in
  `inst/extdata/placeholder-lexicon.csv`.

## Value

The rules, with a compiled `regex` column. Each rule is checked to
compile, so a malformed edit fails here rather than matching nothing.

## See also

[`pf_detect_placeholders()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_detect_placeholders.md)
