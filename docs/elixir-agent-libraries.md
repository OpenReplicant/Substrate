# Elixir libraries and Qwen Code for the agent harness and Cascode (draft, 2026-12-18)

The owner asked whether Substrate's agent harness, and Cascode, would be better organised on Elixir libraries,
naming Jido, and Alloy combined with Runic; and then whether Qwen Code, wrapped, could be a drop-in System 2 or agent
wherever Substrate does not need to own the whole loop. This note compares them for those two jobs and says what moving would cost.
Nothing was installed or run: every fact below was read on 2026-12-18 from each project's README or changelog on GitHub
and its Hex record, and "not measured" means just that. The options are also in
[`morphogen/elixir-agent.catalog.yaml`](../morphogen/elixir-agent.catalog.yaml), in Morphogen's catalog format.

The keeper's orchestrator, which is where Elixir is already decided (S-308 e), is planned in Morphogen
(`docs/keeper-plan.md`, with its map and catalog in `keeper/` on Morphogen #145). That catalog already judged Jido a
poor fit for the orchestrator.

## The picks

- **Substrate's manager stays on OpenCode** (S-311). When the orchestrator runs it, one actor per conversation drives
  OpenCode over the Agent Client Protocol (ACP), which OpenCode speaks (`opencode acp`). That needs an ACP client in
  Elixir, not an agent framework.
- **If an agent loop is written in Elixir, use Alloy**, with `alloy_agent` for the supervised process. The likeliest
  first use is a small one, such as the keeper's watcher calling a model directly (plan question 12), not the
  manager.
- **Not Runic yet.** It is an alpha. The keeper's deploy steps with undo use Reactor (1.0, MIT), which #145 picked.
- **Not Jido.** It brings its own memory, message routing and reasoning strategies, which are graphboard's, still
  open (S-308) and Cascode's here, and its current line (3.0) is a beta.
- **Cascode stays Python.** The keeper runs it behind a port, which already makes it an actor.
- **Qwen Code is the harness to try where Substrate does not need to own the loop**, above all with Qwen models: as
  Cascode's System 2, as a helper agent, and on the talker cases beside OpenCode as the manager. It runs as one
  supervised process over ACP or one-shot JSON, wrapped by a small adapter (below). It is a whole harness, not a
  library, so it sits beside the Elixir options rather than competing with them: Alloy is for a loop we own, Qwen Code
  for one we borrow.

## What each one is

| | Jido | Alloy | Runic |
|---|---|---|---|
| What it says it is | "A durable actor and agent framework for Elixir" (Hex) | "Minimal, OTP-native agent loop for Elixir" | "Powerful workflow graph composition and runtime for Elixir" (Hex): dataflow graphs of steps, rules, joins, state machines, accumulators, sagas and process managers |
| Version | 2.4.0 stable; 3.0.0-beta.3 on 2026-11-19, which merges `jido`, `jido_action`, `jido_signal` and `jido_ai` into one application | 0.16.0, 2026-11-27; first release 2026-02-26 | 0.1.0-alpha.14, 2026-12-12; first release 2026-03-14 |
| Stability | v3 README: "APIs can change during the beta period"; v2 is kept up for one year after 3.0.0 stable | 26 releases since February 2026 | its changelog: "Runic is currently an alpha release; breaking changes and required upgrade steps are called out explicitly" |
| Licence | Apache-2.0 | MIT | Apache-2.0 |
| Downloads (Hex, recent / all) | 175,811 / 339,979 | 10,024 / 275,990 | 20,885 / 29,230 |
| Local models | through `req_llm` (Apache-2.0, 1.33.0), the same team's provider library | `Alloy.Provider.OpenAICompat` for any OpenAI-compatible API, so the gateway and llama.cpp | n/a |
| MCP | `jido_mcp` 2.0.0 is marked deprecated on Hex | none in core, on purpose; a recipe wraps an MCP server as one tool with `anubis_mcp` (LGPL-3.0) | n/a |
| Runtime | AgentServer processes, signals and directives; v3 requires `runic`, `req_llm`, `spark` and `zoi`, and can use `bedrock` and Ecto | the loop is a function; `alloy_agent` is a GenServer with session state, backpressure and Phoenix PubSub (on GitHub; I found no Hex release) | `Runic.Runner`: a supervision tree for workflows with checkpoints in ETS or Mnesia |

One fact changes the question. Jido 3's README lists among its main work: "compile Actions and Flows to Runic
workflows". So "Jido, or Alloy on Runic" is really "Jido's whole stack on Runic, or a loop on Runic that we assemble".
Both rest on the same alpha engine, and Jido 3 pins it (`runic ~> 0.1.0-alpha.13`).

## Fit with Substrate's rules

Substrate's parts meet through files, commands and HTTP, and each job has one home: memory is graphboard's (Cognee),
decisions and skills are Cascode's, verdicts are Morphogen's (README; S-239, S-246, S-308).

**Jido** is a whole agent system. Taking it would mean either using a small part of it or keeping two of several
things: its memory package beside graphboard, its signal routing beside a choice S-308 leaves open on purpose, its
reasoning strategies beside Cascode's cascade. Its v3 API is still moving. It has the largest ecosystem of the three
(chat adapters such as Slack, browser actions, an Ash integration), which matters only if Substrate wanted those.

**Alloy** owns the loop and says what it leaves to the application: "Sessions, persistence, scheduling, hosted queues,
dashboards, and UI stay in your application layer." That matches Substrate's split, and its 4 runtime dependencies
and roughly 21,000 lines make it readable end to end. Against it: it is young, one organisation maintains it, and MCP
needs the recipe.

**Runic** fits workflows with dependencies, rules and saved progress. Two places could use it later: Cascode's cascade
(tiers as rules with conditions, the ledger as an accumulator) and the keeper's deploy steps. Reactor already covers
the deploy steps at 1.0, so Runic earns a place only when something needs its rules or state machines and it has left
alpha.

## Qwen Code as a drop-in harness

Read on 2026-12-18 from its README, LICENSE and docs (headless mode, settings, subagents, hooks, the daemon) on GitHub
and its npm record. Nothing was run.

**What it is.** `@qwen-code/qwen-code` 0.30.6 (npm, 2026-12-17), Apache-2.0 (its LICENSE file; the npm record names
none), Node 22 or later. It began as a fork of Gemini CLI 0.8.2 and has been developed on its own since its 0.1. It
speaks the OpenAI, Anthropic, Gemini and Qwen APIs, so it runs on the gateway's OpenAI-compatible endpoint. It moves
fast: 776 published versions, so the pin must be exact.

**How it can be driven.**
- One-shot: `qwen -p "..." --output-format json` or `stream-json` (one JSON object per line, a final `result` with a
  `terminal_reason`), `--system-prompt` to replace its built-in prompt, and budgets per run: `--max-session-turns`,
  `--max-tool-calls`, `--max-wall-time`.
- A conversation over stdio: `qwen --acp` (stable; it replaced `--experimental-acp`), or `--input-format stream-json`,
  which its docs call "under construction".
- SDKs in TypeScript, Python and Java. The Python one would let Cascode call it without a shell.
- A daemon, `qwen serve` (experimental). Its docs say the loopback listener has no authentication by default and that
  "any local process that can reach the port can use the full operator API, including executing code as the daemon
  user". Substrate took the same kind of port away from the agent's terminal (S-301), so the wrapper uses stdio, not
  the daemon.

**What the wrapper has to cover.** Each item is a setting Qwen Code documents, written by whatever launches it, as
`start.sh` writes OpenCode's settings today:

| Integration point | How |
|---|---|
| The model and its count | its OpenAI provider pointed at the gateway, with the caller's own gateway key |
| The prompt | `--system-prompt` with Substrate's or Cascode's text. Context files such as `QWEN.md` are still appended after it, so the wrapper runs it in a folder that has none, as Cascode does for Claude Code (empty config and working folders) |
| Memory stays graphboard's | `memory.enableManagedAutoMemory` and `memory.enableManagedAutoDream` are on by default and run background model calls: set both off. `memory.enableAutoSkill` is off by default and stays off, since a harness writing its own skills would grade its own output |
| The judge's tools denied | `permissions.deny` blocks calls and removes built-in tools; for MCP tools a deny rule blocks the call but leaves the tool listed, so Morphogen's verdict tools also go in that server's `excludeTools` (S-300's list). graphboard's `agent-servers.json` translation (graphboard #19) would gain a Qwen Code writer beside OpenCode's and Claude Code's |
| Step limits | the three budget flags per run; `maxTurns` on each subagent |
| Hooks | project hooks never load in `-p` or `--acp` until someone approves them interactively, so a repository cannot slip one in; the wrapper sets only its own |
| Cascode | a third System 2 backend beside `claude_code.py` and `client.py`: the handoff packet in, the `step` or `stop` answer out as JSON, validated exactly as now; Cascode's change, by pull request |
| The judge gate | unchanged: its changes land on `agent/` branches and only the CI judge's verdict lets one in |
| The keeper | one OS process under MuonTrap per agent, its stdio (ACP) as the actor's mailbox, its budget flags as limits the keeper can read |

