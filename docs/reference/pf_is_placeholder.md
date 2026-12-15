# Flag grant rows whose recipient is a pointer rather than a name

Fires on both the hand-written pattern in
[`pf_placeholder_pattern()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_placeholder_pattern.md)
and peopleparser's `placeholder` class, which disagree in both
directions; see
[`vignette("identifying-people")`](https://nonprofit-open-data-collective.github.io/pfmatch/articles/identifying-people.md)
for the measurement and for the one shape this over-reaches on — a named
recipient with a pointer appended, as in
`WEILL CORNELL MEDICAL COLLEGE- SEE ATTACHMENT`.

## Usage

``` r
pf_is_placeholder(grants, name_col = "recip_name", use_model = TRUE)
```

## Arguments

- grants:

  A prepared frame from
  [`pf_prepare_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare_grants.md).

- name_col:

  Column holding the recipient name.

- use_model:

  Set `FALSE` for the regular expression alone.

## Value

A logical vector, one element per row.
