# A Wilson score interval

The interval to quote on a small-n rate, and the reason this is exported
rather than local: `dev/ADJUDICATION-PREREQS.md` T8 records the two
structural flags at **60% on n=15** and **71% on n=7**, and concludes
neither "can carry a shipping decision". A normal approximation at n=7
gives `71% ± 34` and runs off both ends of the probability scale; Wilson
stays inside it, which is what makes the smallness of the sample visible
in the figure instead of in a footnote.

## Usage

``` r
pf_wilson(k, n, conf = 0.95)
```

## Arguments

- k:

  Successes.

- n:

  Trials.

- conf:

  Confidence level.

## Value

A two-column matrix of `lo` and `hi`, one row per element of `k`.
`n == 0` gives `NA`, not an interval over nothing.

## Examples

``` r
pf_wilson(9, 15)   # the flag at 60% on n=15
#>             lo       hi
#> [1,] 0.3574683 0.801755
pf_wilson(5, 7)
#>             lo        hi
#> [1,] 0.3589345 0.9177811
```
