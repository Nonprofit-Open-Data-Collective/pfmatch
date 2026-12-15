# Adjudicating the MAYBE tier

## The tier this is about

A pfmatch run sorts every grant identity into three tiers. On
`BASELINE-2026-10C`’s augmented arm, over 4,748 identities:

| tier  | identities | share  | what it means                      |
|:------|-----------:|:-------|:-----------------------------------|
| YES   |       2979 | 62.74% | accepted automatically             |
| MAYBE |       1044 | 21.99% | candidates surfaced, none decisive |
| NO    |        725 | 15.27% | nothing surfaced, or vetoed        |

The clear rate is **YES over identities, 62.74%**. YES+MAYBE is 84.73%
and is **not** a clear rate:
[`pf_status()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_status.md)
returns MAYBE precisely because the cascade could not choose, and
`dev/ADJUDICATION-PLAN.md` records two separate attempts to accept the
tier automatically, both of which failed. The second measured **72%
precision** on 200 cases after the first had measured 100% on 18.

So the 22 points between 62.74% and 84.73% were thought to be
recoverable only by review, and most of this vignette asks what kind of
reviewer is worth paying for. A third attempt at automatic acceptance, a
trained model with a fixed threshold, held its precision on a locked
holdout; it is described in [A model that accepts part of the
tier](#a-model-that-accepts-part-of-the-tier).

## What a reviewer is given

[`pf_adjudicate()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_adjudicate.md)
builds the packet: up to five candidate EINs per grant with BMF name,
address, NTEE code and definition, activity text, subsection, assets and
revenue, plus the filed grant and the filing foundation’s own sector. On
top of that, for **every** candidate and not just the top pick, the
NTEEv2 description and the Form 990 Part III mission and program text —
which on 56 otherwise-unresolvable cases decided 45.

Two fields in that packet carry more weight than their size suggests.

**`cand_name` is not the whole name.** The BMF’s own display name
differs from the matched name on 29% of candidate rows, and where it
differs it often settles the case: two candidates both matched as “Wake
Forest University” are in fact *Mortar Board* and *Psi Chi The
International Honor Society in Psychology*. Omit it and the case reads
as an unresolvable same-name tie.

**`NONE` has to be a first-class answer.** In the labelled sets, roughly
a quarter of cases have no correct candidate in the packet at all. A
reviewer that cannot decline will manufacture exactly that many false
positives, and a scoring scheme that assumes an answer exists will not
notice.

## Three strategies

Each adjudicates the same frozen packet. They differ in the model and in
whether the reviewer may leave the packet and search the web.

**light** — Haiku 5.5, packet only, one request per case, structured
JSON out. This is the only tier that is obviously affordable at a
million cases.

**deep** — Opus 5.5 at high effort, still packet only. Same text, same
instructions, bigger model.

**deep + search** — Opus 5.5 with the server-side web search tool,
instructed to establish who the filed recipient actually is before
deciding, and to record what it found. This is the only configuration
that can discover the right answer is *absent* rather than merely
unproven.

**cascade** — light everywhere, escalating only the cases light itself
flags low-confidence (14–16% of the tier) to one of the deep tiers.

## Clearance, quality, and cost

Clearance is measured on 68 MAYBEs drawn simple-random and
post-stratified on the tier’s tie rate. Precision and accuracy are
measured on 200 cases with hand-adjudicated answers. Cost is token cost
per case with cache traffic included, **expressed as a ratio with light
set to 1**.

| strategy | model | web | clears | precision on what it clears | overall accuracy | cost (light = 1) |
|:---|:---|:---|:---|:---|:---|:---|
| light | Haiku 5.5 | no | 57.8% | 100.0% | 82.5% | 1 |
| deep | Opus 5.5 | no | 74.2% | 99.3% | 94.5% | 44 |
| deep + search | Opus 5.5 | yes | 70.7% | 97.1% | 90.5% | 102 |
| cascade to deep | Haiku then Opus | no | 67.2% | 99.3% | 90.0% | 7 |
| cascade to deep + search | Haiku then Opus | yes | 64.8% | 97.8% | 89.0% | 15 |

