#' What kind of body a recipient name describes
#'
#' Reads only the recipient name and says whether it names a public body that
#' is not an exempt organisation (a public school or district, a public
#' university, a library, a government agency), a church, a state PTA
#' congress, or a person "care of" a school. Ported from the model lab's
#' round-2 detectors (`data-dev/model-lab/05-detectors/detectors.R`), in their
#' narrowed form: bare `COUNTY`, `EMERGENCY` and `YOUTH SERVICES` do not make a
#' government agency, `CITY OF HOPE` is not a city, `KIPP` is a charter (so a
#' private school), and `PTSO` / `PT` are support words.
#'
#' A support word (`FOUNDATION`, `FUND`, `FRIENDS OF`, `BOOSTERS`, `PTA`,
#' `PTO`, `PTSO`, `ALUMNI`, `ASSOCIATION`, `INC`, ...) anywhere in the name
#' cancels every public-body flag: "FRIENDS OF THE X LIBRARY" and "X MIDDLE
#' SCHOOL PTSO" are exempt bodies beside a public one, and they are in the BMF.
#'
#' @section Precision measured in the lab:
#' On 435 labelled MAYBE identities (in sample: the patterns were narrowed once
#' after reading their false alarms on the same groups), the identity had no
#' exempt EIN when the flag fired: `public_school` 19 of 20 (95%),
#' `public_body` 33 of 41 (80%), `pta_state` 10 of 12 (83%, but these are
#' exempt bodies the cascade cannot retrieve, so they belong in review),
#' `person_care_of_edu` 4 of 4, `church` only 9 of 34 (churches are usually
#' found). Only `public_school` and `person_care_of_edu` are precise enough to
#' act on, which is why they are the defaults of [pf_not_exempt_guard()]. A
#' fresh labelled draw decides whether that holds.
#'
#' @section Relation to `looks_government`:
#' [pf_prepare_grants()] sets `looks_government` from a *whole-name shape*
#' ("CITY OF X", "X SCHOOL DISTRICT", "X POLICE DEPARTMENT"), deliberately
#' narrow because it is only a flag. `public_body` here is wider: it fires on
#' a name that merely *contains* a public-school, public-university, library or
#' agency phrase ("SIEGEL ELEMENTARY SCHOOL", "MOON TOWNSHIP PUBLIC LIBRARY",
#' "DEPT OF PARKS AND REC"). Nearly every `looks_government` name is a
#' `public_body`; the converse does not hold. Neither changes the cascade:
#' `pf_recipient_kind()` only acts through [pf_not_exempt_guard()].
#'
#' @param name Character vector of recipient names, as filed.
#' @return A data frame with one row per name: logical columns
#'   `public_school`, `public_univ`, `library`, `gov_agency`, `public_body`
#'   (any of the four, with no support word), `church`, `pta_state`,
#'   `person_care_of_edu` (a person's name, then "C/O", "CO", " - ", "ATTN" or
#'   "FOR", then a school or university; the person part is scored by
#'   peopleparser as in `looks_personal`, at an organisation score of 0.5 or
#'   less), `support_word` and `private_school`; and `kind`, a single label
#'   taken in the priority `person_care_of_edu` > `public_school` >
#'   `pta_state` > `public_body` > `church`, `NA` when none fires.
#' @examples
#' pf_recipient_kind(c("KERSHAW COUNTY SCHOOL DISTRICT",
#'                     "WEDDINGTON MIDDLE SCHOOL PTSO", "CITY OF HOPE"))
#' @export
pf_recipient_kind <- function(name) {
  xn <- .pf_kind_norm(name)
  rx <- .pf_kind_rx()
  hit <- function(p) grepl(p, xn, perl = TRUE)
  sup  <- hit(rx$support)
  priv <- hit(rx$private_school)
  sch  <- hit(rx$public_school)
  univ <- hit(rx$public_univ)
  lib  <- hit(rx$library)
  gov  <- hit(rx$gov) & !hit(rx$volunteer)
  out <- data.frame(
    public_school = sch & !priv & !sup,
    public_univ   = univ & !sup & !hit("\\b(FOUNDATION|ATHLETIC)\\b"),
    library       = lib & !sup,
    gov_agency    = gov & !sup,
    public_body   = ((sch & !priv) | univ | lib | gov) & !sup,
    church        = hit(rx$church) & !hit("\\b(FOUNDATION|FUND|SCHOOL|PRESCHOOL)\\b"),
    pta_state     = hit(rx$pta_state),
    person_care_of_edu = .pf_person_care_of_edu(xn, rx),
    support_word  = sup,
    private_school = priv & (sch | hit("\\bSCHOOL\\b")),
    stringsAsFactors = FALSE)
  kind <- rep(NA_character_, length(xn))
  for (k in rev(c("person_care_of_edu", "public_school", "pta_state",
                  "public_body", "church")))
    kind[out[[k]]] <- k
  out$kind <- kind
  out
}

