# Re-plan handoff: where the build stands

For a fresh Claude Code session picking up the OpenReplicant re-plan. Written 2026-12-19; update it at every build step.

- **The plan:** [replan-2026-12-18.md](replan-2026-12-18.md) (a copy of the Claude Doc, which Pete may keep editing).
- **The decision:** S-312 in [../DECISIONS.md](../DECISIONS.md), with Pete's own words.
- **Pete's six answers (2026-12-19):** rebuild Cascode and Morphogen in place with clear archive tags; the llama.cpp
  build already tuned for the GTX 1070 runs the assistant, and engine and context length are Morphogen's to tune;
  self-adoption and audit grading are toggles Pete owns, kept away from the agent; the judge becomes a CI runner that
  can gate any repository on any forge, with a full overhaul; the research loop returns as Morphogen's agent for
  finding candidates (morphological cataloguing).

## Build steps

| Step | What | State |
| --- | --- | --- |
| 1 | Freeze the old lines: archive tags, the S-312 row, READMEs pointing to the plan | done: the four PRs merged and the archive tags are on GitHub |
| 2 | The Cascode loop: an Elixir library, the tier behaviour (answer with a confidence or abstain), exact cache, rule match, nearest case, abstain, and the hash-chained ledger; no supervision, placement or telemetry intake | done: Cascode #23 merged (see below) |
| 3 | Cascode: skill standard v0.1 | done: Cascode #24 merged (see below) |
| 4 | Cascode: the System 2 tier (ACP wrapper over OpenCode, small toolset plus `find_tools`, context manager) | done: Cascode #24 and Substrate #85 merged (see below) |
| 5 | Cascode: recipes, profiles and the privacy limit | done: Cascode #25 and Substrate #86 merged (see below) |
| 6 | Morphogen: the supervision skeleton (cell behaviour, placement with `:via` names, proxy templates) | done: Morphogen #149 merged (see below) |
| 7 | Morphogen: watching (OTLP receiver, KPI patterns, breaches handed to a Cascode loop) | done: Morphogen #149 and Substrate #87 merged (see below) |
| 8 | The first job end to end: the assistant in compose, with a chat window since S-325 | built and run live; its check is Pete's use of it for real work (see below) |
| 9 to 12 | Morphogen's judge cell, growing the routing cell, Morphogen's agents, Graphboard as packs | not started |

Each step ends with the checks the plan lists; the next step starts only when they pass. Step 2's check: `mix test`
passes offline, and replaying a ledger recorded by Python Cascode gives the same decisions from exact cache and
nearest case at the same settings.

Scopes were corrected on 2026-12-19 (Pete: "cascode is the cascading agent loop... sort the rest where it belongs"):
Cascode is only the loop, and supervision, placement, proxies, telemetry intake and KPI matching belong to Morphogen.
Supervision-skeleton code written earlier as Cascode's step 2 moved to Morphogen #148 (merged, folder `system/`), as
the start of Morphogen's step 6.

### Step 2 as of 2026-12-19

- **Cascode #23** (branch `claude/project-thread-pnbkrc`): `mix test` passes offline (16 tests), and CI runs it on
  Elixir 1.14/OTP 25 and 1.18.4/OTP 27.3.4. The replay check passes: `test/fixtures/python_replay.jsonl`, recorded
  with the Python ExactCache and NearestCase by `scripts/replay/record_python_ledger.py` (Python Cascode writes no
  per-decision ledger of its own), gets the same tier, action and confidence at all 300 steps.
- The loop is a value with no processes (`Cascode.new/1`, `decide/2`, `teach/4`, `outcome/3`), so a Morphogen cell
  can embed one. The ledger's entries are `decision`, `taught` and `outcome`.
- **Elixir in the cloud container:** Ubuntu's packages (Elixir 1.14.0, OTP 25.3). builds.hex.pm and GitHub release
  downloads are blocked there, so no Hex packages can be fetched; the code has no dependencies yet.
