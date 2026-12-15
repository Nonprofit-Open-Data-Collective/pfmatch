# Words that mark an affiliated entity rather than the grantee

Used by
[`pf_sibling_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_sibling_guard.md).
Taken from the cluster-precision review in `dev/MISSED-GRANTS-NOTE.md`:
staff associations, alumni clubs, women's committees, auxiliaries,
guilds, advocacy arms, employee trusts, fraternities, and the booster /
parent groups that pair with schools. `FOUNDATION` is deliberately
absent: a university and its foundation are both plausible payees, and
[`pf_dedup()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_dedup.md)
already keeps them apart.

## Usage

``` r
pf_sibling_words()
```

## Value

One regular expression, matched against the tokens the winning BMF name
adds to the query.
