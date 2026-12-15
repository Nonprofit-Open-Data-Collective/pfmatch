# Write the shard files a labeler works from

Puts one blinded case list and one pre-keyed truth template per shard on
disk, plus the key that records which cases are the overlap.

## Usage

``` r
pf_write_shards(
  shards,
  dir,
  cases = NULL,
  key_dir = dir,
  overwrite = FALSE,
  verbose = TRUE
)
```

## Arguments

- shards:

  A `pf_shards` from
  [`pf_truth_shards()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_truth_shards.md).

- dir:

  Directory for the per-shard files. Created if absent.

- cases:

  Optional frame keyed by `grant_id` with case columns to carry into the
  case files – the recipient name, city, dollars, whatever the labeler
  works from.

- key_dir:

  Where `SHARD-KEY.csv` goes. Defaults to `dir`.

- overwrite:

  Allow replacing existing shard files.

- verbose:

  Print what was written.

## Value

The paths written, invisibly.

## What blinded means here, and what it does not

The case file a labeler sees carries no `overlap` column and its rows
are shuffled, so the duplicated cases are not identifiable from the
file. That is the whole of the blinding, and it holds only as long as
each labeler is given its own two files and not the key. `key_dir`
exists so the key can go somewhere the labelers are not pointed at;
leaving it beside the shards makes the blinding nominal, and the verbose
output says so.

## Why the template is pre-keyed

`grant_id`, `population` and `shard` are filled in before the labeler
sees the file. A labeler asked to type a 16-character fingerprint onto
50 rows will eventually type it wrong, and `population` is the one
column whose being wrong makes every row silently unusable rather than
visibly broken.

## What it refuses

**An existing shard file.** A part-written file is a labeler's work in
progress and overwriting it is unrecoverable. Pass `overwrite = TRUE`
only when the round is being re-dealt from scratch.

## See also

[`pf_read_truth()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_read_truth.md)
to read the filled templates back.
