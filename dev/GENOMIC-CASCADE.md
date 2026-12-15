# A genome for the cascade: replacing human iteration with a structured search

*Development note, 2026-12-14. Status: proposal, nothing built.*
*Reads with `dev/DEVELOPMENT-PLAN.md` Part A (the stage-by-stage plan) and
`../npmatch/dev/REFINEMENT-LAB-FRAMEWORK.md` §4–5 (heterogeneity search; a
genome of rules), §10 (the executor problem), §14 (slim vs genetic test).*

## 1. Why a new genome

The framework's genome (§5) is a **flat, Pittsburgh-style rule set**: an ordered
list of `rule`, `fork`, `model`, `threshold` and `order` genes, scored as one
decision procedure for one task ("pick the match"). Forks exist, but only as a
scope on a block of genes.

The model lab did not work like that. Over rounds 1–4 and the retrieval study,
the gains came from **changing the shape of the problem**, one stage at a time:

| What we did by hand | Kind of change |
|---|---|
| Separate group-level reject head instead of detectors in the pair model (`05-detectors/`) | a node got **two heads with different units and features** |
| Re-pick vs keep the cascade's pick (`keep_pick`, `free`) | a **router** choosing between two actions at the accept node |
| Person c/o school guard; truncation features | a **gate** and a **node-local feature family** |
| Public bodies → their support organisation | a **split** of a hard category out of the ambiguous middle (plus a labelling convention) |
| Address-keyed retrieval pass (`12-retrieval/`, `13-address/`) | a new **candidate generator** at the retrieval node |
| Thresholds `t95`, `tk`, frozen before each holdout | a **head threshold** solved for a precision target |

Each of these is a move in a space whose points are **trees of three-way
decisions**, not rule lists. This note proposes a genome for that space and a
search over it, so the loop can propose and test such moves itself. People and
agents keep the parts no search can do (§7).

### 1b. The baseline a genome has to beat (round 4, 2026-12-14)

The current system is the cascade plus the packaged promote head (r4, keep
pick). The table shows its decisions out of fold on the 797 labelled groups,
split by what the recipient really is. 749 of the 797 come from the
cascade's MAYBE tier, so these are the hard cases, not a random sample of
grants. Source: `10-round4/oof4.rds` (`noN_trunc`) joined to
`10-round4/groups4.csv`.

| Recipient (label) | Groups | YES right | YES wrong | NO | MAYBE |
|---|---:|---:|---:|---:|---:|
| Nonprofit in the BMF, right EIN among candidates | 586 | 288 | 6 | 3 | 289 |
| Nonprofit in the BMF, right EIN not retrieved | 104 | 0 | 5 | 15 | 84 |
| **Matchable, total** | **690** | **288 (42%)** | **11** | **18** | **373 (54%)** |
| No EIN findable (`NO_ORG_UNFINDABLE`) | 61 | – | 2 | 28 | 31 |
| Individual | 18 | – | 0 | 12 | 6 |
| Government, for-profit, not exempt | 28 | – | 2 | 7 | 19 |
| **No EIN to match, total** | **107** | – | **4** | **47 (44%)** | **56 (52%)** |

*Matchable nonprofits (690).*
- The right EIN is among the candidates for 586 (85%), and ranked first for
  517 (75%; 88% of those with it among the candidates).
- 294 are accepted, 288 of them right (98%).
- 18 are sent to NO, wrongly, since an EIN exists. 15 of those are the
  never-retrieved cases.
- Over half stay in MAYBE, including about 230 whose right EIN is ranked
  first.

*No EIN to match (107).* Wrong YES is rare (4). Only 44% are cleanly closed
as NO, and the rest wait in review. "Not exempt" includes government bodies,
for-profits and foreign payees; the labels have no separate international
category.

*Overall.* 303 YES with 15 wrong (95.0%):
- 6 are the wrong EIN with the right one available;
- 5 are a forced choice among wrong candidates;
- 4 have no EIN at all.

On the fresh random draw of MAYBE identities (`11-random2/`), the same head
promoted 36.5% at 97.1%. Only accepted cases were labelled there, so that
draw can't give this split.

What a better tree has to move, in order of size:
1. **Volume on matchable nonprofits.** About 230 right-but-unaccepted top
   picks.
2. **Retrieval.** 104 never retrieved; the address pass reaches 39 more, but
   accepts few of them.
3. **Closing non-organisations as NO.** 56 left in MAYBE.

Under §9d's yardstick, changes to any of these are measurable at 797 groups
only when they are large.

## 2. The unit of the genome: a node

Every node answers **one decision** for the cases routed to it, with three
outcomes and a router for what it cannot settle:

```
              cases entering node N (selected by N's entry gate)
                                   |
              node-local features computed on this population
                                   |
          +------------------------+------------------------+
          |                        |                        |
   ACCEPT head               REJECT head               (neither claims)
   p_acc >= t_acc            p_rej >= t_rej             AMBIGUOUS
   -> affirmative action     -> negative action              |
                                                          ROUTER
                                             +---------------+---------------+
                                             |               |               |
                                          child A         child B        terminal
                                       (easy subtype)  (hard subtype)  (MAYBE / LLM)
```

Five components, as you listed them, plus two the lab showed are needed:

1. **Decision**: what is being decided, and over what unit. The unit changes
   down the tree: *identity* (scope, accept, reject), *identity → candidate
   set* (retrieval), *pair set* (ranking). A node's decision type fixes its
   unit, its label and its allowed actions.
2. **Affirmative head**: a model tuned for precision on what it claims.
3. **Negative head**: a separate model, free to use other features and another
   unit (the reject head reads group features; the accept head reads pairs).
4. **Ambiguity**: not a third model but the complement of the two claims,
   *plus* the evidence of the two heads' scores, which the router reads.
   "Neither is confident" and "both are confident" (conflict) are different
   kinds of ambiguity and can go to different children.
5. **Router**: sends ambiguous cases to children. A child sees only the cases
   routed to it, so it can be specialised.
6. **Entry gate** *(added)*: the predicate that defines the node's population.
   It is the router's output seen from below, stored on the child so that a
   subtree is self-describing and can be moved or crossed over.
7. **Local features** *(added)*: features tabulated only over the node's
   population, out of fold. Examples: rank of the rule score among this
   node's cases; token frequency within public-body names; the base rate of
   "support organisation found" among cases in this ZIP3 in this node;
   target encoding of the funder within the node.

## 3. Genome schema

A genome is a tree of node genes plus a small set of global genes. Serialised
as YAML (JSON equivalent). Every gene is typed, and every referenced feature
must exist in the shared feature library (framework §10).

