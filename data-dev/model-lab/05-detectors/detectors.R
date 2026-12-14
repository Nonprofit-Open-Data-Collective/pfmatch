# Round 2: recipient-type detectors (group level) for the NONE / reject decision.
# Each detector reads only the recipient rendering (name_x) or the candidate list;
# none reads a label. Returns one row per grant_id.
suppressPackageStartupMessages({library(data.table)})

.rx <- function(x, p) grepl(p, x, perl = TRUE)

# words that mean an exempt support body exists beside a public one
SUPPORT_RX <- "\\b(FOUNDATION|FUND|FRIENDS OF|FRIENDS OFTHE|BOOSTERS?|PTA|PTO|PTSA|PTSO|PTC|PT|ALUMNI|AUXILIARY|ASSOCIATION|ASSOC|ENDOWMENT|EDUCATIONAL? FOUNDATION|PARENT|CLUB|SOCIETY|TRUST|INC|INCORPORATED)\\b"
PRIVATE_SCHOOL_RX <- "\\b(ST|SAINT|STS|CATHOLIC|CHRISTIAN|LUTHERAN|BAPTIST|METHODIST|EPISCOPAL|PRESBYTERIAN|JEWISH|HEBREW|YESHIVA|ISLAMIC|MONTESSORI|ACADEMY|PREP|PREPARATORY|DAY SCHOOL|COUNTRY DAY|FRIENDS SCHOOL|WALDORF|CHARTER|KIPP)\\b"
PUBLIC_SCHOOL_RX <- "(SCHOOL DIST|\\bSCHOOL BOARD\\b|\\bBOARD OF EDUCATION\\b|\\bPUBLIC SCHOOLS?\\b|\\b(ISD|CISD|USD|CSD|UFSD|SD)\\b|INDEPENDENT SCHOOL DIST|\\bELEMENTARY\\b|\\bHIGH SCHOOL\\b|\\bHIGH$|\\bMIDDLE SCHOOL\\b|\\bJUNIOR HIGH\\b|\\bJR HIGH\\b|\\bINTERMEDIATE SCHOOL\\b|\\bWORLD SCHOOL\\b|\\bCOMMUNITY COLLEGE\\b|\\bCC\\b)"
PUBLIC_UNIV_RX <- "(\\bSTATE UNIV|\\bSTATE COLLEGE\\b|\\bSUNY\\b|\\bCUNY\\b|^(THE )?UNIVERSITY OF [A-Z]+( [A-Z]+)?$|\\bUNIV OF\\b)"
LIBRARY_RX <- "\\b(PUBLIC LIBRARY|FREE LIBRARY|CITY LIBRARY|COUNTY LIBRARY|LIBRARY DISTRICT|LIBRARY)\\b"
GOV_RX <- "^(?!.*\\bCITY OF HOPE\\b).*(\\bPOLICE\\b|\\bSHERIFF|\\bFIRE (DEPT|DEPARTMENT|DISTRICT)\\b|\\bCITY OF\\b|\\bTOWN OF\\b|\\bVILLAGE OF\\b|\\bCOUNTY OF\\b|\\bTOWNSHIP\\b|\\bTWP\\b|\\bBOROUGH OF\\b|\\bDEPARTMENT OF\\b|\\bDEPT OF\\b|\\bDIVISION OF\\b|\\bCOMMISSION\\b|\\bBOARD OF\\b|\\bAFFAIRS\\b|\\bPARKS? (AND|&) REC|\\bSTATE OF\\b|\\bMUNICIPAL|\\bCOUNTY (SCHOOL|BOARD|LIBRARY|DEPT|DEPARTMENT|DIVISION|SHERIFF|EMERGENCY|GOVERNMENT|COMMISSION)\\b)"
VOLUNTEER_RX <- "\\b(VOLUNTEER|VOL|AMBULANCE|RESCUE SQUAD)\\b"
CHURCH_RX <- "\\b(CHURCH|PARISH|CONGREGATION|SYNAGOGUE|TEMPLE|YESHIVA|CATHEDRAL|CHAPEL|DIOCESE|ARCHDIOCESE|MOSQUE|MASJID|MINISTRY|MINISTRIES|ABBEY|CONVENT|SHUL|BETH|BETH EL|KEHILLA|KEHILATH|ADATH)\\b"
PTA_STATE_RX <- "(\\bPTA [A-Z]+( [A-Z]+)? CONGRESS\\b|CONGRESS OF PARENTS)"
TEAM_RX <- "\\b(VARSITY|JV|TEAM|BASEBALL|SOFTBALL|FOOTBALL|BASKETBALL|SOCCER|HOCKEY|LACROSSE|VOLLEYBALL|WRESTLING|CHEER|BAND|CHOIR)\\b"
SCHOLAR_RX <- "\\b(SCHOLARSHIPS?|INDIVIDUALS?|STUDENTS? AWARD|AWARD|STIPEND|TUITION|FELLOWSHIP)\\b"
EDU_TAIL_RX <- "\\b(UNIV|UNIVERSITY|COLLEGE|SCHOOL|HIGH SCHOOL|ACADEMY|INSTITUTE)\\b"
BUSINESS_RX <- "\\b(LLC|L L C|LLP|PLLC|LTD|P C|PC|CORP|COMPANY|CO INC|DBA|INVESTMENTS?|HOLDINGS|PROPERTIES|ENTERPRISES)\\b"

