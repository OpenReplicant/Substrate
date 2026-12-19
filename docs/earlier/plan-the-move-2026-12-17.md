# Plan the move: Morphogen, Cascode, Graphboard, Substrate

> A copy of the Claude Doc [Plan the move](https://claude.ai/artifact/9CqJ7XppaQQmtiB8ogEUZQ) (revision 21), exported as Markdown on 2026-12-19. The re-plan ([../replan-2026-12-18.md](../replan-2026-12-18.md), S-312) replaces it; kept for its history. Its diagram came out as a one-line caption.

Dec 17, 2026 · @Pete

## Summary

Morphogen becomes the outside keeper of a system’s shape, in two halves. The judge runs in a forge’s CI and decides which changes are kept; the keeper (a watcher plus the OTP orchestrator) deploys what the judge passed, rolls back what fails and reports the gap between a system’s map and its blueprint. Both read the map, catalogs and blueprints as versioned files in git, which Graphboard’s agents write from Cognee. Cascode is the loop every agent runs, and it applies changes in the running instance as provisional. Substrate is a belief, desire, intention (BDI) agent: when an intention has no action, skill or observer to serve it, it hands the gap to a worker of the user’s choice, and Morphogen decides whether the result lasts. Viewspace stands alone and is out of scope.

The move starts only after the four open fix PRs merge (Morphogen #143, Graphboard #19, Substrate #78, Cascode #19). Then come, in order: dated direction notes in each repo, the artifact format, Graphboard’s exporting agents, Morphogen reading the artifacts instead of Backstage files, Graphboard’s window moving to Cascode, Morphogen’s keeper in shadow, the judge in CI only, the OTP orchestrator, and Substrate’s BDI loop with its hand-off to workers.

This plan changes no code. It was written from each repo’s `main` on 2026-12-17 (Substrate `7f0de21`, Cascode `01194c4`, Graphboard `8e20ce6`, Morphogen `6c4ab59`) and the open PRs.

## Target arrangement

Each part has one job, and only Morphogen holds the keys that make a change last. Morphogen reads files, not a database: a map (what the system is), catalogs (the options) and blueprints (what it should be), versioned in git, so a change to any of them is a pull request the judge gates.

*Diagram: A change lasts only after the CI judge signs it and the watcher deploys it (how a change gets in · 4 parts, 3 steps)*

The agent proposes, the CI judge signs what passes, and only Morphogen’s keeper deploys it or rolls it back. Graphboard’s agents build the map, catalogs and blueprints in Cognee and export them to git, where the judge and the keeper read the same files.

**Morphogen, the judge and the keeper.** Morphogen runs the maintenance loop (MAPE-K) over a system, and the building loop too: a map says what the system is, a blueprint says what it should be, and Morphogen decides which changes close the gap and keeps them in place. It reads both, with catalogs of options, as versioned files in its own `morphogen-spec` format; Backstage is one import and export format, not the schema. It has two halves with credentials of their own. The **judge** runs in a forge’s CI as the required `morphogen-judge` check: on GitHub today (the reusable `judge.yml` exists), or on a self-hosted forge such as Forgejo with its Actions runner, or Woodpecker, on a separate machine or VM. It is a frozen checkpoint: its tests and benchmarks grow only through an escalation gate, the red-team ratchet and the four benchmark checks of S-245, and it scores progress toward the blueprint as well as against the base. The **keeper** runs on the machine under its own OS user. It is a watcher, a Cascode loop (observers over the system, System 1 for routine, an LLM harness as System 2 for novelty), with the OTP orchestrator as its hands. It deploys only builds the judge signed, keeps the last known good out of the agent’s reach, probes health from outside, rolls back, and reports the gap between map and blueprint as a request. Morphogen has no builder agents: code is written by whatever worker an intent matches, any LLM and harness the user picks, and the judge grades it like anyone else’s, since generate and judge stay separate (2026-12-06). Building a new system is the same loop starting from an empty map, compartmentalized or from existing components. Any change to Morphogen’s own parts needs a person.

**Cognee, Graphboard’s store.** One instance in Substrate’s stack, run for Graphboard; Morphogen neither depends on it nor administers it. Graphboard’s agents work in their datasets and export, and Substrate’s agent is its own Cognee user, writing its blackboard datasets. Provenance tracking is on (`PROVENANCE_TRACKING=true`, off by default), and the `pipeline_runs` activity table records who ran what. Cognee’s provenance ledger is hash-chained but covers data items only: graph changes and entity merges are not in it ([Cognee docs](https://docs.cognee.ai/guides/memory-provenance.md)).

**Graphboard, a pack on Cognee and the agents that write Morphogen’s files.** It ships three agents: the system mapper, the blueprint designer and the catalog researcher. They work in Cognee and export the map, blueprints and catalogs as versioned files for Morphogen. Under them sit the skills and plugins Cognee lacks: the ontology catalog and mapping skills (several claims per field, anchors, one upper ontology), the learner, the quote-keeping extractor, the fact check, the file schema ingestor and other ingest workflows, and the Backstage encoder and decoder. Its window, board environment and per-turn records move out.

**Cascode, the loop.** The agent loop both Morphogen’s watcher and Substrate’s agent run: the System 1 cascade, the System 2 handoff, environments with observers, state and actions. It gains the window as an observer over Cognee, a deliberation environment (adopt, drop or switch an intention), System 2 following along between cycles, and voice templates as a System 1 tier. A change a worker makes takes effect in the running instance at once, marked provisional, and lasts only if Morphogen’s judge passes it. Mining the logs for patterns to turn into procedures is System 1 learning, which Cascode already does, so nothing else needs its own. The System 1 skills standard keeps being distilled here.

**Substrate, the BDI agent.** The entity a person talks to. Its LLM harness is System 2, ideally a local model: it deliberates and orchestrates sub-agents through MCP tools that write beliefs, goals and intentions to Cognee. Commitment rules live in code, not prompts. An intent is the unit of work: it searches worker catalogs and carries its own success test, so Morphogen can score workers per kind of intent. Where an intention has no action, policy, observer or skill to serve it, the gap itself becomes an intent for a worker, such as a coding agent of the user’s choice, so System 2’s context stays free of code writing. It may learn online, but a change takes long-term effect only through Morphogen.

**Viewspace** stands alone (a tiling desktop with sign-in for the apps it opens) and is out of scope here.

## Per-repo moves

Morphogen changes most; Graphboard mostly loses parts; Cascode and Substrate gain parts.

### Morphogen

- **Keeps:** the judge core (`judge.py`, `runner.py`, `request.py`, `pullrequest.py`, `intake.py`, `evidence.py`), the red-team suite, the A/A check, the verdict budget, the `judge.yml` workflow and its Sigstore-signed verdicts.
- **Splits into two halves:** the judge and the keeper, each with its own credentials. The judge never deploys, and the keeper never grades.
- **Reads artifacts, not Cognee:** cells, the map, catalogs and blueprints come from versioned files in git in `morphogen-spec` (today `morphogen-spec.v1` covers cells; the map, catalog and blueprint parts are new). Backstage becomes one import and export (`backstage.py` stays as an adapter; `project.py`, `documents.py` and `docs/contract.md` change). The judge and the keeper read the same files, and a change to them is a PR the judge gates, so the files contract stays whole.
- **Gains blueprints:** a blueprint states what the system should be (components, interfaces, KPIs, and which parts are open to choice). The judge scores a candidate’s progress toward it as well as against the base.
- **Runs on more than GitHub:** any forge works that gives the judge a required check before merge, an agent account without admin, and a runner the agent can’t reach. That means GitHub, or a self-hosted Forgejo with its Actions runner, or Woodpecker, on a separate machine or VM. Off GitHub, keyless Sigstore signing (which relies on GitHub’s identity tokens) gives way to a key that only the judge’s runner holds.
- **Gains the keeper:** a `morphogen watch` loop built on Cascode, using the `event.v1` events and `command`/`otel` observers that exist (`events.py`, `observers.py`). It starts in shadow (observe and log, like Substrate’s manager triage, S-263), then adds signed deploys, a last-known-good store, outside health probes and rollback, and a report of the gap between map and blueprint, sent as a request rather than acted on.
- **Gains the OTP orchestrator** as the keeper’s hands (its own section below), in a repo of its own that Morphogen governs.
- **Has no builder agents:** the reconciler and code generation planned earlier today are dropped. The optimizers and `improve` stay as tools any worker may use, and what they find goes to the judge.
- **Hands general mapping to Graphboard’s agents:** today’s `skills/map`, `catalog` and `research` (which BRIEF.md already says move to the mapper) seed them; Morphogen keeps checking what the mapper exports for cells, KPIs and checks.
- **Puts its own paths behind a person:** the judge’s and keeper’s paths already need a person’s merge on Morphogen’s repo (the dogfood judge refuses PRs that touch them); the keeper’s config and the orchestrator’s repo get the same rule.

### Graphboard

- **Ships three agents:** the system mapper, the blueprint designer and the catalog researcher. They work in Cognee and export the map, blueprints and catalogs to git in `morphogen-spec`, with Backstage as a second export.
- **Keeps and grows:** `graphboard_cognee/` (extractor, fact check, ontologies, follow-ups), the ontology catalog (`ontologies.yaml`, `catalogs/`), the learner and its Cascode skills, `same.py`, ingest workflows such as the file schema ingestor, and the Backstage encoder and decoder.
- **Runs Cognee in the stack:** its datasets, its users (the agent’s and the learners’ included) and the provenance setting are Graphboard’s, not Morphogen’s.
- **Moves to Cascode:** `window.py`, `packs/agent`, `boardenv.py` and `cascode_board.py` become Cascode’s Cognee observer and environment. Cascode’s `envs/remote.py` already drives a board over MCP or HTTP, so the move has a seam.
- **Moves to Morphogen:** the per-turn “what each agent saw” record (the ledger’s `see` lines from PR 5).
- **Ledger:** `ledger.py` records who changed which field, which Cognee’s provenance does not (open question 5).
- **Retires:** `dashboard.py`, `chat.py`, `cms.py`, `agent.py`, `local.py`, which HANDOFF.md already keeps only until Cognee’s UI, Viewspace and Substrate’s agent replace them.

### Cascode

- **Keeps:** `cascode/core/` (the cascade, tiers, gate, ledger), `serve`, calibration, the skill standard, `skillrun`, `envs/remote.py`.
- **Gains from Graphboard:** the window as an observer over Cognee, and the Cognee environment (observe, execute).
- **Gains a deliberation environment:** adopt, drop or switch an intention, served as a skill like any other.
- **Gains System 2 follow-along:** between cycles System 2 sees `recent_decisions` and can steer with `pair_hint` (the arm exists in `loop/controller.py`). The same path gives the random audit escalations CLAUDE.md says the call-rate curve needs before it is citable.
- **Gains provisional changes:** a worker’s change takes effect in the running instance at once, marked provisional, and Cascode undoes it if the judge refuses it.
- **Gains log mining:** patterns in the logs become procedures through System 1 learning, which Morphogen’s keeper and Substrate’s agent both reuse.
- **Gains voice templates** as a System 1 tier.
- **Is the loop for both** Morphogen’s watcher and Substrate’s agent; neither forks it.

### Substrate

- **Becomes the BDI agent:** MCP tools that write beliefs, goals and intentions to its Cognee datasets; commitment rules in code; the manager’s LLM harness (OpenCode today, S-275) as System 2 over Cascode’s deliberation environment.
- **Gains the intent schema:** an intent names its kind, the worker catalogs to search and its own success test, so Morphogen can score workers per kind of intent.
- **Hands gaps to workers:** where an intention has no action, policy, observer or skill, the gap becomes an intent matched to a worker, any LLM and harness the user picks and can customize, so a local System 2 never writes code itself.
- **Sends lasting changes through Morphogen:** skills, config and code a worker changes run in the instance as provisional; the CI judge decides which stick, and the keeper deploys them.
- **Hands over pieces over time:** the compose `judge` service (from #78) becomes practice scoring only once the judge runs in CI; starting and restarting the stack moves to Morphogen’s orchestrator (open question 9).
- **Keeps for now:** the compose stack, `repos.yaml` pins, the gateway, the decider, the local chat model and the desktop wiring.

## Why Erlang/OTP for the orchestrator

Morphogen’s job is changing a running system safely and undoing the change when it hurts, and OTP is the one platform with that built in rather than added on. Everything else in the stack is Python, JavaScript, Go or Rust; the orchestrator is the one place a different language earns its cost.

- **Supervision trees:** a supervisor restarts a failed part by a stated strategy (one, the rest after it, or all) and gives up after a set number of restarts in a time window, so a crash loop is a signal, not a hidden retry.
- **Release upgrades and downgrades:** an OTP release can be upgraded in place and downgraded to the previous release, with two versions of a module loaded during the switch. That is live change with rollback, the watcher’s core move.
- **Isolated processes:** each process has its own heap and talks only by messages, so one part’s failure or state cannot corrupt another’s.
- **Inspecting a live system:** tracing, a remote shell and the process inspector come with the runtime, so the watcher can look inside without a redeploy.
- **Not only a container runner:** Kubernetes, Nomad and Swarm restart containers; they cannot swap code inside a running process or roll it back. OTP can still drive them or Podman from above (S-293 already pointed here).

Honest limits:

- **Akka or Pekko on the JVM** cover supervision, actors and clustering; they lack OTP’s built-in release upgrade and downgrade.
- **Most of our parts stay in other languages.** OTP supervises them as OS processes through ports; hot loading applies only to the orchestrator’s own Erlang or Elixir code, such as its policies and checks, not to Python skills.
- **Hot loading and distribution are the powers the agent must never hold.** Any node holding the distribution cookie can run any code on every connected node, so the agent never gets the cookie, and code loads happen only through Morphogen’s release step, from builds the CI judge signed.
- **In-place upgrades are hard to write well** (each needs its upgrade instructions and state conversion), so many teams restart instead; the plan should treat them as the exception and restart-from-signed-release as the default.

## The actor model as the base

Every running part of the system is an actor: it holds a bit of state, receives messages, and sends messages. Nothing reaches into another actor’s state; it can only send a message. Pete chose this as the base on the 2026-12-17 call.

- **It is what OTP already is.** In the Elixir orchestrator each component already lives as a supervised process with a mailbox, so the actor model costs nothing extra there.
- **Parts in other languages are actors too.** A Python skill, Cognee or the judge runs as an OS process behind a port; the orchestrator holds one actor per part and speaks to it only through its interface (files, commands, HTTP), as rule 1 of Substrate already requires.
- **What it gives the keeper.** Each actor can be started, stopped, restarted or swapped on its own, so rolling back one part never touches another’s state, and a supervisor decides what happens when one fails.
- **What it does not settle.** How messages find their way between actors is left open; this plan does not adopt routing as the base layer.

## Held-out tests and benchmarks

Held-out tests sit behind a wall: only the judge reads them, never an optimizer, a worker or the agent, so the system cannot overfit by writing and tuning against its own tests (Pete, 2026-12-17).

- **Benchmarks are one more Catalog kind.** Published suites such as the Berkeley Function-Calling Leaderboard and tau-bench are catalogued like options, with their source, licence and evidence, so a blueprint or a person can pick one as a requirement.
- **Morphogen researches them.** Its research loop finds and catalogues benchmarks and tests for a role, as it does options today.
- **Morphogen may generate held-out tests.** It writes them on the judge’s side of the wall, and they never reach the side that proposes changes.

## The orchestrator: current direction, 2026-12-17

The orchestrator is an Elixir application in its own repository, governed by Morphogen, and it treats OS processes and containers the same as BEAM processes: each is wrapped in a supervised process that starts it, checks it, stops it and swaps it. It belongs to the keeper half: the judge decides what is kept, and the orchestrator starts, swaps and rolls back what the judge passed. In one line: Morphogen is engineered to manage systems, down to its choice of language.

| Decision | Pick | Why, and the catch |
| --- | --- | --- |
| Language | Elixir | the libraries below are Elixir; Erlang code runs on the same VM |
| Home | its own repo, governed by Morphogen | changes reach it only through the CI judge and a person, like Morphogen’s own parts |
| OS processes | [MuonTrap](https://muontrap.hexdocs.pm/readme.html) 2.x under supervisors | stops a command and all its children when its supervisor stops it; cgroup v2 limits (`memory_max`, `cpu_max`, `pids_max`); Apache-2.0. 2.0 dropped cgroup v1, and limits need Linux |
| Containers | rootless Podman’s API, one supervised GenServer per container | [docker\_wrapper’s `Docker.Supervised`](https://docker-wrapper.hexdocs.pm/Docker.Supervised.md) (v0.1.2) shows the pattern, with health polled every 5 s, but it is early, its docs name only Docker, and that page states no licence: expect a thin wrapper of our own |
| Swapping Python parts and containers | blue-green | start the new version beside the old, switch once its checks pass, keep the old one ready for rollback |
| BEAM hot loading | the orchestrator’s own code only, later | plain rolling restarts from signed releases first; in-place upgrades only where they earn their upgrade scripts |
| More devices | one device first, then one node per device over TLS distribution | the cookie and TLS certificates live only with Morphogen’s OS user |
| The web | no OTP part faces the web | Viewspace stays Caddy plus NATS; no LiveView |

A swap runs the same way for every kind of part:

1. The CI judge passes a change and signs the build.
2. The watcher checks the signature and asks the orchestrator for the swap.
3. The orchestrator starts the new version beside the old one, under its own supervisor.
4. Outside health probes and the part’s KPIs run over a soak window.
5. On a pass, traffic moves to the new version and the old one stops but stays as last known good. On a fail, the new one stops and nothing moved.
6. The watcher records the outcome as evidence, like a verdict.

Prior art, as design references and not code to reuse:

- **Nerves and NervesHub:** firmware goes to the idle A/B slot, and the new firmware must mark itself valid or the device can revert to the other slot (`validate` and `revert` in [Nerves.Runtime.FwupOps](https://nerves-runtime.hexdocs.pm/Nerves.Runtime.FwupOps.md)); NervesHub does this across a fleet. Our blue-green with automatic revert follows it.
- **FLAME:** runs a function on another machine as if it were a local process (`FLAME.call`), with pools of runners; local and Fly.io backends, over Erlang distribution ([FLAME docs](https://flame.hexdocs.pm/FLAME.html)). The pattern for starting work on another device later.

Still to settle: the soak window and health checks per part; how traffic switches for HTTP parts (a Caddy or gateway upstream change is the likely route); and what stays in compose until the orchestrator starts everything.

## Order of work

Nothing in the move starts until the open fix PRs merge, because they touch the same files and close the holes the 2026-12-17 analysis found (Substrate #77). After that, each step is one PR per repo it touches, and Substrate’s pins move once the others merge.

1. **Merge the open fixes, in this order.** Morphogen #143 first (the author’s `.git` cannot choose the rules; `--tools`), since Substrate #78 needs it in its pin; then Graphboard #19 (the tool deny list); then Substrate #78 (the judge’s separation, fixes 2 to 8) with its pin moves; then Cascode #19 (CLAUDE.md pins, refreshed after #78). Substrate #77, the analysis, can merge with them.
2. **Write the direction notes.** A dated “current direction, 2026-12-17” note in each repo and a new Substrate DECISIONS row, docs only (listed under Notes and decisions that change). Every later PR can point to it.
3. **Settle the artifact format.** Extend `morphogen-spec` from cells to the map, catalogs and blueprints, each with a versioned schema, and Backstage as an import and export. Schemas and docs first, no change in behaviour.
4. **Give Graphboard’s agents their exports.** The system mapper, blueprint designer and catalog researcher write the artifacts from Cognee into git. Turn on `PROVENANCE_TRACKING` before new data goes in, and give the agent and the learners their own Cognee users, checking per-dataset grants at the pinned Cognee commit.
5. **Point Morphogen at the artifacts.** Cells, map, catalogs and blueprints come from the files; the Backstage reader becomes an adapter. This closes the Backstage task that section 9 of the board design put off.
6. **Move Graphboard’s window and board environment to Cascode.** Cascode adds the Cognee observer and environment first; Graphboard removes `window.py`, `boardenv.py`, `cascode_board.py` and `packs/agent` after Cascode’s pin moves. Settle the ledger (open question 5) and retire the old UIs.
7. **Build the keeper in shadow.** `morphogen watch` as a Cascode loop under its own OS user, observing and logging only; then signed deploys, last known good, outside probes and rollback, one at a time. Its report of the gap between map and blueprint goes out as a request only after the report is trusted.
8. **Move the judge to CI only.** The agent’s skills repo gets a remote on the chosen forge (GitHub, or a self-hosted Forgejo or Woodpecker on another machine) with the required `morphogen-judge` check; the agent’s account has no admin and no workflow write, and off GitHub the judge’s runner alone holds the signing key. The compose `judge` keeps practice scoring (`probe`, `measure` on the search set) or goes.
9. **Build the OTP orchestrator.** Elixir, in its own repo, as the keeper’s hands: OS processes under MuonTrap, containers through rootless Podman’s API, blue-green swaps with the old version kept. It takes starting and restarting from compose and `start.sh` part by part, on one device first.
10. **Build Substrate’s BDI loop.** Cascode’s deliberation environment and provisional changes, the BDI tools on Cognee, the intent schema with its success test, gaps handed to workers of the user’s choice, and Morphogen scoring workers per kind of intent. It can start once steps 4 and 6 land, beside steps 7 to 9.

## Separation ladder

Each rung keeps the agent further from Morphogen’s keys; rung 2 is where Substrate #78 takes the stack, and the CI judge already sits on rung 5.

| Rung | What it is | What it stops | Where we are |
| --- | --- | --- | --- |
| 1. Separate OS user | Morphogen’s judge, watcher, governed repos and artifacts owned by their own Unix user, mode 700 | the agent reading answers or writing the map and config | built for the judge: `morphogen intake` with a git bundle and one sudo rule (Morphogen `docs/intake.md`) |
| 2. Rootless containers per user | each user’s own Podman store, read-only mounts of what the other may see | a shared file tree, shared images and runtime state | Substrate #78: candidates in their own container, the judge’s tools trimmed, no gateway key for the agent |
| 3. Separate VM | the agent in a VM; Morphogen on the host or another VM | kernel and container escapes, the host’s loopback | not started |
| 4. Separate host with a proposal API | the agent hands proposals over (bundle or PR) and gets verdicts back; nothing else crosses | everything local: sockets, ports, files, timing | not started |
| 5. Separate account or tenant | the judge in another account’s CI with a private cases repo | a compromised machine reaching the judge or its answers | the `judge.yml` workflow on GitHub-hosted runners, or a self-hosted forge’s runner on another machine |

Things that break a rung without anyone noticing:

- **sudo, and the Docker or Podman socket.** Whoever reaches the socket starts containers as its owner. #78 mounts the Podman socket into the judge only; the agent must never see it.
- **Runtime state folders.** Git hooks and `core.fsmonitor` in a repo the judge reads, `XDG_RUNTIME_DIR`, tmux sockets, Cognee’s database files.
- **The host’s network.** The agent’s container still shares the host’s network after #78, so every unauthenticated loopback port is reachable.
- **The OTP distribution cookie.** Holding it means running code on every node; it lives only with Morphogen’s user.

## Notes and decisions that change

Today’s direction reverses part of the 2026-12-12 decision that Morphogen “proposes nothing” (S-242 c) and widens Morphogen from judging to keeping: a judge in CI and a keeper on the machine. The files-only contract between parts stands, and generate and judge stay separate (2026-12-06). Each note below gets a dated “current direction” line, not a rewrite of the old text.

| Repo | File | What changes |
| --- | --- | --- |
| Substrate | `DECISIONS.md` | a new row (the next free number after #78’s S-303): Morphogen has two halves, a frozen judge in a forge’s CI and a keeper (watcher plus the OTP orchestrator), both reading a map, catalogs and blueprints as files; Graphboard’s agents write them from Cognee; Substrate is the BDI agent and hands gaps to workers of the user’s choice; Cascode applies changes as provisional; the orchestrator is Elixir in its own repo. Qualifies S-242 (c) and S-239; S-245 stands; carries out S-293’s Erlang note |
| Substrate | `CLAUDE.md` rule 1 | the rule stands; name the artifacts in git as the contract between Graphboard and Morphogen |
| Substrate | `docs/composition.md` | the parts table, “One loop”, and the files table gains the map, catalogs and blueprints |
| Substrate | `README.md`, `docs/manager-principles.md` | parts list; the supervisor becomes Morphogen’s keeper; gaps go to workers |
| Cascode | `CLAUDE.md` | the “Decisions made with the user” line and the rule “Morphogen is the judge plus practice scoring and proposes nothing” |
| Cascode | `s1-specs/architecture.md` §10, `s1-specs/plan.md` | a “Corrected 2026-12-17” paragraph; provisional changes and log mining; the Morphogen row of the plan’s table |
| Morphogen | `BRIEF.md`, `README.md` (“Where it sits”), `CLAUDE.md` | a dated note above “The scope narrows”; blueprints, the judge and keeper halves and the orchestrator named; no builder agents |
| Morphogen | `README.md` (“On GitHub”), `judge.yml` | the three things any forge must give the judge; key-signed verdicts off GitHub |
| Morphogen | `docs/contract.md`, `schemas/` | files stay the contract; the map, catalogs and blueprints join cells in `morphogen-spec`; Backstage files become one import and export |
| Graphboard | `HANDOFF.md`, `README.md` | the three exporting agents; Cognee is Graphboard’s; the ledger and window lines |
| Project files | `graphboard/boards-design-2026-12-11.md` §9, `boards-build-plan-2026-12-12.md` | “Morphogen keeps reading Backstage files for now” is superseded; the window and agent pack go to Cascode |

## Open questions for Pete

The first four shape what Morphogen is; the rest can wait until their step.

1. **Where does the OTP orchestrator live:** answered 2026-12-17: its own repo, governed by Morphogen, as the keeper’s hands. Still open: what stays in compose until it starts everything.
2. **How does the keeper send a gap between map and blueprint:** as an intent to Substrate’s agent, which picks the worker, or to a worker catalog of the keeper’s own?
3. **What counts as the keeper doing well, so it isn’t rewarded for refusing or for churn?** My suggestion: the system’s KPIs hold, progress toward the blueprint rises, the adversary finds no worse change that passed, and a person samples refusals.
4. **Morphogen changing its own parts:** a person approves every one (my suggestion as the default), a second Morphogen instance watches the first, or self-improvement stays off.
5. **Keep Graphboard’s field-level ledger?** Cognee’s provenance records data items, not graph changes or entity merges, and Graphboard’s ledger records who changed which field.
6. **Where do the artifacts live:** in each governed system’s own repo beside its code, or in one repo per system that Morphogen holds?
7. **What a blueprint holds and how progress toward it is scored:** a check per component and interface, a share of KPIs met, or both?
8. **Who writes generated code:** answered 2026-12-17: whatever worker an intent matches, any LLM and harness the user picks; Morphogen has none of its own. Still open: how long a provisional change may run in the instance before the judge’s verdict, and what Cascode does if no verdict comes.
9. **Does Substrate keep the compose stack and pins,** or does deployment move to Morphogen entirely once the orchestrator exists?
10. **Keep the word “board”** for a Cognee dataset with Graphboard’s schema, or say “dataset”?
11. **The agent’s skills repo for the CI judge:** one private repo per agent root, and which forge first, GitHub or a self-hosted Forgejo or Woodpecker?
12. **The watcher’s System 2:** OpenCode like the agent, Claude Code, or a plain model call?