```yaml
genome:
  id: g-0412
  parents: [g-0388, g-0397]
  globals:                       # fixed by people, never mutated (section 7)
    unit: recipient identity (PFI-...)
    label_convention: TRUTH-LABELING-PROTOCOL 2026-12-14   # public body -> support org
    costs: {wrong_accept: 10, wrong_reject: 3, review: 1, llm_call: 0.2}
    precision_floor: {accept: 0.95, reject: 0.95}          # on the Beta lower bound
    feature_library: data-dev/model-lab/00-foundation/features.csv@r4
  candidate_pool: superset-13   # pre-computed union of all retrieval routes (section 5.3)
  root: n0

nodes:
  n0:
    decision: scope              # is this an exempt-org grant at all?
    unit: identity
    gate: "true"
    accept: {action: continue}
    reject:
      rules: [recipient_kind in (individual, foreign)]       # rule head
      action: OOS
    router: {type: rules, children: [{to: n1, when: "true"}]}

  n1:
    decision: retrieve           # is the right EIN among the candidates?
    unit: identity -> candidate set
    gate: "true"
    generators:                  # subset of the pool's route tags, with caps
      - {route: name_passes, cap: null}
      - {route: D3-address, cap: 20}
      - {route: support_org, cap: 12, gate: "kind == public_body"}
    shortlist: {rule_top: 30, cmp_name_min: 0.5, always_keep: [D3-address, rule_pick]}
    router: {type: rules, children: [{to: n2, when: "n_cand > 0"}, {to: NO, when: "n_cand == 0"}]}

  n2:
    decision: accept_pick        # is the pick right?
    unit: pair set -> identity
    gate: "true"
    features: {base: [-family:N, +trunc], local: [rank_in_node(rule_score), node_te(funder_ein)]}
    accept:
      model: {paradigm: xgboost, depth: 4, eta: 0.05, rounds: 350, colsample: 0.5}
      threshold: {solve: precision_lb >= 0.95}               # t95-style, solved, not evolved
      action: YES
      mode: keep_pick                                        # router-like switch: keep vs re-pick
    reject:
      model: {paradigm: ridge, unit: identity, features: [group_feats, detectors]}
      threshold: {solve: precision_lb >= 0.95}
      action: NO
    guards: [{if: person_co_edu, forbid: YES}]
    router:
      type: tree                 # learned router over meta-features + head scores
      inputs: [p_acc, p_rej, p_acc - p_rej, recipient_kind, pass, generic_name, n_cand]
      max_depth: 2
      children:
        - {to: n3, gate: "recipient_kind == public_body"}
        - {to: n4, gate: "generic_name == 1 & n_cand > 100"}
        - {to: MAYBE_LLM, gate: else}

  n3:
    decision: accept_pick        # public bodies: link to the support organisation
    unit: pair set -> identity
    gate: "recipient_kind == public_body"
    features: {base: [-family:N], local: [support_word_x_samecity, school_token_overlap]}
    accept: {model: {paradigm: glmnet}, threshold: {solve: precision_lb >= 0.95}, action: YES}
    reject: {rules: [no_support_org_candidate], action: NO}
    router: {type: rules, children: [{to: MAYBE_LLM, when: "true"}]}

  n4:
    decision: rank               # crowded national names: local chapter first
    ...

terminals:
  YES: {}
  NO: {}
  OOS: {}
  MAYBE_LLM: {layer: 1, escalate_if: "cheap_conf < 0.7"}
```

The tree, together with the router entries that name its children, is the
**structure**. The heads, features and router parameters are the **contents**.
The search treats them differently (§5).

### Gene types

| Gene | Lives in | Mutable by search | Notes |
|---|---|---|---|
| `node.decision` | node | rarely | type fixes unit, label and allowed actions |
| `node.gate` | node | yes | predicate over base features, detectors, head scores of the parent |
| `generator` | retrieval node | yes, slowly | a subset of pre-computed routes, with caps |
| `head` (accept / reject) | node | paradigm and features: yes; weights: no | weights are fitted inside the evaluation |
| `threshold` | head | no; *solved* | solved per node for the precision floor on the lower bound |
| `features.local` | node | yes | from a grammar of local aggregations (§3.1) |
| `router` | node | yes | `rules` (decision list) or `tree` (depth ≤ 2 over meta-features and head scores) |
| `guard` | node | yes | a hard veto on an action |
| `mode` | node | yes | action variants (keep vs re-pick) |
| `globals` | genome | **no** | conventions, costs, floors: human decisions |

### 3.1 Local-feature grammar

Local features are what makes a node more than a filter. They come from a
small grammar so that the search can generate them and the executor can
compute them:

```
local := agg(op, target, over, by)
  op     : rank | z | share | te (target encoding, out of fold) | idf
  target : any base feature or label
  over   : the node's population (always)
  by     : none | zip3 | state | funder | recipient_kind | pass
```

E.g. `agg(te, label, node, funder)` is "how often this funder's grants at this
node are matchable"; `agg(idf, name_token, node, none)` re-weights tokens by
how common they are *among the cases routed here*, which is what makes
"SCHOOL" uninformative at a public-body node and informative elsewhere.

## 4. Fitness: the whole tree, accounted node by node

A genome is scored by running the labelled groups through it with
**cross-fitting**: for each outer fold, gates and routers send cases, every
head is fitted on the other folds *of its own node's population*, thresholds
are solved on inner folds, and the held-out fold is decided.

```
utility = correct_YES + correct_NO
        - 10 * wrong_YES - 3 * wrong_NO
        - 1 * MAYBE - 0.2 * LLM_calls
```

with **constraints, not just a sum**:

* every terminal action in every node meets its precision floor **on the
  Beta lower bound** for that node's own counts. A tiny node with 9/9 right
  has a lower bound of 0.72 and cannot accept; this is what stops the search
  from cutting the data into lucky slivers;
* minimum node size (e.g. ≥ 60 labelled groups, ≥ 15 per class) before a
  node may own a head; below that it inherits its parent's head
  (partial pooling);
* complexity: nodes, literals, models, local features (MDL-style penalty);
* stability: sd of utility across fold draws.

Selection keeps a **Pareto front** over (utility, precision lower bound,
complexity, stability), as in framework §5.

**Measurement (from §9d).** Utility and vol95 are cut-off metrics. At about
800 labelled groups their paired noise is 4–6 points of accept volume, so two
genomes are compared **paired** (shared group bootstraps), and a difference
counts only when its interval excludes 0. The ranking metric (top-1 among
findable groups, or AUC for rejects) is about four times more sensitive; it
is the comparison metric during search. Utility and bv95 with intervals are
reported for the deployment decision.

The node-by-node accounting is also the deliverable: the evaluated genome *is*
the per-region confidence table of DEVELOPMENT-PLAN §A5 step 3, one row per
node and action.

## 5. The search: grow, anneal, lock

### 5.1 Two loops, because structure and contents are different problems

* **Inner loop (deterministic, inside every fitness evaluation):** given a
  structure, fit every head, solve every threshold, fit every learned router.
  Nothing here is evolved. This is the same split as architecture search with
  weight training inside: the GA does not search over model weights.