*Precision* is the share of an arm’s own `MATCH` verdicts that name the
right EIN. *Accuracy* is the share of all its verdicts that are right,
including its declines. The two differ because an arm can be cautious:
light commits to only 59% of cases and is right on every one of them.

Three things to read out of that table.

**Precision is not the problem.** Every tier is at or near 100% on what
it commits to — 118 of 118 for light, 143 of 144 for deep. These
reviewers do not invent matches. They differ almost entirely in how
*much* they are willing to clear, which makes clearance, not precision,
the lever.

**light is extraordinary value.** At 1/44th the cost of deep it clears
57.8% of the tier with perfect precision on this sample. It is not as
good — its overall accuracy is 82.5% against 94.5% — but its errors are
declines, not false matches.

**deep + search is dominated.** It clears less than deep (70.7% vs
74.2%), is less precise (97.1% vs 99.3%), is less accurate (90.5% vs
94.5%), and costs **2.3 times more**. There is no column in which it
wins.

## Where that leaves the match rate

The honest figure is `YES + (MAYBE × clearance × precision)` — a MAYBE
cleared to the wrong EIN is not a match, it is a silent error that is
never reviewed again.

| adjudication strategy    | MAYBEs won | overall match rate | cost (light = 1) |
|:-------------------------|:-----------|:-------------------|:-----------------|
| none (the cascade alone) | –          | 62.74%             | 0                |
| light                    | 603        | 75.44%             | 1                |
| deep                     | 770        | 78.95%             | 44               |
| deep + search            | 717        | 77.84%             | 102              |
| cascade to deep          | 696        | 77.41%             | 7                |
| ceiling (YES + MAYBE)    | 1,044      | 84.73%             | –                |

So adjudication moves the match rate from **62.74% to between 75% and
79%**, and the choice of tier is worth about **3.5 points** while the
choice of *whether to adjudicate at all* is worth **12 to 16**.

The cost-quality frontier has three points on it and two of them are not
obvious:

- **light, at cost 1, buys 12.7 of those points.**
- **cascade to deep, at cost 7, buys 14.7.**
- **deep everywhere, at cost 44, buys 16.2.**

`deep + search` and `cascade to deep + search` are both off the frontier
— strictly worse and strictly dearer. Whether the last 1.5 points are
worth going from cost 7 to cost 44 depends on what an uncleared MAYBE
costs downstream, which is a judgement this vignette cannot make for
you.

## A model that accepts part of the tier

The model lab (`data-dev/model-lab/`, design in npmatch’s
`dev/REFINEMENT-LAB-FRAMEWORK.md`) trained a gradient-boosted model on
every candidate pair of labelled MAYBE identities, 182 features each:
name, address, place, the funder’s other grants, the candidate’s own
filed text and size. For each identity the model scores every candidate;
an identity is accepted when the top score clears a threshold, set once
on the training labels so that 95% of what it accepts is right. Two
guards come with it:

- **Truncation.** Filed names are often cut at 30 to 40 characters
  (`... HEALTH SERVICES FOUN`, `... ALUMNI ASSOCIA`). Seven features
  mark a candidate whose name completes the cut word; without them the
  model preferred the candidate that simply lacks the word (the
  hospital, not its foundation).
- **A person in care of a school.** `JANE DOE C/O LORAS COLLEGE` is a
  scholarship to a person, so it is never accepted, whatever the score.

Each version was tested once on a fresh draw that no part of it had
seen, with its threshold frozen beforehand. The draws are stratified by
tier, pass and purpose, and labelled by Opus 5.5 with web search under
`dev/TRUTH-LABELING-PROTOCOL.md`; cases the labeller left `UNRESOLVED`
are dropped (12 and 15 of 200).

| system | training identities | holdout | accepted | wrong | precision | error, 95% upper bound |
|:---|:---|:---|:---|:---|:---|:---|
| the cascade’s own YES | – | 2 | 8 | 2 | 75.0% | 60.0% |
| round-2 model, re-pick allowed | 435 | 1 | 75 | 9 | 88.0% | 20.0% |
| round-2 model, keep the pick | 435 | 1 | 57 | 5 | 91.2% | 17.6% |
| round-3 model without truncation features | 621 | 2 | 57 | 3 | 94.7% | 13.0% |
| round-3 model, re-pick allowed | 621 | 2 | 52 | 1 | 98.1% | 8.8% |
| round-3 model, keep the pick | 621 | 2 | 49 | 1 | 98.0% | 9.3% |