# Upper case; keep letters, digits, & / and -; squeeze spaces (the lab's .norm).
.pf_kind_norm <- function(x) {
  x <- toupper(ifelse(is.na(x), "", as.character(x)))
  x <- gsub("[^A-Z0-9&/ -]", " ", x)
  gsub("\\s+", " ", trimws(x))
}

# The detector patterns, as narrowed in the lab (05-detectors/detectors.R).
# One deliberate widening: the education tail of a care-of name accepts a
# truncated UNIVERSITY ("UNIVERSIT", "UNIVERS") because e-file names are cut at
# 35 characters and the lab's exact-word pattern missed "... CO WEBER STATE
# UNIVERSIT".
.pf_kind_rx <- function() list(
  support = "\\b(FOUNDATION|FUND|FRIENDS OF|FRIENDS OFTHE|BOOSTERS?|PTA|PTO|PTSA|PTSO|PTC|PT|ALUMNI|AUXILIARY|ASSOCIATION|ASSOC|ENDOWMENT|EDUCATIONAL? FOUNDATION|PARENT|CLUB|SOCIETY|TRUST|INC|INCORPORATED)\\b",
  private_school = "\\b(ST|SAINT|STS|CATHOLIC|CHRISTIAN|LUTHERAN|BAPTIST|METHODIST|EPISCOPAL|PRESBYTERIAN|JEWISH|HEBREW|YESHIVA|ISLAMIC|MONTESSORI|ACADEMY|PREP|PREPARATORY|DAY SCHOOL|COUNTRY DAY|FRIENDS SCHOOL|WALDORF|CHARTER|KIPP)\\b",
  public_school = "(SCHOOL DIST|\\bSCHOOL BOARD\\b|\\bBOARD OF EDUCATION\\b|\\bPUBLIC SCHOOLS?\\b|\\b(ISD|CISD|USD|CSD|UFSD|SD)\\b|INDEPENDENT SCHOOL DIST|\\bELEMENTARY\\b|\\bHIGH SCHOOL\\b|\\bHIGH$|\\bMIDDLE SCHOOL\\b|\\bJUNIOR HIGH\\b|\\bJR HIGH\\b|\\bINTERMEDIATE SCHOOL\\b|\\bWORLD SCHOOL\\b|\\bCOMMUNITY COLLEGE\\b|\\bCC\\b)",
  public_univ = "(\\bSTATE UNIV|\\bSTATE COLLEGE\\b|\\bSUNY\\b|\\bCUNY\\b|^(THE )?UNIVERSITY OF [A-Z]+( [A-Z]+)?$|\\bUNIV OF\\b)",
  library = "\\b(PUBLIC LIBRARY|FREE LIBRARY|CITY LIBRARY|COUNTY LIBRARY|LIBRARY DISTRICT|LIBRARY)\\b",
  gov = "^(?!.*\\bCITY OF HOPE\\b).*(\\bPOLICE\\b|\\bSHERIFF|\\bFIRE (DEPT|DEPARTMENT|DISTRICT)\\b|\\bCITY OF\\b|\\bTOWN OF\\b|\\bVILLAGE OF\\b|\\bCOUNTY OF\\b|\\bTOWNSHIP\\b|\\bTWP\\b|\\bBOROUGH OF\\b|\\bDEPARTMENT OF\\b|\\bDEPT OF\\b|\\bDIVISION OF\\b|\\bCOMMISSION\\b|\\bBOARD OF\\b|\\bAFFAIRS\\b|\\bPARKS? (AND|&) REC|\\bSTATE OF\\b|\\bMUNICIPAL|\\bCOUNTY (SCHOOL|BOARD|LIBRARY|DEPT|DEPARTMENT|DIVISION|SHERIFF|EMERGENCY|GOVERNMENT|COMMISSION)\\b)",
  volunteer = "\\b(VOLUNTEER|VOL|AMBULANCE|RESCUE SQUAD)\\b",
  church = "\\b(CHURCH|PARISH|CONGREGATION|SYNAGOGUE|TEMPLE|YESHIVA|CATHEDRAL|CHAPEL|DIOCESE|ARCHDIOCESE|MOSQUE|MASJID|MINISTRY|MINISTRIES|ABBEY|CONVENT|SHUL|BETH|BETH EL|KEHILLA|KEHILATH|ADATH)\\b",
  pta_state = "(\\bPTA [A-Z]+( [A-Z]+)? CONGRESS\\b|CONGRESS OF PARENTS)",
  edu_tail = "\\b(UNIV[A-Z]*|COLLEGE|SCHOOL|HIGH SCHOOL|ACADEMY|INSTITUTE)\\b")

