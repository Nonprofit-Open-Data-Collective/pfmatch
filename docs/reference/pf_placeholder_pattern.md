# Patterns that mark a recipient name as a pointer rather than a name

Patterns that mark a recipient name as a pointer rather than a name

## Usage

``` r
pf_placeholder_pattern()
```

## Value

A single regular expression, matched against an upper-cased name.

## Why `MISC` is spelled out

`^MISC` was the pattern until 2026-11-24, and it matched
`MISCARRIAGE ABORTION HOTLINE` — a real organisation with an EIN,
discarded as a pointer. `^MISC\\b` alone would fix that but drops
`MISCELLEANOUS`, a filer's misspelling that is a genuine pointer, so
both branches are needed.