**Against OpenCode as the manager.** It may win on Qwen models (it is built for them), on per-run budgets, and on
background subagents with turn caps; its Python SDK suits Cascode. It may lose on prompt size (not measured; OpenCode's
first turn was 18,047 tokens, S-294), on how much is on by default that Substrate has to turn off (memory, teams,
channels, the daemon), and on the work already done: Substrate's isolation and tests are written for OpenCode, which
also won the owner's trial (S-277). The talker cases (S-311) settle it; they run on either harness.

**Against the Elixir options.** Different jobs. Jido and Alloy would put the loop inside the BEAM and make it ours to
maintain; Qwen Code keeps the loop outside, maintained upstream, and the orchestrator supervises it as an OS process.
Where Substrate does not need to own the loop, borrowing it costs less.

**To measure first.** The first turn's prompt size on Qwen 4 with Substrate's MCP servers; the talker cases beside
OpenCode; and, as Cascode's System 2, the share of handoff answers that validate, beside Claude Code's.

## What moving would cost

**The manager harness to an Elixir loop.** OpenCode gives Substrate today: a manager agent with its own prompt, helpers
with permissions and step caps (S-311), deny lists the isolation work relies on (S-300), a terminal the owner uses
(S-301), a plugin that adds context to each message, MCP clients, and a trial result (S-277). An Elixir manager would
rebuild each, redo the isolation tests, and lose that trial. What it would give is the conversation as a supervised
actor in the same VM as the orchestrator, and ACP gives that without a rewrite. Staying put is the right call now.

