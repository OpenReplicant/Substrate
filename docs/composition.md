# How the parts fit together

This is the whole picture in one place, for the person running Substrate. Each statement is a decision in
`DECISIONS.md` (the row is named in brackets); where this page and a part's own docs disagree, this page and the
decisions win. History (the kernel, the 2026-12-08 draft of this page) is in git and `DECISIONS.md`.

## The parts

| Part | What it is | What it never does |
|---|---|---|
| **The manager** (`start.sh` launches it, on OpenCode by default [S-270, S-275]) | the agent you talk to; it loads graphboard's skills and tools, delegates, and proposes changes [S-239] | grade or merge its own change |
| **graphboard** | the map and memory: typed graphs whose items cite their sources | decide what is better |
| **Cascode** | the dual-process harness: System 1 skills that decide fast and call System 2 when unsure | see a label or reward while deciding |
| **Morphogen** | the judge, plus practice scoring: measures a proposed change on cases the proposer cannot read and says pass or fail [S-242] | propose a change, or start work on its own |
| **Substrate** | the wiring: pinned versions, the model gateway, the local decision model, start scripts, the desktop | hold logic of its own |
| **You** | the person: you decide what "better" means, what the answers are, and what gets merged | (everything else can be handed to an agent) |

*Current direction, 2026-12-17 [S-308]:* the table above is how the stack runs today. Where it is going: **the manager**
becomes a belief, desire, intention (BDI) agent that hands any gap it has no action, skill or observer for to a worker of
your choice; **graphboard** ships three agents (system mapper, blueprint designer, catalog researcher) that write the map,
catalogs and blueprints from Cognee into git; **Cascode** is the loop every agent runs and applies a worker's change as
provisional until the judge decides; **Morphogen** has two halves, a frozen judge in a forge's CI that decides which changes
are kept, and a keeper (a watcher plus an Elixir orchestrator) that deploys only what the judge signed and rolls back what
fails. Morphogen still writes no code.

## One loop, at every level [S-242]

Everything that acts runs the same loop: **watch, work out what is going on, plan, act**, using knowledge kept
outside its context window (MAPE-K: Monitor, Analyse, Plan, Execute over Knowledge). A System 1 skill deciding one
case, an agent doing a task and the manager running the stack are the same shape at different sizes. graphboard
holds the knowledge.

*Current direction, 2026-12-17 [S-308]:* the loop is Cascode's, and two agents run it: Substrate's BDI agent and
Morphogen's keeper (its watcher). Neither forks it.

## How a change gets in

1. **Someone proposes.** You, the agent, a specialist the agent delegates to, or an optimizer (an algorithm searching
   a setting's allowed range on practice scores; it ships as a module on the proposing side). The proposal is a
   commit on a branch.
2. **Practice is free.** A proposer may score its ideas on practice cases as often as it likes (`probe`). `measure`
   scores the held-out answers, so it is yours, with the verdicts (`scripts/judge.sh`) [S-298].
3. **The judge decides.** Morphogen runs the candidate and the current version on held-out cases the proposer
   cannot read, and passes the candidate only if it is reliably better by your definition. Each verdict uses up
   a little of the held-out set, so verdicts are budgeted.
4. **You merge.** A pass is evidence, not a merge, unless you have said a cell may merge on a pass.

Your private files sit outside every folder the agent's container mounts: `ROOT.operator/` holds `morphogen.local.yaml`
and the held-out answers it names. An answer file the agent could write would let it pass a worse change [S-243].

What keeps the agent from the judge today: the judge runs in its own container and serves the agent no verdict tools
[S-298, S-300]; it takes its rules from `refs/heads/main` alone and runs nothing the agent wrote in its own process
(Morphogen's `gitsafe`); each candidate runs in a Podman container of its own, never beside the answers [S-297]; and
the agent can move only `agent/*` branches [S-302]. Still open: the agent's container shares the host's network, so
it reaches every service on the host's loopback; and with `AGENT_CONTAINER=0` none of this holds, since the agent runs
as you on the host.

## How the judge gets better [S-245]

The judge is never optimized the way a skill is: there is no score for "a better judge" (a stricter one refuses
everything), so nothing searches over judges. It improves only by **evidence that it was wrong**:

- An **adversary** (you, or an agent working for you, never the agent being judged) tries to get a worse change past
  the judge. When one gets through, that is a fact anyone can rerun: a test that passes the worse change.
- It is **escalated** to you. The fix lands only when the new test fails the worse change after the fix, every
  earlier cheat still fails, and identical code still does not pass (the A/A check). If an oversight agent approves,
  it approves on those three checks only; anything needing judgment comes to you.
- The tests only ever accumulate (the red team ratchet), so the judge only gets stricter where it was shown to be wrong.

The same adversary keeps the held-out sets fresh, since verdicts slowly use them up. Those are your files, written
by you or for you, never where the agent being judged can read them.

## Benchmarks: the hardest part, and yours [S-245]

A benchmark is the working definition of "better", so a bad one makes everything below it optimize the wrong
thing, and nothing above it can tell. Agents may **search** for existing benchmarks (Morphogen's `research` and
`catalog` skills) and **draft** new ones; **you adopt** one, after four checks:

1. **Reliable:** the same thing scored twice scores the same (A/A; Morphogen does this).
2. **Sensitive:** it ranks a known-better and a known-worse version correctly; if it cannot, it measures nothing.
3. **Agrees with you:** you judge a handful of pairs (10 to 20) and it agrees with you on them. This is the cheap
   part of your job: a few of your judgments check a benchmark you did not have to write.
4. **Room and no leaks:** it is not already at its ceiling, and its answers are out of the proposer's reach.

Checks 1, 2 and 4 are mechanical; 3 needs you. Until a benchmark has passed them, a verdict on it is precise about
the wrong thing: the end-to-end run's 14 bike-triage cases, written by Claude as a stand-in, have not.

## The rule between parts: files and contracts, never imports

| File | From | To |
|---|---|---|
| The catalog (`catalog-info.yaml`; a cell's rules in `spec.morphogen`) | graphboard or a person; the agent drafts, you merge | Morphogen |
| Evidence records (JSON Lines) | Morphogen's judge | graphboard; anyone |
| Events (`event.v1`, JSON Lines) | everything that acts | anything that watches |

Each part runs alone; Morphogen's meter is a command and the gateway is OpenAI-compatible (CLAUDE.md, rule 1).

*Current direction, 2026-12-17 [S-308]:* the catalog row widens to three kinds of file in `morphogen-spec`, each with a
versioned schema: **the map** (what a system is), **catalogs** (the options for a role) and **blueprints** (what the
system should be). graphboard's agents write them from Cognee; Morphogen's judge and keeper read the same files, and a
change to them is a pull request the judge gates. Backstage files become one import and export. This answers the open
item below on where blueprints live: in their own files.

## Open

- Where `event.v1`'s schema lives, now that it is one format for every level [S-242].
- The form optimizers ship in: a library behind a command contract, or an agent wrapping one [S-242].
- Where design-time blueprints live: in graphboard's maps with their own lifecycle value, or in their own files.
- Morphogen has the A/A check; the sensitivity check (2 above) is not built yet.