* **Outer loop (stochastic):** search over structure (gates, splits, routers,
  generators), and over head *specifications* (paradigm, feature masks,
  local features, modes, guards).

### 5.2 Growing a tree, many times

One **episode** grows a tree from the root, the way you describe:

1. Start from the current locked prefix (at first, just `n0`).
2. At each open node, fit the two heads; collect the ambiguous cases.
3. Run the **heterogeneity scout** on the ambiguous cases only: candidate
   pivots are base attributes (pass, purpose, recipient kind, dollar band,
   repeat recipient, address type, name length), detector flags, and **bands
   of the two head scores** (low-low, high-high conflict, near-threshold).
   Score each pivot by the **gain in node utility from splitting** (nested
   comparison, framework §4), on inner folds.
4. Sample a split in proportion to `exp(gain / T)` (temperature `T`), so
   that weaker splits are sometimes explored; or stop the node (a terminal)
   if no split beats stopping.
5. Recurse until size limits or depth limits stop it.

Many episodes give many trees. Each is mutated (§5.4) and evaluated; the best
are kept.

### 5.3 Simulated annealing with layer locking

Your instinct is right, and the reason is specific to cascades: **a change
upstream changes the population of every node below it.** If the root keeps
moving, no child can specialise, because its training data keeps shifting
(covariate shift by construction). So:

* **Temperature falls over generations.** Early: large structural moves
  accepted even when slightly worse (Metropolis rule, `p = exp(Δ/T)`). Late:
  only improvements.
* **Layers lock from the root down.** A layer is locked when its structure
  (gates, routers, generators) has been identical in the elite set for `k`
  generations **and** across at least two fold redraws. After that, mutations
  only touch layers below it, and the inner loop can cache the routed
  populations of the locked prefix, which makes evaluation much cheaper.
* **Thaw on demand.** A locked layer can be unlocked by an explicit,
  expensive move, e.g. a new retrieval route. The address pass is exactly such
  a move: it changes the candidate sets for every node below retrieval. Thaws
  are rare and logged.
* **Evaluation cost follows the lock.** Retrieval genes are the most
  expensive to evaluate (a re-match takes about an hour), so they live in the
  slowest timescale. The way out is a **candidate superset**: match once with
  every route on (name passes, D3-address, support-org, acronym, local
  chapter), tag each pair with the routes that produced it, and build features
  once. A retrieval gene is then a *filter* on the superset (routes + caps),
  and evaluating it costs seconds. `13-address/` is the first piece of that
  superset.

The result is close to **layer-wise training** in deep learning, or a
**curriculum**: settle the coarse decomposition, then refine within it.

### 5.4 Mutation and crossover operators

| Operator | What it changes | Source of proposals |
|---|---|---|
| Split | add a gate + child at an open node | heterogeneity scout (§5.2) |
| Merge | fold two siblings back into one | when their heads are interchangeable |
| Prune | replace a subtree by a terminal | low gain, small n |
| Re-gate | move a gate threshold or literal | SHAP thresholds of the parent head |
| Route by score | router reads `p_acc`, `p_rej`, conflict | default candidate, always proposed |
| Swap paradigm | xgboost / glmnet / ridge / FFT / rule list in one head | paradigm agents |
| Feature mask | add/remove a feature family in one head | ablation |
| Local feature | add a term from the grammar (§3.1) | grammar sampler; error reading |
| Guard | add/remove a hard veto | rule miner on wrong accepts |
| Mode | keep pick vs re-pick, etc. | enumerated |
| Generator | add/remove a retrieval route or change a cap | retrieval profiler (slow timescale) |
| **Crossover** | swap a **whole subtree** between two genomes whose entry gates select overlapping populations (Jaccard ≥ 0.8) | referee |

Crossover is meaningful here in a way it is not in a flat rule list: a
subtree is a self-contained solution *for a population*, and the gate says
which one. Two genomes that both carved out public bodies can exchange their
public-body subtrees.

As in the framework, **directed mutations** (from agents reading the elite's
errors) and **random mutations** (from the operator grammar) should both be
run, so the §14 test can show whether the agents add anything.

### 5.5 Populations

An **island model**: a few islands each start from a different root
decomposition (by recipient kind; by pass family; by head-score bands), with
rare migration of subtrees between islands. This keeps the population from
collapsing onto the first decomposition that works.

### 5.6 Crossover and combining genomes across runs

**Alignment comes first.** In Holland's strings, position *i* means the same
thing in both parents, so one-point crossover swaps like for like. In a tree
genome, node names and positions mean nothing across genomes. Two nodes are
**homologous** when their entry gates select mostly the same cases (Jaccard
of the routed case sets >= 0.8 on the pooled labelled data), whatever they
are called. Crossover only exchanges homologous material.

**What is inherited is the specification, not the fit.** A child inherits
gates, routers, head specs, guards and local features. Weights and
thresholds are re-fitted and re-solved on the child's own routed populations
(the inner loop), and fitness is never inherited.

**Three operators:**

1. **Subtree swap.** Replace parent A's subtree with parent B's homologous
   subtree, e.g. B's `public` node with its children.
2. **Within-node uniform crossover.** At a homologous node, take each gene
   from either parent: the accept head from A, the reject head from B,
   guards as a union, local features from either. Because the two heads are
   separate models, mixing them is natural.
3. **Router graft.** The child's router takes the union of both parents'
   children (A's `public` and `crowded`, B's `public` and `conflict`). The
   homologous `public` nodes are merged by operator 2, and router precedence
   is re-solved because the gates can overlap.

Example, with the same globals and candidate pool:

```yaml
# parent A (g-0412): accept: xgboost keep_pick; reject: ridge(group, detectors)
#   router -> public (glmnet; reject rule), crowded, MAYBE_LLM
# parent B (g-0397): accept: xgboost free; reject: xgboost(group, detectors, crowding)
#   guards: [person_co_edu, pta_state_no_school_token]
#   router -> public (xgboost; local: school_token_overlap), conflict, MAYBE_LLM
child g-0455:
  accept:
    accept: {from: A, model: xgboost, mode: keep_pick}
    reject: {from: B, model: xgboost, features: [group, detectors, crowding]}
    guards: [person_co_edu, pta_state_no_school_token]      # union
    router: {children: [public, crowded, conflict, MAYBE_LLM]}   # graft
  public:                         # homologous in A and B (Jaccard 0.91)
    accept: {from: B, model: xgboost}
    reject: {from: A, rules: [no_support_org_candidate]}
    features: {local: [support_word_same_city, school_token_overlap]}  # union
  crowded: {from: A}
  conflict: {from: B}
```