- **Morphogen's `judge / judge` check** still fails on every pull request (#147, #148) before judging anything: it
  cannot clone `OpenReplicant/morphogen-judge`, so `MORPHOGEN_CASES_TOKEN` likely needs renewing. Only Pete can; the
  check retires with the old judge (build step 9).

### Step 3 as of 2026-12-18

- The standard is `s1-specs/skill-standard.md` in Cascode: SKILL.md plus `system1/` with `manifest.json`,
  `triggers.json`, `fast_path.json` and `evals/cases.jsonl`. `Cascode.Tier.Skills` loads skill folders into the loop.
- The plan's checks: the six starter skills (`priv/skills/`) and the example (`test/fixtures/skills/order-desk`) pass
  the `skills-ref` validator; the compiled tree decides exactly like the interpreted one on the example's 249 cases,
  recorded from the Python order desk, and on 18,000 random pairs of a fast-path and an input; a stale skill is
  refused and its inputs go to the next tier. All 29 Elixir tests pass on 1.14.0 and 1.18.4.
- The choices made on the way are S-313. Not built: shadow running of a stale skill, and parameters for actions (an
  answer is an action's name). The starter skills have not been tried with a model; their tools come in step 4.
- This machine has Elixir 1.18.4 and OTP 27.3.4 in `~/.local/lib`, linked in `~/.local/bin`.

### Step 4 as of 2026-12-18

- `Cascode.Tier.System2` starts a backend over ACP for each decision the other tiers abstain from. The backend reaches
  the model and the tools only through two addresses on 127.0.0.1 that Cascode serves, so the caps, the context
  manager, the ledger's steps and the gateway's key are Cascode's, whichever backend runs.
- The plan's checks: 26 new tests run it against a scripted ACP agent and a scripted model, offline (55 in all, on
  1.14.0 and 1.18.4). Live, OpenCode 1.19.6 on the local Qwen4 35B, through the gateway, finished two small tasks
  correctly in about 49 s each, with every step in the ledger: an order's total confirmed by a sub-agent (7 model
  calls), and a ship-or-hold decision with a tool found through `find_tools` (12). From the second turn on the model
  server re-read 77 to 152 tokens of about 1,000: the unchanged start is reused.
- OpenCode needs no internet here: the same run passes with only a loopback network.
- The choices made on the way are S-314. Not built: the model's own plan and facts in the scratchpad, prefill, recall
  before each turn, OpenTelemetry spans, promotion of tools, other backends. The Cognee client was written from the
  pinned source and tested against a stub, not yet against a running Cognee.
- The `ledger` tool shows past outcomes and taught answers only with the tier's option `outcomes: true`. Off by
  default, because no reward or label may reach a decision (S-315).

### Step 5 as of 2026-12-19

- The recipe table is `deploy/recipes.json`: five classes, three profiles, `local only` in force. `"profile"` in that
  file is where Pete picks another. Cascode reads it (`Cascode.System2.Recipes`); nothing in Substrate runs the loop yet.
- A task is private unless its input says `"private" => false`. A private task and its sub-agents reach only
  `local-llm`: Cascode checks every request as it leaves, and sends it with the key of a new gateway caller,
  `cascode:private`, that Bifrost holds to `local-llm` too.
- A task that is not private gets no memory, workspace, catalog tool or ledger entry that may hold private data, unless
  it was said to be open.