The round-2 model failed: at 88% on holdout 1 it was not packaged. Its
errors were mostly truncated names and a person in care of a college.
Both guards were added for round 3, and the model was retrained on 621
identities. On holdout 2 it accepted **52 of 185 identities with one
error, 98.1%**.

- **The one error is not an error under the project’s convention.** The
  grant was to `SOUTHERN REGIONAL TECHNICAL COLLEGE`, a public college,
  and the model accepted the college’s foundation. The labeller called
  that not-exempt with no match. The project has since settled that a
  gift to a public body links to its support organisation (see below),
  so the foundation is the right answer and holdout 2 has **no wrong
  acceptances (0 of 52; error up to 5.6%)**.
- **By label confidence:** 37 accepted cases labelled high confidence,
  none wrong; 13 medium, one wrong; 2 low.
- **Keeping the cascade’s pick** (accept only when the model’s top
  candidate is the cascade’s pick) gave the same precision on holdout 2
  and accepts three fewer. It is the safer mode: it never changes an
  EIN, it only promotes one.
- **The truncation features matter.** The same round-3 model without
  them accepted 57 with 3 wrong (94.7%).
- **The package only touches MAYBE.** The 52 count every holdout
  identity; under the current cascade 6 of them are already YES or NO,
  so
  [`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
  promotes 46 (re-pick allowed) or 43 (keep the pick). On holdout 2 it
  reproduces the lab’s probabilities exactly.

### How much of the tier it clears

A simple random draw of 400 from the 22,490 MAYBE identities of the
production run (`data-dev/model-lab/09-random/`), scored with the frozen
model and thresholds:

- the current cascade already clears 27 of the 400 to YES (the run
  predates later cascade fixes);
- the model promotes **120 of the remaining MAYBEs: 30.0% of the draw
  (95% CI 25.5 to 34.8)**, about 6,700 identities at tier scale;
- keeping the cascade’s pick it promotes 113.

All 162 identities accepted in either mode were then labelled blind (the
labellers saw the cascade’s pick, not the model’s); 7 came back
`UNRESOLVED` and are dropped. Precision on MAYBE identities is lower
here than on holdout 2:

| mode | promoted | wrong (as labelled) | precision (as labelled) | error, 95% upper bound | precision, support arm counts | error, 95% upper bound |
|:---|:---|:---|:---|:---|:---|:---|
| keep the cascade’s pick (default) | 108 | 5 | 95.4% | 9.5% | 98.1% | 5.7% |
| re-pick allowed | 116 | 9 | 92.2% | 13.1% | 95.7% | 8.8% |

- **Keep the pick.** The re-picks are where the extra errors are: 4 of
  the 24 identities whose pick the model changed are wrong (83%).
- **Most errors are the convention question again.** Four of the nine
  are a public body credited to its support organisation: an elementary
  school to its PTO, a county school system to its foundation, a fire
  department to its “friends of” group. The labellers called these
  not-exempt with no EIN. **The project’s convention (settled
  2026-12-14, in `dev/TRUTH-LABELING-PROTOCOL.md`) is that such a grant
  links to the support organisation**, so these four are right, and
  keep-pick precision is **98.1% (106 of 108)**. The remaining errors
  are siblings and chapters: a camp credited to a different camp of the
  same movement, a Communities In Schools chapter, a temple’s preschool,
  two organisations sharing a name.
- **Blocking public bodies outright does not fix it.** On this draw, a
  guard built on
  [`pf_recipient_kind()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_recipient_kind.md)
  stops 6 promotions, only 2 of them wrong (public libraries are often
  their own exempt organisations), and misses the two `ELEM SCHOOL`
  cases.

### Round 4: retrained under the support-organisation rule

Once the convention was settled, the 81 training groups labelled
not-exempt (mostly public bodies) were relabelled under it: 42 now point
to a support organisation (31 of them among the candidates the matcher
retrieves), 28 stay not-exempt, and 9 could not be resolved and were
dropped. The model was retrained on 797 groups (the 435 gold, both
holdouts), with the same features and settings, and both heads were
frozen and scored on a second simple random draw of 400 MAYBE identities
(`data-dev/model-lab/11-random2/`). Every case either head accepted
(190) was labelled blind under the new rule:

| head | mode | MAYBE promoted (share of draw) | wrong | precision | error, 95% upper bound |
|:---|:---|:---|:---|:---|:---|
| round 3 (old labels) | keep the pick | 120 (30.0%) | 3 of 115 | 97.4% | 6.6% |
| round 3 (old labels) | re-pick allowed | 122 (30.5%) | 4 of 116 | 96.6% | 7.7% |
| round 4 (support-arm labels) | keep the pick | 146 (36.5%) | 4 of 138 | 97.1% | 6.5% |
| round 4 (support-arm labels) | re-pick allowed | 135 (33.8%) | 4 of 128 | 96.9% | 7.0% |

- **Round 4 clears more at the same precision**: 146 of 400 in the
  default mode against 120, about 8,200 identities at tier scale against
  6,700. It is the packaged head now.
- **The errors left are not public bodies.** Two are churches or
  foundations the labeller could not find in the BMF at all; the rest
  are a sibling camp, a chapter, a zoo’s society versus its foundation,
  a university’s foundation versus another campus body.
- **This draw contained no public-body errors for either head**, so it
  does not show the relabelling fixing that class; it shows the
  relabelled model promoting more without losing precision. On the
  training data (out of fold) the round-4 head accepts 5 of the
  relabelled public-body groups in free mode, all right; round 3
  accepted none.