Holland's schema theorem gives the reason to prefer these operators. Short,
local building blocks (one guard, one head spec, one subtree) survive
crossover; long-range ones (a root router together with a leaf's model) are
easily broken. Homologous crossover keeps the blocks intact, and layer
locking removes the long-range part.

**Combining genomes from different data subsets or seeds.** Crossover is
for search. Combining a *set* of runs is a different job, done three ways:

* **Structural consensus (stability selection for splits).** Cluster nodes
  across the elite genomes of all runs by their populations. A node that
  appears in >= 70% of runs from different bootstraps or seeds is real
  heterogeneity; one that appears once is noise. This is the locking rule
  (section 5.3) applied across runs as well as across generations, and it
  gives the consensus tree.
* **Gene frequencies as a proposal model.** Count how often each gene (a
  guard, a local feature, a router literal, a head paradigm at a node type)
  appears among elites across runs, and sample new genomes from those
  frequencies. This is an estimation-of-distribution algorithm (EDA, the
  cross-entropy method). It combines what a population learned without
  needing aligned pairs of parents.
* **Bagging heads inside a shared structure.** Once the structure is agreed,
  heads fitted in different runs can be averaged at each node, with the
  thresholds then re-solved on the averaged score. Averaging only works
  where nodes are homologous. Across different structures, the only safe
  combination is a vote on final decisions, which gives up the per-node
  confidence table.

A building block that wins on one subset and nowhere else is suspect, so
stability across subsets (section 4) is part of fitness rather than an
afterthought.

## 6. The danger: about 800 labelled groups

Every split halves the data, and every evaluation peeks at the folds. The
guards, in order of importance:

1. **Lower bounds, not point estimates**, in every constraint and every
   selection step (§4). This penalises small nodes automatically.
2. **Honest estimation**: within each node, the split is chosen on one part of
   the training folds and its gain estimated on another (honest trees, as in
   causal forests).
3. **Fold redraws** every few generations; **inner folds** for thresholds.
4. **Partial pooling**: a small child shrinks towards its parent's head.
5. **Locked holdouts and simple random draws** are touched once, at the end
   (as with `07-holdout2/`, `09-random/`, `11-random2/`).
6. **Labels as part of the loop**: nodes whose lower bound is limited by n,
   not by error rate, ask for labels (section 6b).
7. **Noise floor**: no node may claim precision beyond the double-labelling
   agreement rate (DEVELOPMENT-PLAN §A5 step 2).

## 6b. Labels per node: an adaptive, design-based sample

Section 6 item 6 only says that small nodes ask for labels. This is a
larger part of the design than that, for one reason: **a generic sample
allocates labels in proportion to the population, and a node's information
need is not proportional to its size.** A node holding 3% of MAYBE gets about
24 of 800 generic labels: too few to fit a head, and a 24/24 record still has a
Beta lower bound near 0.89, below the floor. The deep nodes are where the
search wants to work, and a generic set starves them.

The lab already showed both sides of this:

* the targeted relabel of 81 public-body groups (`10-round4/`) gave the
  largest single gain of the lab;
* the stratified holdout said 98.1% and the simple random draw said 95.4%:
  a tailored sample that is *not reweighted* misstates precision.

### Three uses of labels, three sampling rules

| Use | What it needs | Rule |
|---|---|---|
| **Train a head** | cases where the head is uncertain or a subtype is rare | sample freely: near the node's thresholds, in rare subtypes, in disagreement between heads (active learning) |
| **Certify an action** (the precision floor) | an unbiased estimate in the node's own region | a probability sample *within* the region, weighted by 1/π (Horvitz-Thompson); for accepts, label only what the node accepts |
| **Choose structure** (is a split worth it?) | enough cases on both sides of a candidate split | oversample the smaller side of the pivots the scout ranks highest |

### Inclusion probabilities over the pool, not the node

Every label request records its **inclusion probability with respect to the
whole unlabelled pool** (the TRI-V2 identities), not to the node that asked
for it. So when the tree changes and a case lands in another node, its label
is still usable with a correct weight there. Without this, every thaw
(section 5.3) would throw the labels away.

### Quasi-Bayesian allocation

* Each node and action carries a **Beta posterior** on its precision, with a
  prior borrowed from its parent (partial pooling): a new public-body node
  starts from the accept node's 97% with the weight of a few labels, not from
  zero.
* The next labelling batch goes to the nodes where a label has the most
  **decision value**: the probability that more labels move the lower bound
  across the floor (an action switches on or off), times the volume of cases
  that action would cover in the full file. A node that is 99% certain or
  hopeless gets none.
* Within a node, the batch is split between the training rule (uncertain
  cases) and the certification rule (a random sample of the accepted
  region), and always keeps a small **pure random stream** across the whole
  pool (framework section 6), which is what detects regions the tree has not
  noticed.

### Coupling to annealing

Buy tailored labels for **locked** layers. While a layer is still moving, its
nodes' populations are unstable and node-targeted labels are partly wasted;
the early generations run on the generic set plus the random stream. Label
budget follows the lock, root to leaves, the same order as the search.

### Does a generic set work just as well?

At the top of the tree, yes: the scope, retrieval and first accept nodes see
most cases, and the 799 groups we have are enough there. Below the first one
or two splits, no. The generic set cannot certify small regions, and it spends
most of its labels on easy cases that the heads already settle. Expected gain
of the adaptive design: the same certified coverage for a fraction of the
labels (as the accept-only labelling of `11-random2/` did, at about a third of
the cost), and certifiable nodes that a generic set never reaches.

## 6c. Theory to test: a cheap node probe before any search

*Status: failed twice. Retrospectively (section 9b) it scored 3 of 5. Revised, on twelve planted moments (section 9c), it scored 6 of 12, below a constant "buy labels" rule (7 of 12). Large headroom is reliable. Re-scoring with paired intervals (section 9d) showed most of 9c's hindsight answers were themselves noise: at ~400 groups only very large gains are measurable. The probe can't be re-tested until there are fresh labels.*

Full lab search at a node (paradigm agents, rule mining, heterogeneity
scouting, tuned models) costs hours and many peeks at the folds. Most new
nodes will not repay it. The claim to test is that **a fixed, generic recipe
run in minutes on the node's own cases tells us which of four things to do
next**: stop, buy labels, search models, or look for new information.

### The probe

Run on the node's labelled cases, out of fold, with no tuning:

| Measure | How | What it estimates |
|---|---|---|
| **Floor** | the parent node's heads, applied unchanged to this node's cases | what the node gets for free, with no new model |
| **Ceiling** | a generic ensemble: default boosting + penalised logit + random forest, averaged; all base features plus the node's local-feature grammar at defaults | roughly the best that model search can reach with the features we have. A tuned search rarely beats a well-set boosting model by much |
| **Headroom** | ceiling minus floor, in node utility and in accepted volume at the precision floor | whether a model of its own is worth having at all |
| **Signal** | the same ensemble on shuffled labels, 20 times | whether there is anything to learn: if the real score is inside the shuffled spread, nothing is |
| **Learning curve** | the ensemble at 25, 50, 75 and 100% of the node's labels; fit an inverse power law | whether more labels would still raise the ceiling |
| **Reachability** | the best lower bound the node's n can support (`0.05^(1/n)` if every accepted label is right), and the ensemble's lower bound at its best threshold | whether certification is possible at this n at all |
| **Disagreement** | where the three ensemble members, and the parent heads, all disagree with the label | a cheap pointer to label noise or missing information (read a sample of these) |

### The decision it supports

| Signal | Headroom | Curve still rising | Reachable | Do |
|---|---|---|---|---|
| no | – | – | – | **stop**: terminal MAYBE/LLM; read the disagreement cases for missing data |
| yes | small | no | yes | **stop splitting**: keep the parent's heads (partial pooling) |
| yes | any | yes | no | **buy labels** for this node (section 6b), then probe again |
| yes | large | no | yes | **search**: full lab treatment, models and rules |
| yes | large, but the disagreement sample is label disputes or absent facts | – | – | **new information**, not search: conventions, data, features |

The probe is the quick version of stopping rules 2, 3 and 5 (section 6): it
measures them before anything expensive runs. In the genetic search it is
also a cheap **fitness pre-screen**: a proposed split whose children show
no headroom over their parent is rejected without a full evaluation.

### Why it might fail

* **The ensemble ceiling is not a ceiling** where the gain comes from
  *features*, not models. The public-body gain came from a convention and a
  local feature, which a generic ensemble on base features would not see.
  This is why the local-feature grammar is included at defaults, and why
  "new information" is one of the outcomes.
* **Small nodes give noisy probes.** At n = 60 the ceiling's interval is
  wide. Report every probe figure with its fold interval, and treat "headroom
  inside the interval" as "no".
* **Selection on the probe is itself a peek.** Probes use inner folds only.

## 7. What stays with people

The search optimises inside a fixed frame. Three kinds of change that moved
the lab most are outside it:

* **Label conventions.** The public-body rule changed *what counts as right*;
  no fitness function can choose its own labels. Conventions are `globals`.
* **New data.** Schedule I aliases, e-file affiliates, out-of-reference EINs:
  a route the superset cannot contain cannot be found by search.
* **New base features** that need code or data (as distinct from local
  features from the grammar).

The search's job is to exhaust what the current frame allows and to *point
at* the frame's limits: nodes that stay ambiguous whatever the split, with
errors that are label disputes or missing data.

## 8. Executor: interpret in the lab, compile to ship

Following framework §10:

* **Lab:** a small interpreter, `run_genome(genome, superset, folds)`,
  around 300–400 lines of R over the shared feature table. It routes, fits
  heads by cross-fitting, solves thresholds, and returns decisions plus the
  node-level accounting table.
* **Ship:** the winning genome is compiled into package code, as the promote
  head already is: gates and guards become R predicates, heads become saved
  models under `inst/extdata/`, routers become rule lists. A round-trip test
  checks that the package reproduces the lab's out-of-fold decisions exactly,
  as `package-check4.R` does now (per-pair max |dp| = 0).

## 9. A first experiment

**Can the search rediscover what we found by hand?**

1. **Seed** `g0` = today's cascade as a genome: scope rules → retrieval (name
   passes) → accept node with the r4 head (keep pick), ridge reject head,
   person c/o guard → MAYBE.