- The plan's check: 9 new tests (64 in all, on 1.14.0 and 1.18.4) run every profile with a private and an unmarked task
  and look at what reached the gateway. Bifrost itself, asked directly with the private key, refuses NIM (403), also as
  a fallback (the ordinary key's fallback is answered), and allows nothing when no local model is configured. Live, under
  `best quality`, a private coding task ran on the local Qwen and an open one on NIM.
- Cascode is developed and tested on one Elixir, 1.18.4 on OTP 27.3.4 (S-317). The 1.14 results above are history.
- The choices made on the way are S-316. Not built: labels on stored memory and on each input's source, classifiers
  that raise a label, a recipe that names its harness (there is one), tools for files, shell and git, the
  `researcher` agent, and learning which recipe scores best.

### Steps 6 and 7 as of 2026-12-19

Both are in Morphogen's `system/`, which pins Cascode by commit: merge Cascode first, and not squashed, or the pin must
move.

- **Step 6's check:** killing any part brings it back, with the live map compared each time with what the processes
  themselves say their parents are. Live, with Bifrost and the CPU embedder from compose: killing a proxy reconnected
  it and left the container untouched; stopping and starting the container showed as down, then up.
- A loop cell (`Morphogen.Cell.Loop`) is its ledger's only writer. Killed while deciding, it comes back with what it
  was taught. The Cognee and Collector proxies are tested against stubs only.
- **Step 7's check:** a fixture with three incidents gives exactly the expected breaches, at seconds worked out by hand,
  and the clean one, which holds two near misses, gives none. On 200 random runs the evaluator agrees with the plain
  definition. From an HTTP request to a plan in a cell's ledger is one test.
- **Step 7 on recorded traces (S-320):** Bifrost v2.3.2 through the OpenTelemetry Collector 0.167.0 into Morphogen,
  221 embedding requests with the model stopped in the middle. Morphogen reported the breach and its end at the seconds
  that the client's own log gives. The recording is `test/fixtures/traces-recorded.jsonl.gz`; the two incident fixtures
  are still made (`test/fixtures/make.exs`). A pattern about requests must select `span_kind` `server` (S-320).
- The gateway's traces reach Morphogen in compose since step 8. Cognee's have not been recorded.
- The KPI file's format is in `Morphogen.Kpi`. No targets are set; step 8 ships one provisional pattern.
- The choices made on the way are S-318 to S-320. Not built: carrying a plan out (a plan is only reported), metrics and
  logs, windows that survive a restart (a restarted evaluator starts empty), signed KPI files.
- Known gap in Cascode: if a cell is killed while System 2 waits for the model, that run stops only at its next step.

### Step 8 as of 2026-12-19

Branches: `replan-step-8` in Cascode and Substrate, `system-step-8` in Morphogen. Merge Cascode, then Morphogen (it pins
Cascode's commit), then Substrate (it pins Morphogen's), none of them squashed. The choices are S-321; how to use it is
in the README, "The assistant".

- **Run live** on this machine, OpenCode with the local Qwen4 35B: a quick answer, a question answered from the files, a
  fact noted in Cognee and recalled in a new conversation, and a question handed to the reader sub-agent. Times were 15
  to 86 s a message, the longest with a cold model. Both ledgers verify, and each message has its class, recipe, cost,
  time and result.
- **A correction is learned:** after `/class`, and a restart of Morphogen, the same message was routed from the exact
  cache, with no model call. Only the same words match; rules and nearest cases for the routing are step 10.
- **An outage is reported:** with the chat model stopped, messages came back with the reason, after about 80 s of
  OpenCode's own retries, and Morphogen logged the breach 14 s after the stop. That run showed that breaches were
  reported to no one; they are now lines in the log.
- **Still open, the plan's check:** Pete uses it for real work. The test messages were deleted from the ledgers and
  Cognee, so the record starts with Pete's.
- **Not built:** tools that change files or run commands (so `coder` only proposes), web search, Cascode's own traces,
  a window in the desktop. A message cut off by a killed cell gets no result row. A restart of Morphogen forgets a
  breach that is going on, and reports it again if it still is. `manager-triage`'s logged turns were not loaded as first
  cases: they know two actions (reply, work), not the five classes.

**Then, in the same pull request (S-322):** "let's further de-python Substrate in this PR... its just containers and
config." Substrate is now a compose file, configuration and shell.

- **Two ways to run Morphogen**, by `MORPHOGEN_ON` in `.env`: in an Alpine container, or on the host as a unit of your own
  systemd. The rest stays in containers. The README has the differences; the container holds the assistant to its files
  better.
- **Images:** Morphogen with Cascode 58 MB, 281 MB with OpenCode, in place of the 4 GB runtime image. Cognee's is Debian
  (1.7 GB): LanceDB and ONNX Runtime publish no builds for Alpine. Both are named by what goes into them, so a new pin is a
  new image.
- **Retired to the tag `archive/scripts-1`:** the agent's container, the judge's service, the desktop, the manager and its
  shadow, the learners, the trials, the dogfood plugin, Graphboard's host commands, and every Python script. What steps 9
  and 10 need again (the judge, the labelled cases) is there or in `cases/triage/`.
- **`triage` runs without the model's thinking** (Pete: "have we tried running 'triage' with Qwen's thinking disabled?").
  On 20 made-up messages, each twice both ways: 38 of 40 right without it and 39 with it, 3.7 s against 5.1 s (medians),
  faster in 34 of 40 pairs. Too few to show a small loss of accuracy. The field is `reasoning_effort: "none"`; Bifrost
  drops `chat_template_kwargs` without an error.
- **No compose service uses `deploy/runtime/Containerfile`** any more. It stays for the harness tests below.
- **The folder's default ACL overrode `umask`**, so a rewritten `.env` came out readable by others; `env_put` now sets the
  mode itself.

### After step 8, 2026-12-19

- **Cascode runs System 2's loop itself** (`Cascode.System2.Loop`, in Elixir). It is the default; a harness stays an option
  behind the same seam: OpenCode, and now Qwen Code. On the same local model and messages: sorting a message, 36 of 40
  right in 2.0 s against OpenCode's 35 of 40 in 3.8 s; in a second run with Qwen Code, 17 of 20 in 2.7 s against its 15
  of 20 in 7.3 s. Eight questions about our own files, each asked twice, all at low effort: 14 of 16 right, OpenCode 12,
  Qwen Code 15 with our prompt and 13 with its own added; at the model's own effort our loop had 16. Samples this small
  show no clear difference in right answers, only that the harnesses' loops add none (their own tools were off). OpenCode sends a low effort without
  saying so.
- **Hooks** (`Cascode.Hooks`): named stages, after Claude Code's, from an input arriving to the decision. A process can
  watch them all; a function can refuse at those that come before the fact. Morphogen's cells pass `hooks:` through.
- **Clean-ups, a tag for each:** Cascode's Python (`archive/python-2`), Graphboard's own app and agent
  (`archive/app-2`), two of Morphogen's demos (`archive/demos-1`), Viewspace's NATS plan (`archive/nats-live-state`).
  Graphboard's learner and fact check asked a service of Cascode's Python, so nothing answers them now; both are off.

### The chat window, 2026-12-19 (S-325)

Branches: `interrupt` in Cascode, `messages-feed` in Morphogen, `elixir-app` in Viewspace, `chat-window` in Substrate. Merge
Cascode, then Morphogen (it pins Cascode's commit), then Viewspace, then Substrate (it pins the last two), none squashed.

- **The window** is Viewspace's new Elixir app (`app/`, Phoenix LiveView), a service of this compose file. It shows the
  steps live, lets a message cut in, asks for approvals, and sends back Good, Bad and the right class.
- **Interrupting is real:** `Cascode.interrupt/1` ends a run in the middle of a reply. Live, a story was cut off about a
  second after it was asked to stop, and the next answer came 2.4 s later.
- **Morphogen's feed** (`Morphogen.Messages.Feed`) is how the window hears of it: Cascode's hooks in, long polls out.
- **`read` can find:** asked about one decision, the assistant paged through `DECISIONS.md` by guessed line numbers for
  over 12 steps. `read` now takes `find` and returns the lines that hold a text, from a file or a folder.
- **Without thinking first:** the assistant, not its sub-agents. Nine questions about our own files, each twice both ways, with
  `find`: 17 of 18 right either way, 70 s against 78 s on average, about 40 s in the median. Both misses were on a
  question that had gone stale (OpenCode's pin, since removed), which the replies said. The question that took over 12 steps
  took 2 or 3.
- **A tool with nothing behind it now stops the start.** `researcher` had `find_tools` with an empty catalog, so it had no way
  to search at all, and nothing said so. Files come in pages of whole lines.
- **A correction to "harnesses add none":** in those trials OpenCode and Qwen Code had their own tools switched off and only
  ours on. They compared the loops, not a harness with its own tools.
- **Checked live** in both ways to run Morphogen: an answer, Stop, a refused note (not asked again), and Ctrl-C in the
  terminal client, which now stops the assistant too.
- **Not done:** Viewspace's desktop, through Caddy, in front (the window and Cognee's own page in its frames; a trial of the
  window behind Caddy worked); the conversation is lost when the window's program restarts.

### Memory without asking, 2026-12-19 (S-326)

Branches `cognee-hooks` in Cascode, Morphogen and Substrate, each on top of the chat window's; Viewspace does not change.

- **Recall as a message arrives:** `remind` in Cascode looks the message up and puts what it finds after the task, as a
  `recall` step in the ledger and the chat window. A hook still only watches or blocks.
- **Remembering:** `Cognee.keep` sends each answer to memory after five idle minutes, less those marked Bad.
- **Checked live** on a scratch dataset: a new conversation knew what an earlier one was told; an answer marked Bad was not
  kept; and with a wrong port planted in memory, two questions about it were answered from the files, which the replies
  said were newer. Those two took 77 and 86 s.
- **Cognee's conflict review is off.** It ran after every `remember` on a model that cannot do it, for over six minutes. The
  same two answers are now remembered in 18 and 7 s.
- **To watch:** recall gives no score, so something always comes back, related or not. It is labelled so.

### The coder (S-327, 2026-12-19)

- **What it is:** Qwen Code 0.30.6 with its own tools on, in a container (`deploy/coder/`), behind the assistant's `coder`
  sub-agent. Pete picked one harness over a comparison. It speaks ACP on a Unix socket in `.state/coder`, so Morphogen finds
  it from compose and from the host. In Cascode it is the backend `Cascode.System2.Remote`.
- **What holds it:** its network has the gateway on it and nothing else; its gateway key reaches local models only; it sees
  the repositories' `.git` folders, read-only, and works in clones of them. `.env` and uncommitted work are not there.
- **What comes back:** each step, as it happens, in the ledger and the chat window; a report; and the patch, taken with git by
  `job.sh`. `scripts/changes.sh N` shows it and makes a branch after a yes.
- **Run live** on the local Qwen4 35B: a one-line change to Cascode with its test, 203 s, 132 tests run inside; and a message
  to the assistant asking for `/help` in `scripts/assistant.sh`, 270 s from message to answer, with a patch whose tests pass on
  a branch. An interrupt in the middle of a command ends it, and the next job can start about 2 s later.
- **Slow:** the Cascode change asked through the assistant took 9 minutes once and 14 another time (23 model calls by the coder,
  540,000 tokens, 12.6 minutes of it). With `read`, the assistant also did the coder's reading first, and one run had not
  handed over after 9 minutes; the recipe `coding` now has no `read`, and the next run handed over after 12 s. One run each,
  so these are not measurements of which is better.
- **Not covered:** a whole job with Morphogen on the host (`MORPHOGEN_ON=host`); only the socket, a job's first steps and an
  interrupt were tried from there. Viewspace's tests (Go, and Phoenix's packages) and Graphboard's (Python) cannot run in the container. The
  yes is in a terminal; in the chat window it would need a part that may write to the repositories.

### The web (S-328, 2026-12-19)

- **What it is:** `Cascode.System2.MCP` calls one tool of an MCP server over HTTP (MCP's revision of 2026-07-28 only). The
  first server is `mcp-searxng`, with SearXNG behind it; both are services of `deploy/compose.yaml` in the profile `web`.
- **Off until Pete turns it on** with `ASSISTANT_WEB=on`. Then only the `researcher` has `web_search` and `web_fetch`, and
  nothing else. Cascode refuses to start a run for private tasks that has a tool marked `sends` beside any private source.
- **What is left to trust:** the assistant writes the researcher's brief and has seen private things. `ASSISTANT_ASK` with
  `web_search web_fetch` asks for a yes each time.
- **A new server** is a service in compose, its tools written in `assistant.exs`, and `sends: true` if it reaches outside.
- **Waiting:** an option for `mcp-searxng` that leaves out menus, offered to it as a pull request. When it is in a release,
  move the pin and add `"mainContent" => true` to what `web_fetch` always sends.
- **For the coder, next to try:** a code graph over MCP inside its container, so that it can ask what calls what instead of
  searching text: `codebase-memory-mcp` first, `CodeGraph` as its rival (the plan's table), kept only if jobs take fewer
  tokens or less time, and once it is checked on Elixir.

### The desktop (S-329, 2026-12-20)

Branch `desktop` in Substrate, on top of `mcp-client`; no other repository changes.

- **What it is:** a service `desktop`: Viewspace's page behind stock Caddy (60 MB), at `DESKTOP_PORT`. Its windows are the chat
  and Cognee's own page, opened at the graph. Its three files are in `deploy/desktop/`; `start.sh` makes the rest at each start.
- **One sign-in** (`owner`, `VIEWSPACE_APP_PASSWORD`) for both windows. Cognee takes a key in a header of its own, so
  `apps.caddy` serves its page and its API on one address and puts the key there.
- **Checked live** in a headless browser on scratch data, with Morphogen in its container and on the host: a question answered
  in the chat window, the graph of a made-up text beside it, both windows back after a reload, nothing fetched from outside this
  machine, and 401 or Cognee's sign-in page without the desktop's.
- **Another window** is a line in `apps.caddy`, an entry in `start.sh`'s `apps.json` and its credential there.
- **Not done:** other maps, for G6, which has many layouts; we build no graph view where a part has one. The conversation is
  still lost when the chat window's program restarts.

### The backup (S-330, 2026-12-20)

`scripts/backup.sh FOLDER` writes one dated, encrypted file with Cognee's data, the ledgers and `.env`, reads it back, and
`--restore` puts it back. Checked live on scratch data: after a restore from that file alone, the stack started and Cognee
still had its graph. **Open, for Pete:** where the copies go, the passphrase, and whether it runs by itself (it needs the
stack down for some seconds, and `BACKUP_PASSPHRASE_FILE`). No copy of the real data has been made yet.

### The stripped-down assistant (S-331, 2026-12-20)

- Branches `main-agent` in Cascode, Morphogen, Viewspace and Substrate, with S-332 below. Merge Cascode, then Morphogen (it
  pins Cascode's commit), then Viewspace, then Substrate, none of them squashed.
- **Three ways to run a sub-agent:** outside (the `coder`, over ACP), with a prompt of its own (the `researcher`, which must
  not see the conversation), and in place (`in_place: true`, the `reader`): the sub-agent's prompt and tools are appended to the
  conversation and cut off again when it has reported. The server then reads only the report, about 150 tokens. An in-place
  one must have the parent's model, thinking setting and tool list, or the server reads everything again (10.9 s for 3,400
  tokens), so its tools are named in its text and called through `use_tool`.
- **What went wrong on the way, and is fixed:** the reader counted through the ledger entry by entry (the tool is gone from
  it); the assistant sent the same search three times (the prompt says not to); and with only questions and answers as history
  it stopped delegating and invented an answer. Ask it something it must look up after any change to the prompt or history.
- **Still weak:** the reader reads whole pages of long files where a search would do, so a question about the plan took
  173 s; its first call is sometimes the assistant's tool, which costs about a second.

### The conversation in one place, and its pages (S-332, 2026-12-20)

- **Cascode** has `Cascode.Session`, one conversation as a process: turns, steps, the reply as it is written, interrupting,
  approvals, ratings, and the same conversation back after a restart, all read from the ledger. The ledger is a process too,
  one writer for each file. `web/` (`cascode_web`) is its page (Chat, one run as a tree, Decisions) with a small JSON API for
  the terminal; it mounts in any Phoenix app or runs alone.
- **Morphogen** runs a session as a cell (`Morphogen.Cell.Session`) and whatever goes beside it (`children:`). Its own
  messages, feed and HTTP endpoint are gone.
- **Viewspace** is the desktop again; the Elixir app was only the chat window, so it is gone too (its history has it).
- **Substrate** has one service and one secret fewer: `ASSISTANT_PORT` serves the page and the API, with `DESKTOP_PASSWORD`.
- **Checked live** on scratch data, with Morphogen on the host and in its image: the pages in a browser, an approval, Good, a
  restart that kept the conversation, stopping, the terminal, and the desktop's sign-in in front.
- **Still weak:** the assistant gives some plain requests to a sub-agent ("say hello in three words"), and the reader then
  tries to hand them on again, a few seconds each time. With one line more in the prompt, 10 of 12 such messages were answered
  by itself, against 8 of 12 before: too few to be sure. All 4 look-ups were handed over both times.
- **Sorting first is gone**, with `ASSISTANT_TRIAGE` and `/class`: looking back, next, takes its place.

### A longer prompt (S-333, 2026-12-20)

- The assistant's prompt is `deploy/assistant/prompt.md`, for Pete to edit; `scripts/up.sh` starts the assistant again when it
  has changed. It now says what each part is and how Pete likes his answers. Reading 1,000 tokens costs the model server about
  6 seconds, once; after that they are in its cache.
- **More words did not make it choose better.** It still hands about 1 plain request in 12 to a sub-agent, with the old prompt
  and the new, and sometimes says its reasoning aloud first. What is left to try is not words: letting it think briefly,
  or a check in the loop. Look-ups take 1 to 4 minutes, about 20 steps each; a better search tool for the reader would do most there.

### Next: looking back, instead of sorting first (Pete, 2026-12-20; not built)

- Pete: "maybe we should be using the decision model rather than asking the LLM... and that's something which could happen
  after-output, like the LLM is asked "how was that last turn" and it can consider the decision model or anything else
  prompted ... good for training classifiers"; and "leading up to a faster system 1, the system 2 model might be prompted in a
  continuous loop to oversee recent decisions since its last loop, able to reason and correct or make manual adjustments".
- **One mechanism for both:** when the assistant is idle, a run in place on the end of the conversation looks at the
  decisions since the last look (one turn is the smallest case), with what the decision model said about each, and is cut
  off again. A new message interrupts it. It costs the person no time, and the server little.
- **The decision model answers in the shadow first:** it is asked each message's class, its answer and confidence go to the
  ledger, and nothing acts on it. The look back gives the 35B's label for the same message. Where they agree and how sure it
  was is the calibration; when it is good enough the decision model may sort before the answer, in well under a second.
- **The limits:** the 35B's word is a label with its source (`system2`), below a person's, which always wins; it can correct
  a class or a note, but its opinion of its own answer is never a score (Good, Bad and tests are). It writes to the ledger and
  teaches a tier only through `Cascode.teach/4`, so every correction can be found and undone.

### After that

1. **Step 9**, the judge. Its hidden cases (`morphogen-judge`, a word-count demo) are to be reworked with it, so the
   expired token is not worth renewing first.

Later, as Pete wants them: **privacy as a setting** (S-324), by how far each machine and service is trusted; **voice** in the
same web page, over a channel; **the web page as an environment an agent can act in**; **the system prompt tuned by
Morphogen**; **Runic**, tried when a feature needs it; the second set of routing cases
(`cases/triage/scenarios-v2-proposed.json`), written for the old manager, to be revised before Pete reviews it.

### Options to test (Pete, 2026-12-18)

"After we get everything working there's a couple optimization/options spaces I wanted to play around with, run some
tests... Open code vs Qwencode, and either way, system prompts for what we are trying to accomplish." Both are options
of the tier (`:backend`, `:prompt`). The first is done (above); the prompts are for Morphogen to tune. Two things the live runs showed:

- A tool from `find_tools` is loaded for one turn, as the plan says, so using it twice cost two more turns. Keeping it
  for the rest of the run would cost the prompt cache nothing.
- The model spent its last two turns looking for a tool to file its answer with: the prompt should say the answer is
  recorded for it.

- **The language each actor is written in** (Pete, 2026-12-19: "if we can isolate development per-actor and choose a
  language, Erlang might be the go-to"; "OTP really is our base, then we choose a BEAM language"). So the base is OTP,
  and the language is a choice per actor. The lead is Longtail-SWE (arXiv 2611.10304, table 2): all nine models do
  better on its Erlang tasks than on its Elixir ones (Opus 5.5 100 and 75, Qwen 3.8 27B 58 and 30). It does not show
  that Erlang is the easier language to write: the tasks are different ones, 12 from 7 repositories against 23 from 13,
  and the Elixir ones are harder (16 of 23 rated hard and none easy; Erlang 6 of 12 and 2). The authors say the
  differences "reflect these tasks ... rather than inherent language difficulty". The test: the same cells, with the
  same contract and the same tests, written in both by the same model, the local Qwen first. Mixing needs nothing new:
  both compile to the BEAM, `mix` builds `src/*.erl`, and a cell only has to meet Morphogen's behaviour and messages.
  What works stays in Elixir; the choice is for new actors, above all those Morphogen's builder writes (step 11).
- **A benchmark of our own: the same problems in Erlang and Elixir** (Pete, 2026-12-19: "we could contribute to the field
  by authoring our own head-to-head benchmark between the two"; "maybe something Morphogen can do is build novel
  benchmarks"; "leave Gleam out of the tests then and measure cleanly between Erlang & Elixir, see if we can get the same
  problems expressed"). It is the test above, made to be published; a web search on 2026-12-19 found no such comparison.
  One contract and one hidden test suite per task, which calls the compiled module on the BEAM, so the same tests judge
  both; several runs per task and language, compared task by task. Start small, with the cells Morphogen needs anyway.
  For Morphogen it is the judge's own work (contracts, held-out tests, repeated runs), so it waits for step 9.
- **A coding harness in a container of its own** (Pete, 2026-12-19: "spin up any harness in another container (via A2A?)"), for
  those with tools of their own (Claude Code, Qwen Code), as coding workers. The contract there is ACP, which Cascode
  speaks over stdio; its remote transport is still a draft. A2A suits whole agents that keep their own model, tools and
  caps, so Cascode could not count or limit their steps.
- **How a cell's parts connect** (Pete, 2026-12-19: "think about the idea of what Cascode and Morphogen are meant to do/be"):
  Runic against plain Elixir, when a feature needs it. That test, the promotion rules, the judge's red and blue team, other machines
  and the research agent are in [research/growing-cells-2026-12-19.md](research/growing-cells-2026-12-19.md).

## Open technical questions (from the plan)

- Who sets the first KPI targets (the plan: Pete sets top goals and hard limits; a KPI-writing agent waits until after the MVP)?
- Claude Code through ACP needs an adapter whose licence and state are unchecked (after the MVP).
- Voyager's MCP as the mapper's view of the BEAM: licence, and whether read-only process state is fine for an agent to see.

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
| Morphogen #146 (`claude/project-thread-sqj3aa`) | the keeper plan's phases (`docs/keeper-plan.md`) | adapt: folds into build steps 6, 7, 9 and 11 |
| Viewspace #7 (`claude/live-state-plan`) | the NATS live-state package plan | closed; at the tag `archive/nats-live-state`. Phoenix instead (S-324) |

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
