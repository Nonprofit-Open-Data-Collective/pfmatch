# Move MAYBE identities that are not exempt organisations to NO

A post-match step, like
[`pf_sibling_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_guard.md):
it reads only the status frame and the recipient name. A `MAYBE` whose
name
[`pf_recipient_kind()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipient_kind.md)
places in one of `kinds` is set to `NO`, because the true recipient (a
public school, a person care of a university) has no exempt EIN to find
and the cascade's candidate is a same-town namesake (the district's
booster club, the library's Friends). `YES` and `NO` rows are never
touched. The candidate EIN and BMF name are kept, as on every `NO`, so a
reviewer can see what was turned down.

## Usage

``` r
pf_not_exempt_guard(
  status,
  grants_or_names = NULL,
  kinds = c("public_school", "person_care_of_edu")
)
```

## Arguments

- status:

  An identity- or grant-level status frame
  ([`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md),
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md))
  with `status` and, unless `grants_or_names` is given, `recip_name`.

- grants_or_names:

  Where the names come from: `NULL` (the default) uses
  `status$recip_name`; a character vector is taken row for row; a data
  frame with `grant_id` and `recip_name` is matched to
  `status$grant_id`.

- kinds:

  Which
  [`pf_recipient_kind()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipient_kind.md)
  columns route a `MAYBE` to `NO`.

## Value

`status` with the moves applied and a `route` column:
`"individual:care_of_edu"` for `person_care_of_edu`,
`"not_exempt:<kind>"` for the others, `NA` where nothing moved.

## Details

Off by default in
[`pf_link()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_link.md)
(`not_exempt_guard = FALSE`): the lab's precision for the two default
kinds (95% and 4 of 4) is in sample, and a fresh labelled draw decides
whether to switch it on.

## Examples

``` r
st <- data.frame(recip_name = c("SIEGEL ELEMENTARY SCHOOL",
                                "WEDDINGTON MIDDLE SCHOOL PTSO"),
                 status = "MAYBE")
pf_not_exempt_guard(st)[, c("status", "route")]
#>   status                    route
#> 1     NO not_exempt:public_school
#> 2  MAYBE                     <NA>
```