2. **Withhold** three hand findings from the seed and from the operator
   proposals' *hints*: the public-body split, the separate group-level reject
   head (start with the detectors inside the pair model), and keep vs re-pick.
3. **Run** grow-anneal-lock on the 797 round-4 groups over the address
   superset, with random mutations only (arm D), then with agent-directed
   mutations (arm C).
4. **Pass** if, within a fixed budget, the elite genomes contain equivalents
   of at least two of the three, and their lower-bound utility on
   `11-random2/` is at least the hand-built cascade's (36.5% of MAYBE
   promoted at 97.1%).
5. **Then** let it search forward: the router over head scores at the accept
   node, a public-body node with local features, a crowded-name node.

If the search cannot rediscover the hand findings, it will not find new ones
at this data size, and the slim tiers (1–3) remain the method. That is the
decision rule of framework §14, applied to the tree genome.

## 9b. Test of the node probe (retrospective, then forward)

**Question.** Does the probe's headroom predict the gain that full lab
search actually delivered, at a small fraction of its cost?

**Retrospective test on lab history (no new labels).** Re-run the probe on
the data that existed at the *start* of each piece of lab work, and compare
with what the work later achieved:

| Node and moment | What full search achieved | Probe should say |
|---|---|---|
| accept node, round 1 (`00-foundation/`, gold only) | MAYBE promotion from none to 36.5% at 97% by round 4 | large headroom, search |
| reject side, rounds 2-3 (`05-detectors/`, `08-round3/`) | stuck at 85-89%, below the 95% floor | signal yes, unreachable at the floor: buy labels or new information |
| public bodies, before the convention (round 3 frame) | little from models; the gain came from relabelling | disagreement sample = label disputes: new information |
| public bodies, after relabelling (`10-round4/`) | free accepts 0 -> 5, all right | headroom, small n: buy labels |
| detectors inside the pair model (`05-detectors/`) | top-1 fell 76.3 -> 75.1 | no headroom over parent |

**Forward test.** In the first genetic run (section 9), probe every proposed
node before its full evaluation and record both. Report the rank
correlation between probe headroom and realised gain over all nodes.

**Pass, fixed in advance.**
* Retrospective: the probe's recommendation matches the hindsight action in
  at least 4 of the 5 cases above.
* Forward: rank correlation of at least 0.6 between probe headroom and
  realised gain; at least 80% of nodes the probe calls "stop" gain less than
  their interval under full search.
* Cost: under 5% of the full evaluation's compute per node.

**Result (2026-12-14, `data-dev/model-lab/14-probe/`, `PROBE.txt`): FAIL,
3 of 5** against the pre-registered bar of 4.

| Moment | Floor -> ceiling (vol95) | Headroom, 90% interval | Curve per doubling | Probe call | Hindsight |
|---|---|---|---|---|---|
| M1 accept node, round 1 | 0.000 -> 0.323 | +0.32 [+0.12, +0.44] | flat | NEW INFORMATION | SEARCH (miss) |
| M2 reject side | 0.042 -> 0.121 | +0.08 [+0.04, +0.10] | flat | NEW INFORMATION | labels or new information (hit) |
| M3 public bodies, before | 0.058 -> 0.096 | +0.04 [0.00, +0.10] | flat | NEW INFORMATION | NEW INFORMATION (hit) |
| M4 public bodies, after | 0.162 -> 0.074 | -0.09 | rising (+2.4) | BUY LABELS | BUY LABELS (hit) |
| M5 detectors in the pair model | 0.323 -> 0.356 | +0.03 [-0.06, +0.20] | flat | NEW INFORMATION | STOP (miss) |

What worked and what did not:

* **Headroom worked.** It was large where search later paid (M1: the generic
  ensemble alone lifted the cascade from no safe accepts to 32% of groups at
  95%, top-1 0.68 -> 0.86) and inside its interval where it did not (M5).
* **The learning curve worked.** It was rising only at M4, the one node where
  labels were the lever.
* **The reachability rule broke the decision.** It demanded a 95% *lower
  bound*, and no node in the lab clears that, not even M1 (433 groups, 32%
  at a point precision of 95%). The lab itself certified on point precision
  out of fold, then on a fresh random draw. Because "unreachable" sat early
  in the decision list, it overrode headroom everywhere: three of five calls
  became NEW INFORMATION for that reason alone.
* **The disagreement flag was too loose.** Errors shared by every model are
  common at any node (26 of 46 at M1), so the count does not separate label
  disputes from hard cases. It has to be a read, not a count.
* **Node-only ensembles are too small at 50-70 groups.** At M3 and M4 the
  generic ensemble did *worse* than the parent head (the parent learned from
  ~800 groups). A ceiling at a small node must be fitted on the parent's
  population with the node as a feature (partial pooling), or it measures
  sample size rather than headroom.

**Revised probe, to be tested on new moments (not these five, which would
now be in-sample):** reachability on the deployment standard (point
precision out of fold, then a fresh draw), placed after headroom in the
decision list; the disagreement flag replaced by reading a sample; the
ceiling fitted with partial pooling at nodes under ~150 groups; and more
than five test moments, because a 4-of-5 bar is decided by single cases.

### 9c. Second test: the revised probe on twelve planted moments

*Pre-registered 2026-12-14, before any code for it ran (`data-dev/model-lab/15-probe2/`).*

**Why planted moments.** Lab history has no more clean moments with a known
answer: the five above are used, and most later steps mixed several levers at
once (round 4 relabelled *and* added labels). So the new moments are built on
the round-4 frame (797 groups), and the right answer for each one is
**measured**, not remembered. Each moment hides something from the probe:
half the labels, a feature family, or a better model. Then an oracle that
can see the hidden part measures what each lever is actually worth.

**Set-up.** The 797 groups are split in half within each lab fold (seed
20261215): the probe sees half S (about 400 groups); the other half R is the
label reserve. Every number is out of fold on S's groups, with the lab's folds.
The metric is vol95: the share of the node's groups accepted (pick moments) or
rejected (reject moments) at 95% point precision.

**The twelve moments.**

| # | Node | Task | Probe sees | Hidden from the probe (W) | Floor (current model) |
|---|---|---|---|---|---|
| 1 | all of S | pick | base features minus family P (funder history, address anchor, program text, arms) | P | lab xgboost on what it sees |
| 2 | all of S | pick | all base features | – | the cascade's rule score |
| 3 | all of S | pick | all base features | – | lab xgboost |
| 4 | half of S (~200 groups); reserve = other half of S | pick | all base features | – | lab xgboost |
| 5 | all of S | pick | minus families C, E, H, I | C, E, H, I | lab xgboost |
| 6 | all of S | pick | minus family K (BMF fields) | K | lab xgboost |
| 7 | all of S | pick | minus family A (token overlap) | A | lab xgboost |
| 8 | all of S | reject | group summary of the pair model (top score, gap, n, old flags) | the 15 recipient-type detectors | lab ridge head |
| 9 | all of S | reject | summary + detectors | – | lab ridge head |
| 10 | S groups where the parent's pick is not the cascade's pick | pick | all base features | – | parent lab xgboost |
| 11 | S groups whose recipient name has a support word | pick | minus the arm and sibling features | arm and sibling features | parent lab xgboost |
| 12 | S groups with 2+ exact-name EINs among candidates | pick | minus family I (name frequency) | I | parent lab xgboost |

Base features are the round-4 `noN_trunc` set. "Lab xgboost" and "lab ridge"
are the round-4 recipes, unchanged.

