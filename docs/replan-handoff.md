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

| Step | What | State |
| --- | --- | --- |
| 1 | Freeze the old lines: archive tags, the S-312 row, READMEs pointing to the plan | in progress, see below |
| 2 | Cascode skeleton in Elixir: a supervised app (Observe, Match, the tiers, the System 2 wrapper, the ledger), the cell behaviour, one placement function with `:via` names, proxy templates for components off the BEAM, CI running the offline tests | **next** |
| 3 to 12 | ledger and tiers, skill standard v0.1, the ACP wrapper over OpenCode, Observe and KPI patterns, recipes and the privacy limit, the first job end to end, Morphogen's judge cell, growing triage, Morphogen's agents, graphboard as packs | not started |

Each step ends with the checks the plan lists; the next step starts only when they pass. Step 2's check: `mix test`
passes offline, and killing any child restarts it without losing ledger entries.

### Step 1 as of 2026-12-19

- **Tags, made but not pushed.** The session that made them could not push tags (only its working branch). Pete, or
  any session allowed to push tags, runs in each clone (tag on that repository's main as of 2026-12-19):

  ```
  git -C cascode    tag -a archive/python-1  af44785 -m "Archived 2026-12-19: main before the OpenReplicant re-plan (Substrate S-312)"
  git -C morphogen  tag -a archive/rebuild-7 903bbc0 -m "Archived 2026-12-19: main before the OpenReplicant re-plan (Substrate S-312)"
  git -C graphboard tag -a archive/app-1     9449766 -m "Archived 2026-12-19: main before the OpenReplicant re-plan (Substrate S-312)"
  git -C substrate  tag -a archive/scripts-1 f518835 -m "Archived 2026-12-19: main before the OpenReplicant re-plan (Substrate S-312)"
  ```

  then `git push origin archive/<name>` in each. The plan's check for step 1 is that these tags exist on GitHub.
- **Pull requests (branch `claude/project-thread-mk8drg` in each repository), for Pete to merge:** Substrate #81 (this
  file, the plan, S-312, the README note), Cascode #22, Graphboard #21, Morphogen #147 (README notes).
- **Morphogen #147's `judge / judge` check fails** before judging anything: it cannot clone the held-out cases
  repository (`OpenReplicant/morphogen-judge`), as if `MORPHOGEN_CASES_TOKEN` had expired or lost access. Main's own
  merged pull requests (#142 to #144) passed this check, so the secret, not the README change, is the likely cause. Only
  Pete can renew the secret; the check retires with the old judge anyway (build step 9).

## Open technical questions (from the plan)

- Who sets the first KPI targets (the plan: Pete sets top goals and hard limits; a KPI-writing agent waits until after the MVP)?
- Which ACP client for Elixir: `ex_mcp`, `acpex` or a small one of our own (Substrate #80 lists them)? Step 5 needs the answer; step 2 does not.
- Claude Code through ACP needs an adapter whose licence and state are unchecked (after the MVP).
- No Elixir OTLP receiver is assumed: step 6 writes a small OTLP/HTTP endpoint against a pinned OTLP spec version.
- Voyager's MCP as the mapper's view of the BEAM: licence, and whether read-only process state is fine for an agent to see.
- When Viewspace's NATS package gets built (off the MVP's path).
- Elixir and Erlang are not installed in the cloud container this was written in; step 2 needs them (ask Pete before installing).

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