[`pf_promote_maybe()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_maybe.md)
applies the model: it moves a MAYBE to YES and records `promote_p` and
`promote_reason`. It is opt-in and needs the suggested package
`xgboost`. Its features need the run’s reference and BMF data, which
[`pf_promote_context()`](https://nonprofit-open-data-collective.github.io/pfmatch/reference/pf_promote_context.md)
collects.

What this does not establish:

- **One holdout of 185.** With 1 error in 52 the error rate could be as
  high as 8.8% (one-sided 95%). A larger labelled draw would narrow
  that.
- **The labels predate the convention.** Training and holdout labels
  were made when a public body counted as having no EIN; the figures
  above re-read only the accepted cases. The model was therefore trained
  to *avoid* support organisations and finds some of them anyway;
  relabelling the training set should raise how many public-body grants
  it accepts, and needs a fresh holdout to measure.
- **The not-exempt guard now works against the convention.**
  `pf_link(not_exempt_guard = TRUE)` sends a public-school MAYBE to NO
  even when its PTO is a candidate. Leave it off, or limit it to
  `"person_care_of_edu"`, until it learns to spare support
  organisations.
- **The labels are a model’s.** The same labeller produced the training
  and the holdout labels, so a convention it applies consistently is
  invisible here.
- **The companion reject head is not ready.** A second model that sends
  MAYBEs to NO reached 85% on holdout 2 (20 sent, 3 recoverable lost),
  below its 95% target, and is not packaged.

## Why confidence is the thing to route on

Each tier reports its own confidence. On the 200 labelled cases that
self-report separates right answers from wrong ones very sharply (Fisher
exact, high+medium vs low, *p* \< 0.00001):

| stated confidence | light          | deep             | deep + search   |
|:------------------|:---------------|:-----------------|:----------------|
| high              | 98/98 = 100.0% | 136/136 = 100.0% | 162/166 = 97.6% |
| medium            | 60/74 = 81.1%  | 47/54 = 87.0%    | 18/28 = 64.3%   |
| low               | 7/28 = 25.0%   | 6/10 = 60.0%     | 1/6 = 16.7%     |

A high-confidence verdict from light or deep was right on **every one**
of 98 and 136 cases respectively. That is what makes the cascade work:
the cheap tier knows which of its answers not to trust, so escalation
can be targeted at the 14% it flags rather than sprayed across the tier.

It also means the cheap tier’s *failures announce themselves*, which is
exactly what the geographic auto-accept rule could not do — that rule
was 72% precise and silent about which 28%.

By evidence class, light’s weak spot is `INFER`: 65.5% correct, against
95.4% for `QUOTE` and 100% for `NTEE`. Reasoning over the whole packet
without a quotable fact is where it goes wrong, and `INFER` plus low
confidence is a better escalation trigger than either alone.

## The search result, and what it actually means

Search was expected to be the most valuable tier. It is not, and the
ablation — Opus at the same effort on the identical packet with search
removed — says so on 227 paired cases (exact McNemar on discordant
pairs):

| comparison | discordant pairs | gained / lost | p | reading |
|:---|:---|:---|:---|:---|
| model: light to deep | 32 | 29 / 3 | \< 0.0001 | deep is better |
| search: deep to deep + search | 9 | 1 / 8 | 0.039 | search is WORSE |
| total: light to deep + search | 35 | 27 / 8 | 0.0019 | deep + search is better |

**The model effect is large and certain. The search effect is
significant in the wrong direction**: search fixed 0 cases and broke 8.

That finding needs its mechanism stated, because “search makes it worse”
is not quite what happened. Every one of the eight is search holding a
*stricter standard of entity identity* than the human labellers did:

- `ERLANGER LIONS CLUB` — search found the club’s own EIN (61-6034245),
  saw it was not among the candidates, and answered `NONE`. The label
  accepts the candidate as correct.
- `HABITAT FOR HUMANITY NEW YORK CITY AND WESTCHESTER COUNTY` — search
  found the filed name is exactly the legal name of a *different* EIN,
  and declined.
- `BUNKER HILL COMMUNITY COLLEGE` — search noted the candidate is the
  college’s separate foundation, not the college, and declined.

In each, search is arguably *more* right than the label, except that
under the convention later settled for public bodies (below) the label
is right about Bunker Hill: a gift to a public college links to its
foundation. The labels encode “the best available BMF row”; search
applies “the exact legal entity”. Those are different conventions, and
at the time of this comparison the project had not written down which
one it means — `dev/ADJUDICATION-PLAN.md` flagged the
entity-versus-fundraising-arm question as unsettled policy, and that is
precisely what is biting here. It has since been settled for public
bodies (a gift links to the support organisation); for an exempt
operating entity and its own foundation the grant purpose still decides.

So the defensible conclusion is narrower than the p-value: **against the
convention these labels encode, search costs accuracy and money.**
Settle the convention before concluding search is useless.

One thing search does that nothing else can: it establishes that an
answer is **absent**. 39 of its verdicts came back `CONTRADICTED` — it
found the organisation and showed its EIN is not among the candidates. A
packet-only `NONE` means “I cannot tell”; a searched `NONE` means “I
checked”. The first needs a human, the second can be closed. That is
worth keeping for the residue even if it is wrong for the bulk.

Search also makes the model *surer* without making it righter: it puts
83% of verdicts at high confidence against deep’s 68%, while scoring
lower. Rising confidence with falling accuracy is the one pattern that
should worry anyone routing on confidence.

## What none of this establishes

- **Precision over the YES mass is still unmeasured.** Every
  ground-truth label this project holds came from a cell the pipeline
  itself produced, so nothing here speaks to the 62.74% that was never
  in doubt.
- **The accuracy figures are not tier-level.** They come from three
  separately-drawn label sets, one deliberately subsampled. Accuracy is
  reported within stratum in `dev/ADJ-CAL-RESULTS.log` for that reason,
  and the only unbiased clearance estimate is the 68-case random draw.
- **One run is one draw.** `temperature` cannot be set on this API
  version, so determinism is not available; run-to-run variance is
  measured by repeating a stage, not assumed away.
- **The packet shows five candidates.** On 7 of 100 cases the close band
  held more than five — 41, in one case — so a `NONE` can mean “not in
  the five” rather than “not in the BMF”.
- **Cost ratios are token costs.** Web search is billed per use on top,
  at about 2 searches per case, so the `deep + search` ratio of 102
  understates it.

## Reproducing

`dev/ADJUDICATION-EXPERIMENT.md` is the design note. The stages are
`dev/adjudicate-*.R`: a preflight, the packet builders, the three arms,
and the two scoring passes. They need `ANTHROPIC_API_KEY`; the packets
are frozen to disk so the arms and the scoring can be re-run without
touching the matcher.
