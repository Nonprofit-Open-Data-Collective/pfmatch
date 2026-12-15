# Address key for the triangulation anchor

The street with everything but letters and digits removed, a bar, and
the ZIP5: the key the triangulation frame
(`dev/build-triangulation-sample.R`) and the model lab's
`fr_addr_anchor` use. `NA` for a PO box, a blank street or a blank ZIP.

## Usage

``` r
pf_anchor_key(street, zip5)
```

## Arguments

- street, zip5:

  Street line and five-digit ZIP.

## Value

Character vector of keys.

## Examples

``` r
pf_anchor_key(c("12 Main St.", "PO Box 7"), c("59715", "59715"))
#> [1] "12MAINST|59715" NA              
```