**The oracle (hindsight).** For each moment it measures three levers, as
vol95 gains on the node:
* **search** = the best of a model grid on the visible features and labels
  (lab xgboost, deep xgboost, ranger with 500 trees, a linear booster, the
  pairwise ranker for picks, the probe's own ensemble) minus the floor;
* **labels** = lab recipe trained with the reserve added (twice the groups)
  minus lab recipe at current labels;
* **new information** = lab recipe with W added minus lab recipe without it.

The acceptable answers are every lever whose gain is at least 3 points and
within 2 points of the best lever. If no lever gains 3 points, the answer is
STOP.

**The revised probe (three fixes).**
1. **Signal:** the xgboost member beats the 95th percentile of 10
   label shuffles; if not, STOP.
2. **Headroom:** ensemble vol95 minus floor vol95. It counts as large if the
   90% group-bootstrap interval excludes 0 and the point gain is at least
   3 points. Large means SEARCH (SEARCH + LABELS if the curve also rises).
3. **Learning curve:** xgboost member at 50% versus 100% of the training
   groups, averaged over two draws. A gain of at least 1.5 points of top-1
   (or AUC) counts as rising, and means BUY LABELS.
4. **Otherwise, READ.** Reachability is reported (point vol95), not used as
   a gate.

At sub-nodes (10–12), the ensemble, curve and shuffles are fitted on the
parent's population S with a node indicator, and scored on the node only.

**The read (replaces the disagreement count).** For each READ moment, a
packet is built with up to 20 of the node's cases the ensemble gets most
confidently wrong. Each case shows:
* the filed recipient, its address, funders and purpose;
* the labelled answer;
* the ensemble's pick, plus five other candidates with addresses and NTEE codes;
* one-line descriptions of the feature families the probe could see.

A reader (a subagent with no knowledge of the moment's set-up or answer)
labels each case:
* **LABEL**: the label looks wrong;
* **HAVE**: the visible features should have decided it;
* **RECORD**: the deciding fact is in these records, but no visible family
  captures it;
* **OUTSIDE**: it needs facts not in the records.

The verdict is RELABEL if LABEL is at least half of all cases. Otherwise it
is NEW INFORMATION if RECORD is at least half of the non-LABEL cases, and STOP
if not.

**Pass, fixed in advance.**
* The final call (after any read) is in the acceptable set at **10 or more
  of 12** moments.
* The automated stage alone is reported too. There, READ counts as right
  when the answer is new information or STOP.
* SEARCH + LABELS matches if either lever is acceptable, and RELABEL
  matches labels.

**Result (2026-12-14, `15-probe2/PROBE2.txt`): FAIL, 6 of 12** against the
bar of 10. The automated stage alone also scored 6 of 12. A constant
"always buy labels" rule scores **7 of 12**, so the probe did no better than
no probe. (Moments 8 and 9 ran first as a debugging run; their results were
kept unchanged, and nothing in the rule was changed after any result.)

| # | Moment | Headroom [90%] | Curve | Probe call | Read (L/H/R/O) | Final | Oracle gains: search / labels / info | Hindsight | Hit |
|---|---|---|---|---|---|---|---|---|---|
| 1 | P hidden | -0.08 [-0.12, +0.14] | +2.5 | BUY LABELS | | BUY LABELS | 0.00 / +0.04 / -0.08 | LABELS | yes |
| 2 | floor = rule score | **+0.42 [+0.31, +0.51]** | +1.8 | SEARCH+LABELS | | SEARCH+LABELS | **+0.42** / +0.13 / – | SEARCH | yes |
| 3 | floor = lab xgboost | +0.08 [-0.07, +0.13] | +1.8 | BUY LABELS | | BUY LABELS | +0.08 / **+0.13** / – | LABELS | yes |
| 4 | half the labels | +0.06 [-0.13, +0.22] | +1.3 | READ | 4/14/0/2 | STOP | +0.08 / **+0.14** / – | LABELS | no |
| 5 | C E H I hidden | +0.04 [-0.02, +0.12] | +1.2 | READ | 5/13/0/2 | STOP | +0.04 / +0.03 / -0.04 | SEARCH or LABELS | no |
| 6 | K hidden | 0.00 [-0.04, +0.16] | +2.0 | BUY LABELS | | BUY LABELS | 0.00 / 0.00 / -0.10 | STOP | no |
| 7 | A hidden | +0.09 [-0.03, +0.18] | -0.2 | READ | 6/11/0/3 | STOP | +0.09 / **+0.13** / 0.00 | LABELS | no |
| 8 | reject, detectors hidden | 0.00 [-0.03, +0.02] | +1.4 | READ | 6/5/6/3 | STOP | +0.02 / +0.01 / +0.02 | STOP | yes |
| 9 | reject, with detectors | -0.01 [-0.03, +0.04] | +2.3 | BUY LABELS | | BUY LABELS | +0.04 / +0.01 / – | SEARCH | no |
| 10 | sub: re-picks (157) | -0.08 [-0.11, +0.05] | +3.2 | BUY LABELS | | BUY LABELS | -0.06 / +0.10 / – | LABELS | yes |
| 11 | sub: support word (101) | -0.03 [-0.39, +0.09] | -2.6 | READ | 4/13/0/3 | STOP | +0.13 / -0.01 / -0.14 | SEARCH | no |
| 12 | sub: exact-name (102) | 0.00 [-0.10, +0.06] | +4.0 | BUY LABELS | | BUY LABELS | 0.00 / +0.05 / -0.03 | LABELS | yes |

Gains are in vol95 (share of the node's groups). The curve is in top-1 or AUC
points per doubling. In the read column, L/H/R/O count LABEL, HAVE, RECORD
and OUTSIDE cases.

What the second test shows:

* **The lever at this data size is labels.** Doubling the labelled groups
  (about 400 to 800) raised vol95 by 10–14 points at most pick moments. It was
  the best lever, or tied for best, at 7 of 12. The probe's learning curve
  (200 to 400 groups, measured in top-1) pointed the right way, but its
  1.5-point threshold missed three label moments (4, 5 and 7) by a few
  tenths of a point. That threshold is a judgement on a noisy number.
* **Headroom works only when it is large.** It called the one big gap
  (moment 2, +42 points) correctly, as it did at M1 in the first test.
  Everywhere else its 90% interval was about 20 points wide, so it could
  never say "large".
* **vol95 is too lumpy to measure gains under about 5 points at 400 groups.**
  The 95% cut-off moves only when the ninth or tenth error crosses it.
  Different models land on identical values (0.432 four times at moment 6),
  and restoring a feature family *lowered* vol95 in 5 of 7 moments. That
  includes family P, the most valuable family in round 1. **The oracle is as
  noisy as the probe**, so several "hindsight" answers (moments 5, 6, 9 and
  11) are themselves within noise.
* **The read worked as a read, but the decision rule was wrong.** Readers found
  almost no RECORD cases (0 of 20 at four nodes). Mostly they found HAVE
  (11–14 of 20): visible signals the model ignored, above all a city or state
  mismatch on a same-name candidate, and failing to pick "none" when the
  right EIN was absent. The registered rule maps "not RECORD, not LABEL" to
  STOP, but a HAVE majority means the model can still learn: it points to
  search or labels. Mapped that way, moments 4, 5, 7 and 11 would have been
  hits (10 of 12). That mapping was chosen after seeing the result, so it is
  a hypothesis for a third test, not a pass.
* **The readers flagged label leads,** repeated across packets:
  * national NAACP labelled unfindable;
  * Kirk Highlander Foundation and PTA Hawaii Congress at the filed address,
    labelled unfindable;
  * public universities labelled "reject" although their foundation is among
    the candidates, against the support-arm convention;
  * the Salvation Army division at the exact filed street.

  These are worth an audit whatever happens to the probe.

**Where this leaves the probe.** Not usable as a gate yet. A cheap diagnostic
at this data size is only as good as the metric it measures, and vol95 at
400 groups cannot see 5-point gains. A third test would need three changes:
1. a smooth metric, such as mean precision over the top 50% or expected
   volume at 95% averaged over bootstraps, in place of the single cut-off;
2. a read rule where a HAVE majority means search or labels;
3. moments from fresh labels, not re-slicing the same 797 groups.

Until then the practical rule is simpler than the probe: **at a few hundred
groups, buy labels; search only when the generic ensemble's gain is large
(more than 20 points).**

If a revised probe passes, it becomes the gate in front of every expensive step:
of the lab tiers (a tier-2 model search only where the probe shows
headroom), and of the genetic search (a pre-screen on proposed splits).

### 9d. Calibrating the yardstick: the twelve moments re-scored

*Written 2026-12-14, after 9c's result and before any re-scored number was
computed (`15-probe2/rescore.R`, `yard.R`). This calibrates a metric; it is
not a third test of the probe, because the moments and their results are
already known.*

**Question.** Is there a metric that measures a 3–5 point change at about 400
groups? And under it, does the oracle become sensible: does restoring a
hidden feature family stop *hurting*, and do the hindsight answers stop
depending on single cases?

**What is re-scored.** Every out-of-fold score table behind 9c is rebuilt:
floor, ensemble, the model grid, lab + reserve, lab + hidden family, and the
two half-label fits. The rebuild must reproduce 9c's vol95 numbers exactly.
Each table has one row per node group: the top pick's score, and whether
accepting it is right (for reject moments: whether rejecting is right).

**Candidate metrics** (higher is better; groups ranked by score):
* **v95**: 9c's metric, the share accepted at 95% point precision.
* **bv95**: v95 averaged over 500 group bootstraps.
* **U95**: clean-equivalent volume at 95%. This is the best over cut-offs k
  of the sum over the top k of (right − 0.95), divided by 0.05 × n. It
  equals v95 when the accepted set is error-free, and every error costs 19
  right answers. It moves a little with each case, not only when the ninth
  error crosses a line.
* **AP50**: mean precision at k, averaged over k = 1 to n/2 (the top half).
* **R**: the ranking metric (top-1 among findable groups for picks, AUC for
  rejects), as in the probe's learning curve.

**Noise.** For each metric and moment: the group-bootstrap SE of the metric,
and the SE of a paired difference between two tables (same resamples). From
that SE, the number of labelled groups needed to see a 3-point gain at
one-sided 95% (SE ≤ 0.03 / 1.645), assuming SE shrinks as 1/√n.

**Hindsight under a metric (replaces 9c's fixed 3/2-point bands).** A lever
*counts* if the 90% paired-bootstrap interval of its gain lies above 0. Among
counting levers, the acceptable answers are those not significantly below the
best (the 90% interval of best minus it includes 0). If none counts: STOP.
The references are as in 9c: search = best grid table minus floor; labels =
base + reserve minus base; information = base + hidden minus base.

**Calibration checks, fixed now:**
1. Restoring a hidden family should not significantly hurt. Under v95 it
   lowered the score in 5 of 7 moments. A good metric shows a significant
   loss in none of the seven.
2. Labels should help where the probe had half data (moment 4) and at the
   full-population moments (1, 3, 5, 7).
3. Moment 2 (floor = rule score) should show search as the answer.
4. A metric is preferred if it has the smallest paired SE, passes 1–3, and
   ranks models in the same order as v95 when v95's gaps are large (moment 2).

The probe's calls are then re-scored against each metric's hindsight, for
information only.

**Result (2026-12-14, `15-probe2/YARD.txt`, `YARD-gains.csv`,
`YARD-noise.csv`).** The rebuild reproduced every 9c number exactly (vol95 of
floor, ensemble, every grid model and lab + reserve, to 1e-9).

*Noise.* Median standard error of a paired lever gain at the node sizes
tested (about 400 groups; 100–200 at moments 4 and 10–12):

| Metric | Paired SE | Gains significant (of 31) | Groups to see +3 points |
|---|---|---|---|
| v95 (9c) | 6.3 pts | 1 | ~4,000 |
| bv95 | 4.2 pts | 4 | ~1,650 |
| U95 | 4.4 pts | 3 | ~1,700 |
| AP50 | 0.8 pts | 4 | (different scale: gains are ~1 pt too) |
| R (top-1 / AUC) | 1.1 pts | 9 | ~100 (top-1 points) |

These SEs count only the evaluation sample (group bootstrap with model scores
fixed). Training randomness and fold choice add to them, so they are lower
bounds.

*Checks.*
1. **Hidden families.** No metric shows a significant loss from restoring a
   hidden family, so 9c's "restoring P hurts" was noise. But none shows a
   significant **gain** either, at any of the seven. At 400 groups the value
   of a feature family is not measurable on any of these metrics. Point
   estimates are still negative in 3–5 of 7.
2. **Labels** count (interval above 0) at 0 of the five label moments under
   v95, 2 under bv95 (3, 4), and 1 under U95, AP50 and R.
3. **Moment 2 (search)** is found by every metric (z = 4–8).

*What this means for 9c.* Under the significance rule, most moments' hindsight
becomes STOP, "nothing measurable": 10 of 12 under v95, 8–9 under bv95, U95
and AP50, 4 under R. **9c scored the probe against answers that were mostly
noise.** Only moment 2 (search, all metrics) and moment 4 (labels, three
metrics) have a real answer. The probe's calls match 3–8 of 12 depending on
the metric, which says nothing either way. The probe can't be tested on
re-slices of 797 groups.

*Which yardstick.* No cut-off metric is good enough at 400 groups:
bootstrap-averaging (bv95) removes a third of v95's noise, not the 2–3× needed.
U95 is no better than bv95 and behaves oddly where gains are mixed. The
ranking metric R, top-1 among findable groups (AUC for rejects), is the only
one that detects most real differences. It measures ordering, though, not
the 95%-precision decision the package ships.
**Use R to compare models and structures, and bv95 with its interval to
report the deployment number.** Never compare on a point v95.

**What the interpreter (`run_genome`, §8) should do because of this:**
1. **Return the per-group table, not summaries.** One row per group per outer
   fold, with node path, score, decision, and whether it's right. Lab
   scripts so far saved only summaries, which is why 9d had to re-run every
   model. Every metric here can be computed afterwards from that table.
2. **Compare genomes paired.** Provide `compare_genomes(a, b, B)` that
   bootstraps groups with **shared resample indices** across the two
   genomes and returns each metric's difference with its 90% interval. A
   change counts only if the interval excludes 0.
3. **Report R, bv95 (with SE) and point v95 / utility for each genome and
   each node.** Rank candidates on R or on the lower bound of the paired
   difference, never on point v95 or point utility. §4's utility is also a
   cut-off metric and will be as lumpy as v95.
4. **Expect the golden test to be the only sharp check.** `g0` must reproduce
   r4's out-of-fold decisions exactly (difference = 0). Any comparison of a
   *changed* genome at 797 groups resolves only differences of about
   8+ points of accept volume, or about 2+ points of top-1.
5. **Keep fold seeds and bootstrap seeds as arguments,** so fold redraws (§6
   guard 3) can be added to the SE later.

**Consequences for the plan.**
* A search at 797 groups can rank structures only by large differences.
  Labels come before search: the label planner (§6b, build step 5b) and the
  label leads from 9c's reads move ahead of the outer loop.
* The node probe (6c) can't be re-tested until there are fresh labels. Its
  practical replacement stands: buy labels; search only on very large
  headroom.

## 10. Build order

1. Candidate superset with route tags (extend `13-address/` to all routes).
2. Genome YAML schema + validator (feature names checked against the
   library; gates parse; units consistent).
0. **Yardstick (done, §9d):** paired-bootstrap comparisons; R (top-1 / AUC)
   for comparing, bv95 and utility with intervals for reporting.
3. `run_genome()` interpreter with cross-fitting and node accounting; golden
   test: `g0` reproduces the r4 out-of-fold decisions. Returns the per-group
   table and a paired `compare_genomes()` (the five requirements at the end of
   §9d).
4b. Node probe (section 6c): **tested twice, failed** (§9b, §9c). Its test was
   limited by the yardstick (§9d). Re-test only on fresh labels.
5b. Label planner (section 6b): pool-level inclusion probabilities, per-node
   Beta posteriors, decision-value allocation. Run it once on the current
   tree (scope → accept → MAYBE) before the search exists: it already says
   where the next labelling round should go. **Moved ahead of the outer
   loop (§9d):** at 797 groups a search can resolve only differences of
   ~8+ points of accept volume. Include the label audit of 9c's reader
   leads.
4. Heterogeneity scout as a function of a node's population.
5. Outer loop: episodes, annealing, locking, Pareto archive,
   `GENERATIONS.csv` (framework Prompt 6), with selection on paired
   intervals, not point utility.
6. The rediscovery experiment (§9).
