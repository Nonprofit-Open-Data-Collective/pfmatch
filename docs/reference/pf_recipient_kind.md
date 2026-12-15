# What kind of body a recipient name describes

Reads only the recipient name and says whether it names a public body
that is not an exempt organisation (a public school or district, a
public university, a library, a government agency), a church, a state
PTA congress, or a person "care of" a school. Ported from the model
lab's round-2 detectors (`data-dev/model-lab/05-detectors/detectors.R`),
in their narrowed form: bare `COUNTY`, `EMERGENCY` and `YOUTH SERVICES`
do not make a government agency, `CITY OF HOPE` is not a city, `KIPP` is
a charter (so a private school), and `PTSO` / `PT` are support words.

## Usage

``` r
pf_recipient_kind(name)
```

## Arguments

- name:

  Character vector of recipient names, as filed.

## Value

A data frame with one row per name: logical columns `public_school`,
`public_univ`, `library`, `gov_agency`, `public_body` (any of the four,
with no support word), `church`, `pta_state`, `person_care_of_edu` (a
person's name, then "C/O", "CO", " - ", "ATTN" or "FOR", then a school
or university; the person part is scored by peopleparser as in
`looks_personal`, at an organisation score of 0.5 or less),
`support_word` and `private_school`; and `kind`, a single label taken in
the priority `person_care_of_edu` \> `public_school` \> `pta_state` \>
`public_body` \> `church`, `NA` when none fires.

## Details

A support word (`FOUNDATION`, `FUND`, `FRIENDS OF`, `BOOSTERS`, `PTA`,
`PTO`, `PTSO`, `ALUMNI`, `ASSOCIATION`, `INC`, ...) anywhere in the name
cancels every public-body flag: "FRIENDS OF THE X LIBRARY" and "X MIDDLE
SCHOOL PTSO" are exempt bodies beside a public one, and they are in the
BMF.

## Precision measured in the lab

On 435 labelled MAYBE identities (in sample: the patterns were narrowed
once after reading their false alarms on the same groups), the identity
had no exempt EIN when the flag fired: `public_school` 19 of 20 (95%),
`public_body` 33 of 41 (80%), `pta_state` 10 of 12 (83%, but these are
exempt bodies the cascade cannot retrieve, so they belong in review),
`person_care_of_edu` 4 of 4, `church` only 9 of 34 (churches are usually
found). Only `public_school` and `person_care_of_edu` are precise enough
to act on, which is why they are the defaults of
[`pf_not_exempt_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_not_exempt_guard.md).
A fresh labelled draw decides whether that holds.

## Relation to `looks_government`

[`pf_prepare_grants()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_prepare_grants.md)
sets `looks_government` from a *whole-name shape* ("CITY OF X", "X
SCHOOL DISTRICT", "X POLICE DEPARTMENT"), deliberately narrow because it
is only a flag. `public_body` here is wider: it fires on a name that
merely *contains* a public-school, public-university, library or agency
phrase ("SIEGEL ELEMENTARY SCHOOL", "MOON TOWNSHIP PUBLIC LIBRARY",
"DEPT OF PARKS AND REC"). Nearly every `looks_government` name is a
`public_body`; the converse does not hold. Neither changes the cascade:
`pf_recipient_kind()` only acts through
[`pf_not_exempt_guard()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_not_exempt_guard.md).

## Examples

``` r
pf_recipient_kind(c("KERSHAW COUNTY SCHOOL DISTRICT",
                    "WEDDINGTON MIDDLE SCHOOL PTSO", "CITY OF HOPE"))
#>   public_school public_univ library gov_agency public_body church pta_state
#> 1          TRUE       FALSE   FALSE       TRUE        TRUE  FALSE     FALSE
#> 2         FALSE       FALSE   FALSE      FALSE       FALSE  FALSE     FALSE
#> 3         FALSE       FALSE   FALSE      FALSE       FALSE  FALSE     FALSE
#>   person_care_of_edu support_word private_school          kind
#> 1              FALSE        FALSE          FALSE public_school
#> 2              FALSE         TRUE          FALSE          <NA>
#> 3              FALSE        FALSE          FALSE          <NA>
```
