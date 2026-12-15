# Prepare a raw 990-PF grants extract

Prepare a raw 990-PF grants extract

## Usage

``` r
pf_prepare_grants(grants, id_prefix = "G", placeholders = TRUE)
```

## Arguments

- grants:

  A data frame of the raw GTDC 990-PF current-grants extract (columns
  `SIGOCPYRPNAM`, `SIGOCPYRBNBN1`, ..., `SIGOCPYRFSTA`).

- id_prefix:

  Prefix for the generated `grant_id` when the input has none.

- placeholders:

  Run
  [`pf_detect_placeholders()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_detect_placeholders.md)
  and set placeholder rows out of scope, with
  `oos_reason = "placeholder:<category>"`. On by default; `FALSE`
  restores the earlier scoping, in which they reach the cascade. Either
  way a reference that names a payee is not a placeholder; with the
  detector on, it is matched on the payee (`recip_name`) and the filed
  text is kept in `recip_name_filed`.

## Value

A data frame with the original columns plus the prepared recipient name
/ address fields, the standardized recipient type, the scope decision
(`in_scope`, `oos_reason`), the placeholder decision
(`placeholder_rule`, `placeholder_category`, `placeholder_sink`, all
`NA` when the detector is off or did not fire), and flags that describe
the recipient without deciding scope. A recipient is set aside as
foreign when its state field holds a non-US value, or when the state is
blank and the country field (`PF_15_G_PAID_RECIP_ADDR_CNTR`, e-file
source) holds a non-US code; US territories count as US. The flags:

- `looks_personal`:

  the name reads as a natural person, scored with
  [`peopleparser::classify_names()`](https://nonprofit-open-data-collective.github.io/peopleparser/reference/classify_names.html).
  Never fires on a placeholder.

- `flag_placeholder`:

  the name is a pointer to an attachment rather than a name — see
  [`pf_is_placeholder()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_is_placeholder.md).

- `flag_individual`, `flag_government`:

  what the *filer* said the recipient was, from the status field.

- `looks_government`:

  the whole name has the shape of a unit of government ("CITY OF ...",
  "... SCHOOL DISTRICT", "... POLICE DEPARTMENT"). Still matched: 7.9%
  of such rows matched YES and 49% came back MAYBE on TY2021-2024.

- `flag_foreign_country`:

  the country field holds a non-US code. Rows where it does and the
  state is blank are already out of scope; the flag also marks the
  contradictory rows that carry a US state code.

People are flagged, not set aside, on the same evidence: on TY2021-2024
only 2.9% of `looks_personal` rows matched YES, but they held 13.1% of
the flagged dollars, because the name scorer also fires on organisations
with short or coined names.
[`vignette("identifying-people")`](https://nonprofit-open-data-collective.github.io/pfmatch/articles/identifying-people.md)
covers what each one is worth.
