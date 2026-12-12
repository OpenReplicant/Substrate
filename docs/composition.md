# How the parts compose (draft for the owner, 2026-12-08) [P]

A proposal to correct, not a decision: nothing here is in DECISIONS.md. It refines S-220 (a), where Morphogen is
"the judge": the owner said on 2026-12-08 that Morphogen was planned as a full MAPE-K system with a segregated
judge, and that Substrate is the package showing how to wire everything as one stack, managing several agents.

Later, and where it differs it wins: the manager is the front door, in Substrate, with graphboard as skills and tools it
loads (S-239); Substrate's Backstage catalog is retired, and Backstage stays a vocabulary and export in graphboard and the
format Morphogen reads for now (S-238).

## The idea

Any worker needs a map or a blueprint, or it works in the dark and wastes effort. In MAPE-K (Monitor, Analyse,
Plan, Execute over Knowledge) the map *is* the K: the shared model all four stages read and write. Two research
lines make this explicit (cited from memory, to be read before relying on them): models at run time, and
architecture-based self-adaptation (Rainbow). The same map serves two times:

- **Design time:** a blueprint, the intended system a builder creates.
- **Run time:** the observed system, kept true by scans, ingestion and conversation.

The gap between intended and observed is work for the builder, or a finding for the Monitor. Morphogen already
checks "intended against observed" (its `structure.py`).

## The parts

| MAPE-K | Part | Owns | Reads | Writes |
|---|---|---|---|---|
| **K: map and blueprint** | graphboard | domain ontologies, scans, ingestion, live interaction; the generic world model | evidence, events, anything it ingests | Backstage entity files (systems, components, APIs; cells drafted for a person to mark) |
| **M, A, P, E around a cell, plus the Judge** | Morphogen | the Improver (optimizers, workers; live events proposed, its PLAN 8u), the Adversary (planned), a deterministic Judge as its own user | the catalog, events | evidence records |
| **Fast decisions inside an agent** | the Dual-Process Harness with the System 1 skills standard | skills that compile themselves behind the Judge; a candidate to fill slots such as the event router | its skills, its environment | events (`event.v1`, proposed); skills in the standard's layout |
| **The wiring** | Substrate | pins (`repos.yaml`), compose, the gateway, local models, start scripts | the parts' pins | nothing of its own logic |

A person is above all of it: marks cells, sets objectives, approves merges and anything touching a grader.

## The rule: files with schemas, no imports

| File | From | To | Schema |
|---|---|---|---|
| Catalog entities (`catalog-info.yaml`, `spec.morphogen` on cells) | graphboard, or a person | Morphogen; anyone | Backstage + `morphogen-spec.v1` |
| Evidence records (JSON Lines) | Morphogen's Judge | graphboard; anyone | `evidence-record.v1` |
| Events (JSON Lines) | any running component (first: the harness's monitor) | Morphogen's Improver; graphboard | `event.v1`, draft in Morphogen's contract (PLAN 8u) |

Each part runs alone. Morphogen without events works on request; the harness writes events whether read or
not; graphboard is optional to both. A slot (for example the Improver's event router) has an interface so any
option can fill it; the harness is one option, not the default, while it is under active development.

## Where the recursion stops

Self-improving parts sit on self-improving parts: a skill compiles itself, the router could too, the mapper
learns. It ends at two fixed points: **the Judge** (no model in the verdict path, held-out data out of reach)
and **the person**. Everything else is a candidate.

## Cautions

1. **The map is the most-trusted input.** A wrong cell boundary or a missed dependency misdirects every worker
   and weakens the system guard. A person marks cells; the mapper proposes and never infers rules on its own
   (Morphogen's contract, rule 5).
2. **Polished parts first.** Each part ships alone with its contract; the whole is wiring, not new code here.

## For the owner to decide

- ~~Whether this replaces S-220 (a)'s "Morphogen as the judge" with "Morphogen as MAPE-K with a segregated judge".~~
  Settled by S-242 (2026-12-12): every agent runs the same loop at every level, and Morphogen is the judge plus
  practice scoring, not a planner. Proposers (the person, an agent, a specialist, an optimizer) make candidates; only
  the judge's verdict lets one in.
- Where `event.v1`'s schema lives: S-242 makes it one format every level writes and reads, not Morphogen's alone.
- The form optimizers ship in: a library behind a command contract, or an agent wrapping one (S-242 (e)).
- Where design-time blueprints live: in graphboard's maps as entities with their own lifecycle value (Backstage's are free-form; Morphogen already gives `candidate` a meaning), or in their own files.
