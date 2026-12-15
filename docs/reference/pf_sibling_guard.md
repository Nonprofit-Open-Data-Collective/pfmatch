# Downgrade a YES that landed on a sibling entity

The cluster review in `dev/MISSED-GRANTS-NOTE.md` (section 2) found one
error shape again and again: the winning BMF name is the grantee's name
**plus** words that mark a different, affiliated entity. ADL went to the
ADL Professional Staff Association (2,493 rows), the Philadelphia Museum
of Art to its Women's Committee, Columbia Business School to an alumni
club, McLean Hospital to its employee medical trust. The token passes
find these because the sibling's name contains every query token, and
the exact passes because name plus ZIP does not separate entities that
share both.

## Usage

``` r
pf_sibling_guard(status, words = pf_sibling_words())
```

## Arguments

- status:

  An identity- or grant-level status frame
  ([`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md),
  [`pf_run_batches()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_run_batches.md)),
  with `recip_name`, `bmf_name` and `status`.

- words:

  A regular expression of sibling markers.

## Value

`status` with the downgrades applied, `sibling_guard` (`TRUE` where a
`YES` was downgraded) and, where it was, `status_before_sibling`.

## Details

This turns such a `YES` into `MAYBE`: the winning name contains every
token of the query name, and the tokens it adds include a sibling marker
from
[`pf_sibling_words()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_words.md).
It reads only the status frame, so it cannot check whether a candidate
named exactly like the query was also found; it downgrades either way,
and review decides.

## Examples

``` r
st <- data.frame(recip_name = c("ADL", "ADL"), status = "YES",
                 bmf_name = c("ADL PROFESSIONAL STAFF ASSOCIATION",
                              "ANTI-DEFAMATION LEAGUE"))
pf_sibling_guard(st)$status
#> [1] "MAYBE" "YES"  
```