.norm <- function(x) {
  x <- toupper(x)
  x <- gsub("[^A-Z0-9&/ -]", " ", x)
  x <- gsub("\\s+", " ", trimws(x))
  x
}

# split "PERSON NAME CO UNIVERSITY" / "PERSON - UNIVERSITY" into head and tail
.split_head <- function(x) {
  m <- regexpr("( C ?/ ?O | CO | - | ATTN | FOR )", x, perl = TRUE)
  head <- ifelse(m > 0, substr(x, 1, m - 1), x)
  tail <- ifelse(m > 0, substr(x, m + attr(m, "match.length"), nchar(x)), "")
  list(head = trimws(head), tail = trimws(tail))
}

pf_detect_person <- function(x) {
  xn <- .norm(x); sp <- .split_head(xn)
  ntok <- lengths(strsplit(sp$head, " "))
  org <- rep(NA_real_, length(xn))
  ok <- ntok >= 2 & ntok <= 4 & !.rx(sp$head, SUPPORT_RX) & !.rx(sp$head, CHURCH_RX) &
        !.rx(sp$head, EDU_TAIL_RX) & !.rx(sp$head, GOV_RX)
  if (any(ok) && requireNamespace("peopleparser", quietly = TRUE)) {
    u <- unique(sp$head[ok])
    cl <- tryCatch(peopleparser::classify_names(u), error = function(e) NULL)
    if (!is.null(cl)) org[ok] <- cl$org_score[match(sp$head[ok], cl$name)]
  }
  pscore <- ifelse(is.na(org), 0, 1 - org)
  data.table(
    d_person_score = pscore,                                     # 0 when not checked
    d_person       = as.integer(pscore >= 0.8),
    d_person_co_edu = as.integer(pscore >= 0.5 & nchar(sp$tail) > 0 & .rx(sp$tail, EDU_TAIL_RX)),
    d_scholar_words = as.integer(.rx(xn, SCHOLAR_RX) & !.rx(xn, "\\b(FOUNDATION|FUND|INC)\\b"))
  )
}

pf_detect_public <- function(x) {
  xn <- .norm(x)
  sup  <- .rx(xn, SUPPORT_RX)
  priv <- .rx(xn, PRIVATE_SCHOOL_RX)
  sch  <- .rx(xn, PUBLIC_SCHOOL_RX)
  univ <- .rx(xn, PUBLIC_UNIV_RX)
  lib  <- .rx(xn, LIBRARY_RX)
  gov  <- .rx(xn, GOV_RX) & !.rx(xn, VOLUNTEER_RX)
  team <- .rx(xn, TEAM_RX)
  data.table(
    d_support_word   = as.integer(sup),
    d_private_school = as.integer(priv & (sch | .rx(xn, "\\bSCHOOL\\b"))),
    d_public_school  = as.integer(sch & !priv & !sup),
    d_public_univ    = as.integer(univ & !sup & !.rx(xn, "\\b(FOUNDATION|ATHLETIC)\\b")),
    d_library        = as.integer(lib & !sup),
    d_gov_agency     = as.integer(gov & !sup),
    d_team_no_booster = as.integer(team & !sup),
    d_public_body    = as.integer(((sch & !priv) | univ | lib | gov) & !sup),
    d_church         = as.integer(.rx(xn, CHURCH_RX) & !.rx(xn, "\\b(FOUNDATION|FUND|SCHOOL|PRESCHOOL)\\b")),
    d_pta_state      = as.integer(.rx(xn, PTA_STATE_RX)),
    d_business       = as.integer(.rx(xn, BUSINESS_RX)),
    d_n_tokens       = lengths(strsplit(xn, " "))
  )
}

# crowding of the candidate list (from candidates_full): how many distinct EINs score high on name
pf_detect_crowding <- function(full) {
  full[, .(d_n_hi90 = log1p(uniqueN(ein_d[cmp_name >= 0.9])),
           d_n_hi95 = log1p(uniqueN(ein_d[cmp_name >= 0.95])),
           d_best_cmp = max(cmp_name),
           d_no_good_cand = as.integer(max(cmp_name) < 0.8)), by = grant_id]
}

pf_detect_all <- function(names_dt, full) {
  out <- cbind(names_dt[, .(grant_id)], pf_detect_person(names_dt$name_x), pf_detect_public(names_dt$name_x))
  merge(out, pf_detect_crowding(full), by = "grant_id", all.x = TRUE)
}
