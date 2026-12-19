# Re-plan handoff: where the build stands

For a fresh Claude Code session picking up the OpenReplicant re-plan. Written 2026-12-19; update it at every build step.

- **The plan:** [replan-2026-12-18.md](replan-2026-12-18.md) (a copy of the Claude Doc, which Pete may keep editing).
- **The decision:** S-312 in [../DECISIONS.md](../DECISIONS.md), with Pete's own words.
- **Pete's six answers (2026-12-19):** rebuild Cascode and Morphogen in place with clear archive tags; the llama.cpp
  build already tuned for the GTX 1070 runs the assistant, and engine and context length are Cascode's to tune;
  self-adoption and audit grading are toggles Pete owns, kept away from the agent; the judge becomes a CI runner that
  can gate any repository on any forge, with a full overhaul; the research loop returns as Morphogen's agent for
  finding candidates (morphological cataloguing).

## Build steps

Numbered as in the plan sorted to the split Pete confirmed on 2026-12-19 ("cascode is the cascading agent loop"):
steps 2 to 5 build Cascode, the loop on its own, and steps 6 to 9 build Morphogen on top of it. That version of the
plan is on branch `claude/project-thread-p953el` until Pete merges it.

| Step | What | State |
| --- | --- | --- |
| 1 | Freeze the old lines: archive tags, the S-312 row, READMEs pointing to the plan | done: the four PRs merged and the archive tags are on GitHub |
| 2 | The Cascode loop: a library that takes one input and returns a decision; tiers (exact cache, rule match, nearest case, abstain) and an append-only, hash-chained ledger | done, waiting for Pete to merge Cascode #23 |
| 3 | Skill standard v0.1 | **next** |
| 4 to 5 | the System 2 tier over ACP (OpenCode first), recipes, profiles and the privacy limit | not started |
| 6 | Morphogen's supervision skeleton | started: Morphogen #148 (draft) holds the cell behaviour, placement, proxies, Observe and Match moved out of Cascode |
| 7 to 12 | Morphogen's watching, the first job end to end, the judge cell, growing `triage`, Morphogen's agents, graphboard as packs | not started |

Each step ends with the checks the plan lists; the next step starts only when they pass.

### Step 2 as of 2026-12-19

- **Cascode #23** (branch `claude/project-thread-pnbkrc`): `mix test` passes offline (16 tests), and CI runs it on
  Elixir 1.14/OTP 25 and 1.18.4/OTP 27.3.4. The replay check passes: `test/fixtures/python_replay.jsonl`, recorded
  with the Python ExactCache and NearestCase by `scripts/replay/record_python_ledger.py` (Python Cascode writes no
  per-decision ledger of its own), gets the same tier, action and confidence at all 300 steps.
- The loop is a value with no processes (`Cascode.new/1`, `decide/2`, `teach/4`, `outcome/3`), so a Morphogen cell
  can embed one. The ledger's entries are `decision`, `taught` and `outcome`.
- **Elixir in the cloud container:** Ubuntu's packages (Elixir 1.14.0, OTP 25.3). builds.hex.pm and GitHub release
  downloads are blocked there, so no Hex packages can be fetched; the code has no dependencies yet.
- **Morphogen #148** (draft, branch `claude/project-thread-pnbkrc`, folder `system/`): the supervision code first
  built in Cascode, moved as it was, as the start of Morphogen's step 6. It does not depend on Cascode yet.

## Open technical questions (from the plan)

- Who sets the first KPI targets (the plan: Pete sets top goals and hard limits; a KPI-writing agent waits until after the MVP)?
- Which ACP client for Elixir: `ex_mcp`, `acpex` or a small one of our own (Substrate #80 lists them)? Step 4 (the System 2 tier) needs the answer.
- Claude Code through ACP needs an adapter whose licence and state are unchecked (after the MVP).
- No Elixir OTLP receiver is assumed: step 7 writes a small OTLP/HTTP endpoint against a pinned OTLP spec version.
- Voyager's MCP as the mapper's view of the BEAM: licence, and whether read-only process state is fine for an agent to see.
- When Viewspace's NATS package gets built (off the MVP's path).

## Where earlier work sits

The plan's table "What carries over and what retires" says what each piece becomes. Open pull requests from before the plan:

| Where | What | Fate in the plan |
| --- | --- | --- |
| Substrate #79 (`claude/project-thread-h09o5x`) | dated direction notes and S-308 to S-310 (Cognee agent user, provenance tracking) | adapt: the agent user and provenance stay, the notes are replaced by the plan |
| Substrate #80 (`claude/project-thread-sqj3aa`) | Elixir agent libraries and Qwen Code (`docs/elixir-agent-libraries.md`) | keep: ACP, Alloy, Qwen Code's wrapper settings |
| Substrate #75 (`little-coder-pi-mcp`), #72 (`research/2026-12-15`) | little-coder on pi; can a small local model be the manager (S-287) | not named in the plan |
| Substrate branch `claude/project-thread-hc4pbw` (no pull request) | the manager set up to talk and do short tasks; claims S-308 to S-311 | not merged; its S-numbers clash with #79's |
| Cascode #20, Graphboard #20 (`claude/project-thread-h09o5x`) | dated direction notes; Graphboard's mapper, blueprint and catalog skills | adapt: the skills move to Morphogen |
| Morphogen #145 (`claude/project-thread-h09o5x`) | held-out tests behind a wall; the keeper's map and Elixir catalog | adapt: its picks serve cell runners; the wall rule stays |
| Morphogen #146 (`claude/project-thread-sqj3aa`) | the keeper plan's phases (`docs/keeper-plan.md`) | adapt: folds into build steps 9 to 11 |
| Viewspace #7 (`claude/live-state-plan`) | the NATS live-state package plan | keep, off the MVP's path |

Earlier design documents:

- [earlier/boards-design-2026-12-11.md](earlier/boards-design-2026-12-11.md) and
  [earlier/boards-build-plan-2026-12-12.md](earlier/boards-build-plan-2026-12-12.md): graphboard's boards design and
  build plan, copied from the project's shared folder (their latest versions, 2026-12-17). Older versions were in
  graphboard's `docs/` until its commit `9d0113e` removed them.
- [earlier/plan-the-move-2026-12-17.md](earlier/plan-the-move-2026-12-17.md): the Claude Doc "Plan the move: Morphogen,
  Cascode, Graphboard, Substrate" (2026-12-17), which the re-plan replaces.
- Per-thread working notes live in the Claude app's shared project folder (`.task-notes/`), outside git. They are
  unchecked claims; what they point to is the pull requests above. Two files from the Viewspace live-state thread
  (`viewspace-live.map.yaml`, `viewspace-live.catalog.yaml`) are only there.