**Cascode to Elixir.** About 11,300 lines of Python and 395 tests, the paper's results and their `REPRODUCE.md` rows,
environments that exist only in Python (BabyAI's MiniGrid, stable-retro, tau2-bench), the calibration fit graphboard
imports, and the System 2 backend on the Claude Agent SDK. The decider is a llama-server over HTTP either way. What it
would give is Cascode's loop in the keeper's VM; running it as an OS process behind MuonTrap already gives the keeper
start, stop, restart and limits on it. Staying put is the right call. If Cascode's runtime (not its research) later
needs many long-lived skill actors with tight latency, the runtime half could become an Elixir library on Runic with the
research left in Python; that would be measured first, not assumed.

## When to look again

- The talker cases (S-311) show that OpenCode, Pi and Qwen Code all fail as the manager: build the manager on Alloy and
  `alloy_agent` inside the orchestrator.
- Driving OpenCode over ACP turns out fragile in the orchestrator.
- Runic reaches a stable release and the keeper or Cascode needs rules or state machines Reactor does not have.
- Jido 3.0 is stable and Substrate wants what only its ecosystem has.

## Open questions for the owner

- Whether to run the Qwen Code trial now: the talker cases beside OpenCode, and a Cascode System 2 backend for it on a
  branch of Cascode.

- Which ACP client the orchestrator uses: `ex_mcp` (MIT, MCP and ACP in one), `acpex` (Apache-2.0, 0.1.1) or a small
  one of our own over stdio. None was tried.
- Whether the keeper's watcher calls a model itself (then Alloy is the first Elixir loop) or runs a harness (then it is
  another ACP actor).
- Whether `anubis_mcp`'s LGPL-3.0 licence is acceptable if an Elixir part ever needs an MCP client; `ex_mcp` (MIT) is
  the alternative.