# "<person> CO <school>": split at the first care-of / dash / ATTN / FOR, score
# the head with peopleparser (2-4 tokens, organisation score <= 0.5, as in the
# lab), and require an education word in the tail.
.pf_person_care_of_edu <- function(xn, rx = .pf_kind_rx()) {
  m <- regexpr("( C ?/ ?O | CO | - | ATTN | FOR )", xn, perl = TRUE)
  head <- trimws(ifelse(m > 0, substr(xn, 1, m - 1), xn))
  tail <- trimws(ifelse(m > 0, substr(xn, m + attr(m, "match.length"), nchar(xn)), ""))
  ok <- m > 0 & nzchar(tail) & grepl(rx$edu_tail, tail, perl = TRUE) &
    !grepl(rx$support, head, perl = TRUE) & !grepl(rx$church, head, perl = TRUE) &
    !grepl(rx$edu_tail, head, perl = TRUE) & !grepl(rx$gov, head, perl = TRUE)
  out <- logical(length(xn))
  if (any(ok))
    out[ok] <- .pf_looks_personal(head[ok], cutoff = 0.5, max_tokens = 4L)
  out
}

#' Move MAYBE identities that are not exempt organisations to NO
#'
#' A post-match step, like [pf_sibling_guard()]: it reads only the status
#' frame and the recipient name. A `MAYBE` whose name [pf_recipient_kind()]
#' places in one of `kinds` is set to `NO`, because the true recipient (a
#' public school, a person care of a university) has no exempt EIN to find and
#' the cascade's candidate is a same-town namesake (the district's booster
#' club, the library's Friends). `YES` and `NO` rows are never touched. The
#' candidate EIN and BMF name are kept, as on every `NO`, so a reviewer can see
#' what was turned down.
#'
#' Off by default in [pf_link()] (`not_exempt_guard = FALSE`): the lab's
#' precision for the two default kinds (95% and 4 of 4) is in sample, and a
#' fresh labelled draw decides whether to switch it on.
#'
#' @param status An identity- or grant-level status frame ([pf_status()],
#'   [pf_run_batches()]) with `status` and, unless `grants_or_names` is given,
#'   `recip_name`.
#' @param grants_or_names Where the names come from: `NULL` (the default) uses
#'   `status$recip_name`; a character vector is taken row for row; a data frame
#'   with `grant_id` and `recip_name` is matched to `status$grant_id`.
#' @param kinds Which [pf_recipient_kind()] columns route a `MAYBE` to `NO`.
#' @return `status` with the moves applied and a `route` column:
#'   `"individual:care_of_edu"` for `person_care_of_edu`,
#'   `"not_exempt:<kind>"` for the others, `NA` where nothing moved.
#' @examples
#' st <- data.frame(recip_name = c("SIEGEL ELEMENTARY SCHOOL",
#'                                 "WEDDINGTON MIDDLE SCHOOL PTSO"),
#'                  status = "MAYBE")
#' pf_not_exempt_guard(st)[, c("status", "route")]
#' @export
pf_not_exempt_guard <- function(status, grants_or_names = NULL,
                                kinds = c("public_school", "person_care_of_edu")) {
  ok_kinds <- c("public_school", "public_univ", "library", "gov_agency",
                "public_body", "church", "pta_state", "person_care_of_edu")
  bad <- setdiff(kinds, ok_kinds)
  if (length(bad))
    stop("pf_not_exempt_guard(): unknown kinds: ", paste(bad, collapse = ", "),
         call. = FALSE)
  nm <- if (is.null(grants_or_names)) {
    status$recip_name
  } else if (is.data.frame(grants_or_names)) {
    grants_or_names$recip_name[match(status$grant_id, grants_or_names$grant_id)]
  } else {
    stopifnot(length(grants_or_names) == nrow(status))
    as.character(grants_or_names)
  }
  route <- rep(NA_character_, nrow(status))
  maybe <- which(as.character(status$status) %in% "MAYBE")
  if (length(maybe) && length(kinds)) {
    k <- pf_recipient_kind(nm[maybe])
    # first kind in the user's order decides the label
    for (kd in rev(kinds)) {
      lab <- if (kd == "person_care_of_edu") "individual:care_of_edu"
             else paste0("not_exempt:", kd)
      route[maybe[k[[kd]]]] <- lab
    }
  }
  status$route <- route
  hit <- !is.na(route)
  if (any(hit)) {
    if (is.factor(status$status)) {
      if (!"NO" %in% levels(status$status))
        levels(status$status) <- c(levels(status$status), "NO")
      status$status[hit] <- "NO"
    } else {
      status$status[hit] <- "NO"
    }
  }
  status
}
