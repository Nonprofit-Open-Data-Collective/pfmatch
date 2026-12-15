# Detect grant rows whose recipient is a note rather than a payee

"SEE ATTACHED", "VARIOUS INDIVIDUALS", "INDIVIDUAL PATIENT PROGRAMS",
"STATEMENT 25", HIPAA notes: a 990-PF line whose name field holds a
pointer, an aggregate or a privacy note cannot be matched by
construction. On the TY2021-2024 file these rows are 0.34% of grant rows
and 24% of grant dollars (\$113B), and before this detector existed
nearly all of them reached the cascade and ended as `NO`.
[`pf_prepare_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare_grants.md)
calls this and sets them out of scope, so they are counted but not
matched.

## Usage

``` r
pf_detect_placeholders(name, lexicon = pf_placeholder_lexicon())
```

## Arguments

- name:

  Character vector of recipient names.

- lexicon:

  The rule table; see
  [`pf_placeholder_lexicon()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_placeholder_lexicon.md).

## Value

A data frame, one row per element of `name`: `name_norm`,
`is_placeholder` (set the row aside), `category`, `rule_id`, `sink` and
`residual` (the payee, for `reference_with_name`).

## The lexicon

Rules live in `inst/extdata/placeholder-lexicon.csv`
([`pf_placeholder_lexicon()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_placeholder_lexicon.md)),
one regular expression per row, with a category, a sink (where the
dollars belong in a system of accounts), a scope (`whole`, `prefix` or
`anywhere`) and an example taken from the data. They apply in file order
to the normalized name (upper case, punctuation to spaces), and the
first that fires decides. The rules are **structural on purpose**:
keyword rules fail because the keywords also name real recipients.
`SCHOLARSHIP` only as a whole name (Scholarship America is an
organisation), `ANONYMOUS` only as a whole name (Alcoholics Anonymous),
`SEE` only with a document word (SEE International), `VARIOUS` only as
an opening word and not when the name ends in an entity word (Various
Artists Collective Inc). See `dev/PLACEHOLDER-SIDEBAR-NOTE.md`.

## A reference that names a payee

`FIDELITY CHARITABLE - SEE ATTACHMENT A`, `SEE ATTACHED - UNITED WAY`
and `LINDA VISTA FOUNDATION SEE ATTACHED` name a real payee. The
detector cuts the reference off and returns
`category = "reference_with_name"` with the payee in `residual`; such
rows are not placeholders and are matched on the residual. The same
holds for an institution paying for a group of people,
`INDIANA UNIVERSITY VARIOUS STUDENTS`. A residual counts only when it is
not itself a placeholder, carries no list word (`LIST`, `NAMES`,
`DETAILS`) and is not made only of generic words (`THE FOUNDATION`,
`CASH GRANTS`).

## What it does not use

peopleparser's `placeholder` name type. It was built for officer lists,
and on grantee names 37% of the rows only it flagged were matched `YES`
(`NO ONE LEFT BEHIND`, `THE TRUSTEES`), so it does not decide scope
here. The older
[`pf_is_placeholder()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_is_placeholder.md)
flag, which does use it, is unchanged and remains a flag.

## Examples

``` r
pf_detect_placeholders(c("SEE ATTACHED", "VARIOUS INDIVIDUALS",
                         "FIDELITY CHARITABLE - SEE ATTACHMENT A",
                         "SCHOLARSHIP AMERICA"))
#>                              name_norm is_placeholder              category
#> 1                         SEE ATTACHED           TRUE  attachment_reference
#> 2                  VARIOUS INDIVIDUALS           TRUE aggregate_individuals
#> 3 FIDELITY CHARITABLE SEE ATTACHMENT A          FALSE   reference_with_name
#> 4                  SCHOLARSHIP AMERICA          FALSE                  <NA>
#>   rule_id       sink            residual
#> 1   REF01 UNITEMIZED                <NA>
#> 2   IND01      INDIV                <NA>
#> 3   REF01       <NA> FIDELITY CHARITABLE
#> 4    <NA>       <NA>                <NA>
```
