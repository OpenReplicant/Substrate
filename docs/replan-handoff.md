# Re-plan handoff: where the build stands

For a fresh Claude Code session picking up the OpenReplicant re-plan; update it at every milestone. Rewritten short on
2026-12-20: the step-by-step record up to S-333 is this file's git history (before this commit) and the DECISIONS rows
S-313 to S-334, each with Pete's words.

- **The plan:** [replan-2026-12-18.md](replan-2026-12-18.md) (a copy of the Claude Doc, which Pete may keep editing).
- **The decision:** S-312 in [../DECISIONS.md](../DECISIONS.md).
- **What the parts add up to:** [the-whole.md](the-whole.md) (S-340), with what is not built: the picture of now, activation, fitness.
- **Where it is heading:** Cascode's
  [docs/design-2026-12-20.md](https://github.com/OpenReplicant/Cascode/blob/main/docs/design-2026-12-20.md). The shape is
  settled (S-335): Cascode in front, its quick levels answering each event as it arrives, a harness over ACP as System 2, so
  no terminal agent of our own. Section 8 has Cascode as a model, trained from its ledger by Morphogen. Morphogen as a
  product: its [docs/product-brief-2026-12-20.md](https://github.com/OpenReplicant/Morphogen/blob/main/docs/product-brief-2026-12-20.md)
  (merged 2026-12-21).

- **Since S-368 the stack knows itself:** the graph's board `stack` has the map and is told which parts work; Good and Bad are the target `wrong-answers`.
  Next, asked by Pete on 2026-12-25: catalogs of options with a researcher in Morphogen, and vocabularies to choose from standard ontologies in Graphboard.

- **Toward the first edition (2026-12-25, S-387 to S-390):** a project manager, the page Today, `scripts/setup.sh` and `scripts/update.sh`; [../CHANGELOG.md](../CHANGELOG.md) says
  what the edition is. What is left is Pete's: the tags, the announcement, GitHub's security settings before that, and using it for real work, which is what gives Morphogen
  something to improve. Left for later: voice, more connectors, OpenBao (until the first private service or a second person), anything new in Viewspace.

- **What is built and not used, and what is there twice:** [unused-2026-12-25.md](unused-2026-12-25.md), with advice for each.

## Build steps

| Step | What | State |
| --- | --- | --- |
| 1 | Freeze the old lines (archive tags, S-312, READMEs pointing to the plan) | done |
| 2 | Cascode's loop: tiers, exact cache, rule match, nearest case, abstain, the hash-chained ledger | done (S-313) |
| 3 | Cascode: skill standard v0.1 (`s1-specs/skill-standard.md`) | done (S-313) |
| 4 | Cascode: the System 2 tier (its own loop, or a harness over ACP), small toolset, context manager | done (S-314, S-315) |
| 5 | Cascode: recipes, profiles and the privacy limit | done (S-316) |
| 6 | Morphogen: supervision (cell behaviour, placement with `:via` names, proxies) | done (S-318) |
| 7 | Morphogen: watching (OTLP in, KPI patterns over windows, breaches to a Cascode loop) | done (S-319, S-320) |
| 8 | The first job end to end: the assistant | running; its check is Pete's use of it for real work |
| 9 to 12 | Morphogen's judge cell, growing the routing cell, Morphogen's agents; Graphboard as packs | Graphboard: done otherwise (S-339); the rest not started, see Next |

## What runs now

One assistant (`deploy/assistant/assistant.exs`, its words in `deploy/assistant/prompt.md`), a Cascode loop run as a cell in
Morphogen's release, in compose or on the host (`MORPHOGEN_ON`).

- **The assistant** (S-331, S-333, S-334) has two tools, `delegate` and `file_gap`, and thinks briefly first (`reasoning_effort`
  low). Sub-agents: `reader` in place (memory and files; appended to the conversation and cut off when it reports, so it must
  share the assistant's model, thinking setting and tool list, and calls its tools through `use_tool`), `coder` outside, over
  ACP, and `researcher` with a prompt of its own, only with `ASSISTANT_WEB=on`.
- **Look-ups** (S-334): `read` with `find` takes a few words and gives the best places in every file at once. Measured in a
  scratch copy: 15 of 16 right in a median of 57 s and 3 steps, against 14 of 16, 107 s and 7 steps before. Since S-353 the reader has five calls, then it
  reports: 29 of 32 right, 19 of them within 60 s, 50 s in the mean where it was 65.
- **The conversation and its pages** (S-332): `Cascode.Session`, read back from the ledger after a restart; `cascode_web` shows
  it (Chat, a run as a tree, Decisions) at `ASSISTANT_PORT`, signed in with `DESKTOP_PASSWORD`; `scripts/assistant.sh` is the
  terminal.
- **Its design** (S-379): the assistant is an environment, `deploy/environments/assistant.json`: a person's messages, rules (none yet), the model. Cascode's page `Design`
  changes it by hand or by asking the local model, and Morphogen starts the conversation again with it.
- **Memory** (S-345, S-366): the graph's board `conversations`. What it holds near a message comes with the message (`remind`); answers are kept after five idle
  minutes, less those marked Bad, and one marked later is forgotten. Recall gives no score, so something always comes back; the reply says where from. Cognee
  was the memory until 2026-12-23: on the same questions it had the right exchange for 53 of 100, and the graph for 69. It is out of the stack since S-366.
- **The lab** (S-356, S-359, S-363): Morphogen's pages, a window of the desktop: the questions and trials, the system's map with its settings and goals, and what runs now
  (loops, containers, the five services it asks how they are, measures, the last changes).
- **A starter** (S-360 to S-362): [starter.md](starter.md) says what ties the parts together and what is yours (`.env`, `agents/NAME.md`, your parts on the map). The chat
  model may be any server that speaks OpenAI's API.
- **The research hopper** (S-364): `morphogen research day`, off unless `research:` is set under `maintain:`. In its first run it read two papers for $0.44: eight claims, none of which a
  part of this map may try, since they need other tools for the reader.
- **The coder** (S-327): Qwen Code 0.30.6 in its own container, on a network with only the gateway, in clones of the
  repositories; local models only. Steps come back live, the patch with git; `scripts/changes.sh N` shows it and makes a
  branch after a yes. Slow: 3 to 14 minutes a job.
- **The web** (S-328): `mcp-searxng` and SearXNG in the profile `web`, off until `ASSISTANT_WEB=on`; only the `researcher` has
  it, and a private run never gets a tool marked `sends`.
- **The desktop** (S-329): Viewspace's page behind stock Caddy at `DESKTOP_PORT`, with the chat, the lab and the graph; it opens with the chat beside
  what holds the memory (S-346).
- **The graph** (S-341): Graphboard on Postgres (`graph`, `graph-db`), always there; `scripts/graph-load.sh` reads pull requests, decisions and the log into it.
- **Questions** (S-348): `questions/NAME.yaml`, what is broken or unclear, the answers that could be right and the trial that tells, kept with Morphogen's
  `morphogen/questions.py` (#168). The slow first answer came from memory that other programs took; the service `local-llm-keep` reads the model back (S-350).
- **The assistant as the research loop's subject** (S-349): its roles are in `catalog/roles.yaml`, what is looked for in papers in `research/watch.yaml`, what
  they claim in `claims/`. The first question with a trial, `questions/look-up-in-a-minute.yaml`, is answered (S-353); long trials run on Kaggle (`trials/kaggle/`).
  A trial needs no least gain (Morphogen #170): what is surely better is kept, and the next change is measured on top of it.
- **Morphogen looks after Substrate** (S-354): `MORPHOGEN_MAINTAIN=on` starts `morphogen maintain` on the host, which carries one question at a time
  from a missed target to a pull request (README, "Morphogen looks after it"). Trials are no longer run by hand. Two parts have a trial (S-355): the
  reader and the hand-over to it; what shapes an answer is in `deploy/assistant/settings.json`, with ranges in the map.
- **The office** (S-347), off until `OFFICE_DIR` names a folder: the service `office` (Graphboard's `watch folder`) keeps the board `office` in step with it, an
  expectation makes what is late a `Discrepancy`, `Cascode.Source.Graph` wakes a second session (`office`, with a recipe and a prompt of its own and one tool,
  `act`), and its proposal waits on the graph's page. The assistant's key only reads that board. Tried with made-up papers and the local model, two
  cases, once each: a promised day was proposed with the mail cited, and a reminder drafted, in 17 and 18 s.
- **Notes about the person** (S-351), off until `ASSISTANT_NOTES=on`: a session `notes` with one tool proposes on the board `people` what to remember of Pete, from each
  message of theirs, once the conversation is quiet. The assistant does not read them yet. Its words are `deploy/assistant/notes.md`, its log `notes.jsonl`.
- **The backup** (S-330): `scripts/backup.sh FOLDER` writes one encrypted file and reads it back; `--restore`. **Open, for Pete:**
  where copies go, the passphrase, whether it runs by itself. No copy of the real data yet.
- **Outcomes and work items** (S-337; Cascode #38, Morphogen #160): each decision keeps the assistant's `version`, and the session
  writes how it ended (never good or bad: that is Pete's word). When more than half of a day's answers take over 60 s, or the
  gateway fails, Morphogen writes `work/NAME.json` in `ASSISTANT_HOME`; nothing acts on it yet.
- **The look-up cases** (S-337): `cases/lookup/` asks a scratch copy questions whose answers are kept outside the repository.
  Two runs of version `8115922ffc60` on the 32 practice questions (2026-12-21): 28 and 27 right; 3 and 9 right within
  60 s; median 107 s (busy machine) and 90 s (some tests ran beside it). Two runs differ by that much, so a gain has to be larger.
  Later that day, on the new images, with the decider off and a quieter machine, the same reader had 28 right, 17 in time, median 50 s.
  So the speed came from what runs around it. A first new wording of `reader.md` (search wide at once, stop at the first place
  that says it) had 30 right, 18 in time, median 52 s, and no lead on the questions versions are chosen on: **not adopted**.
  Compare versions only when both run in the same conditions.
- **Events and lanes** (S-335; Cascode #35 to #37):
  - An event from any source (`POST /api/event`, a timer) goes into the ledger before anything else happens.
  - The quick levels answer events while System 2 works; events stay out of the conversation's earlier context.
  - The "Interrupting" panel in the chat page sets how a message cuts in: at once by default, after a pause, or never; and
    the last message or each one.
  - Each source has a rate limit (60 a minute by default).
  - `POST /api/outcome` records what came of a decision, by its number or by its event's `id` and `source`. Nothing
    sends outcomes yet.
- **Starting and restarting:** `scripts/up.sh` recreates only the services whose configuration changed (S-334).

## What to know before changing things

- **Merge order:** Cascode, then Morphogen (it pins Cascode's commit in `system/mix.exs`), then Substrate (it pins
  Morphogen's in `repos.yaml`); never squashed, or a pin points at nothing. Claude merges its own pull requests in Cascode,
  Viewspace and Substrate once the tests pass; Morphogen's are Pete's (S-332). Morphogen's judge checks are red by design.
- **Testing a change to the assistant:** a scratch container from Morphogen's image, on the compose network, with its own home
  and memory hooks off, never the live one. After any change to the prompt or history, ask it something it must look up.
- **The model server:** `reasoning_effort` takes none, low, high and xhigh (medium is refused); a tool choice by name is
  ignored. Bifrost drops `chat_template_kwargs`. Reading a prompt costs about 6 ms a token, once; then it is cached.
- **Images** are named by what goes into them, so a new pin is a new image. Morphogen's image builds from GitHub
  (`MORPHOGEN_REF`): push a branch before building from it.
- **Elixir 1.18.4 on OTP 27.3.4**, in `~/.local`, for all the Elixir here (S-317).
- **Never** commit Pete's uncommitted `deploy/runtime/Containerfile` or drop `stash@{0}`; the stack's `deploy/` is mounted
  live, so work in a worktree.

## Next

Agreed with Pete on 2026-12-23, before what is below: trust and invalidation of facts in Graphboard, then a model of the people the assistant works with, then a
catalog of options.

0. **The look-up step in the assistant** (2026-12-22). Cascode #41 to #44 bring operators, a step that starts a sub-agent (`starts:`) and
   the check on operators in use; `morphogen.system` in `repos.yaml` is there since S-344. Measure it in a
   scratch copy first. The next question: the reader's first search done for it, with the brief, so that it starts with what was found and saves a call
   (Cascode refuses `:remind` to a sub-agent in place today); then passages found by small models as its head start. Then the test at the end of `the-whole.md`.
1. **Morphogen, reshaped before the pilot** (Pete: "it needs to be built out or reshaped more before that run"): the
   brief's decisions first (builder agents, where the map lives, the pilot), then its order of work, beginning with taking in a spec and asking about what it leaves out.
2. **A spec in, a system out** (Pete, 2026-12-20), with Pete's next project as the pilot: Morphogen checks the spec, asks what
   it leaves out (goals that can be measured, limits, roles, interfaces, examples, open decisions), maps it into the graph, and
   has it built through a coding harness, Claude Code first (Pete trusts the latest Opus and Sonnet for this). Waiting for
   Pete's spec.
3. **Rollback of what Cascode learns live** (S-335, designed, not built). The quick levels are taught answers as they
   happen, and they rebuild from the ledger's taught entries, so going back is exact:
   - Cascode: open a session at a ledger point, leaving out what was taught after it, and record that point in `version`.
   - Limits on live learning as settings beside the interrupt settings: a confidence cap, how much traffic new answers may
     take. A bad outcome removes an answer.
   - Morphogen: a KPI window over outcomes per version; a breach rolls back to the last good point by itself.
   - Who approves what: undoing needs no one (it goes back to something already approved, and is listed afterwards);
     taught answers inside the limits need no one each; new levels, thresholds and strategies go through the judge, then
     Pete's digest or his allowance; fitness functions always to Pete.
   - Build it when something sends outcomes; until then nothing would trigger it.
4. **Fitness, first step** (section 7): outcome senders for what is at hand (the next message moved on, rephrased or
   interrupted; time; tokens; the coder's exit status and tests), and each decision's policy version, what each level offered
   and with what confidence; then calibrate one threshold with them.
   A person gates changes, never single decisions, through a short digest with provenance (the design note, section 8),
   so as not to tire them.
5. **Looking back** (Pete, 2026-12-20): when the assistant is idle, a run in place looks at the decisions since its last look,
   with what the decision model said in the shadow, and labels them (as `system2`, below Pete's word, never a score of its own
   answer); a new message interrupts it. This replaces sorting first, which was removed in S-332.
6. **Step 9, the judge**: its hidden cases (`morphogen-judge`) are reworked with it, so the expired `MORPHOGEN_CASES_TOKEN` is
   not worth renewing first. Since Morphogen #172 and #173 only a change to a judged cell needs it.

Later, as Pete wants them: privacy as a setting (S-324); voice in the same page; the page as an environment an agent acts
in; the prompt tuned by Morphogen; the Erlang against Elixir benchmark (same problems, same hidden tests, after step 9); a
code graph for the coder (`codebase-memory-mcp`, then `CodeGraph`); `"mainContent" => true` for `web_fetch` when
`mcp-searxng` releases that option; Runic when a feature needs it; other machines (an always-on VPS as the hub, this GPU as a
worker, Kaggle for batches).

## Open questions

- Who sets the first KPI targets (the plan: Pete sets top goals and hard limits)?
- Which harnesses speak ACP natively and which through an adapter, at the pinned versions (Claude Code's adapter is
  `agentclientprotocol/claude-agent-acp`, Apache-2.0; its use with a plan's sign-in is unchecked).
- `claude -p` on Pete's plan: Anthropic's help page said on 2026-12-20 that it draws on the plan's limits; a change was paused.
  Pete is fine with any proxy that drives the real `claude`.

## Where earlier work sits

Open pull requests from before the plan, none merged, each to be closed or adapted when its topic comes up:

| Where | What | Fate |
| --- | --- | --- |
| Substrate #79 | direction notes; S-308 to S-310 (Cognee agent user, provenance) | adapt: agent user and provenance stay |
| Substrate #80 | Elixir agent libraries and Qwen Code (`docs/elixir-agent-libraries.md`) | keep: ACP, Alloy, Qwen Code's settings |
| Substrate #75, #72 | little-coder on pi; a small local model as manager (S-287) | not in the plan |
| Cascode #20, Graphboard #20 | direction notes; Graphboard's mapper, blueprint and catalog skills | adapt: the skills move to Morphogen |
| Morphogen #145, #146 | held-out tests behind a wall; the keeper's plan | adapt: into steps 9 and 11 |

Earlier design documents are in [earlier/](earlier/) (how the parts fitted together, the manager's principles and the
analysis of 2026-12-17; graphboard's boards design and build plan; "Plan the move",
2026-12-17, which the re-plan replaces), and the research on growing cells in
[research/growing-cells-2026-12-19.md](research/growing-cells-2026-12-19.md). The stack that scripts drove is at the tag
`archive/scripts-1`.
