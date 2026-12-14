# A manager agent for Substrate: prior art

Dec 11, 2026 · @Pete

> Research, not a decision. Copied on 2026-12-11 from a Claude Doc (https://claude.ai/artifact/GdovjyoGLudxJCSrwwrgfS). The owner's Dec 10 answers below are answers to a proposal; none is recorded in `DECISIONS.md`.

Substrate should have its own manager agent, above Morphogen, not instead of it. The prior art calls this hierarchical control: a slow loop over the whole stack above fast loops over each part.

- **Two MAPE-K levels.** Morphogen stays MAPE-K over one cell. A stack manager in Substrate is the upper loop: what to work on, which agent needs a swap, what waits on Pete. This reconciles the Dec 7 and Dec 8 decisions.
- **Every framework converges on the same manager.** A ledger outside its context, workers handed briefs and returning references, no work tools of its own, and a separate reviewer. Substrate already wrote this down in `docs/manager-principles.md` (from closed PR #34).
- **Plain Claude Code first, Cascode for its triage.** Claude Code's agent view and Agent SDK already supply workers and hosting. Cascode earns a place where the manager's routing recurs; 43 labelled scenarios already exist for it.
- **Compose fits.** Claude Code runs well in a container with `ANTHROPIC_BASE_URL` pointed at Bifrost, which replaces `graphboard.yaml`. A judge container with its own user gives the separation the open review item asks for.

## The owner's answers to this proposal (Dec 10)

Pete answered the open questions at the end of this doc on Dec 10. Where they differ from the recommendation further down, these win. They are answers to a proposal, not entries in `DECISIONS.md`.

1. **The manager is the front door.** Pete talks to the manager. graphboard becomes skills and tools the manager loads, with no separate graphboard agent.
2. **The manager lives in Substrate.** Manager and awareness are separate from Morphogen's improve-and-judge role.
3. **Start smaller.** Borrow PR #34's principles as needed rather than reviving its whole design.
4. **System 2 uses the smartest model available.** Opus or the best free NIM model, always through Bifrost. The manager plans over large contexts and corrects errors, and delegates or distills down, for example farming programming jobs out to medium-size models.
5. **Workers in containers is an option, not decided.** It could become a setting.
6. **Podman first,** with a compose file that stays Docker-compatible, so either one can run it.
7. **The dogfood moves to the manager, and the manager has every skill and tool it needs.** This replaces the recommendation below that it have no work tools of its own.
8. **State files first.** Add DBOS or Prefect later, when needed.

Pete's worker concept (Dec 10) has its own doc: [Workers: routing roles to anything that can do them](workers.md).

## Where the four repos stand today

Nothing in the stack manages the stack: Morphogen manages one cell at a time, and graphboard's agent is a single Claude Code session with skills. The manager idea has been designed twice and parked both times.

| Where | What it says or does | Date |
| --- | --- | --- |
| Cascode `s1-specs/architecture.md` §10 | "Substrate is MAPE-K over any software-controlled system": environments nest, an agent is an actor in one and an environment to the level above, the manager is an actor in the top environment. Recommends the manager be "a Claude Code agent, not another instance of the harness", using `cascode mcp` as a tool for its recurring decisions. | 2026-12-07 |
| Cascode §10, "Corrected", and `plan.md` | "The manager is Morphogen, not a new agent": Morphogen's Improver is MAPE-K over a cell. Substrate "is not a separate manager agent". Left open: whether the manager is Substrate's own process or the session `start.sh` launches. | 2026-12-08 |
| Morphogen `BRIEF.md` | Three roles, each its own Unix user: Improver (a MAPE-K loop), Adversary, Judge (deterministic, no model). The Improver's live monitoring and the Adversary are not built yet. | current |
| Substrate `scripts/start.sh` | The agent you talk to is `graphboard.py agent`: plain Claude Code launched with `--strict-mcp-config`, a memory board, a board of its own code, a worktree, the cascode and morphogen MCP servers and four plugins. Its model comes from `ROOT/graphboard.yaml`, which `start.sh` writes to point Claude Code at Bifrost's `/anthropic` endpoint with NIM models. That file is why the agent "depends on graphboard.yaml for Bifrost". | 2026-12-10 |
| Substrate `deploy/compose.yaml` | Containers for the gateway (Bifrost), the decider (llama.cpp), the cascode service and the desktop (Caddy). The agent itself, graphboard and Morphogen run on the host from their checkouts (CLAUDE.md rule 4). | current |
| Substrate `docs/manager-principles.md` and `scripts/trials/manager/` | Salvaged from closed PR #34 (S-223, 2026-11-27): the manager as "a router with a ledger" with no work tools, workers as background sessions in worktrees, a supervisor service outside the manager's reach, Morphogen as the judge of "done". A labelled routing trial: Haiku routed 81.4% of 43 scenarios right; a GEPA-tuned prompt was refused by Morphogen's judge. | 2026-11-27, salvaged 2026-12-10 |

So the question Pete raised is real and already half-answered in the repos: the Dec 7 design put a manager at the top, the Dec 8 correction moved the MAPE-K loop into Morphogen per cell, and the PR #34 principles describe a manager for work across projects that never landed.

## Pattern 1: MAPE-K with LLMs in the loop

The self-adaptive systems field now puts LLMs inside the loop's Analyse and Plan steps, and keeps a fast deterministic path and a verifier beside them. That is the shape Cascode and Morphogen already have.

| Work | What it does | Maps onto |
| --- | --- | --- |
| [Li, Zhang, Li, Weyns, Jin, Tei: Generative AI for Self-Adaptive Systems](https://arxiv.org/pdf/2512.04680) | Survey placing LLMs in each MAPE-K step: log structuring and anomaly detection (Monitor), planners and requirement translation (Analyse, Plan), knowledge-graph and world-model building (Knowledge), plus preference capture and explanation for the human on the loop. | graphboard as Knowledge; Morphogen's Improver as Analyse and Plan. |
| [POLARIS](https://arxiv.org/html/2512.04702v2) (Pandey, Gupta, Singhal, Vaidhyanathan) | Three layers: adaptive control (monitor, safe execution), reasoning (LLM reasoner, a Verifier, a Fast Controller of fixed rules), meta-learning (updates prompts and thresholds from stored experience). Beat baselines on SWIM and SWITCH. | Close to Cascode (fast controller, LLM on escalation) plus Morphogen (verifier, meta-learning over prompts and thresholds). |
| [Nascimento, Alencar, Cowan: Self-Adaptive LLM-Based Multiagent Systems](https://arxiv.org/html/2307.06187v1) | GPT-4 placed inside each agent's own MAPE-K loop. | Already in Cascode's `prior-art.md`. |

What it does well: it names the loop's parts and where a model helps. Where it falls short for Substrate: none of these judges a change on cases the changer never saw, and the routing from rules to model is hand-written, which is Cascode's own gap statement.

## Pattern 2: several MAPE-K loops, nested or side by side

The classic answer to "who manages the managers" is hierarchical control: loops at different time scales, the upper one setting goals for the ones below. That fits Substrate exactly: a stack-level loop above Morphogen's per-cell loops.

| Pattern ([Weyns et al. 2012](https://www.ics.uci.edu/~seal/publications/2012aSefSAS.pdf)) | Structure | Trade-off |
| --- | --- | --- |
| Hierarchical control | Layered loops at different time scales; higher layers guide lower ones | Separates concerns; goals are hard to split across layers |
| Master/slave | One central Analyse and Plan; local Monitor and Execute | Good global plans; a bottleneck and single point of failure |
| Regional planning | A planner per region, coordinating across regions | Respects ownership; more coordination |
| Information sharing | Only monitors share data; each loop decides alone | Loosest coupling; local decisions can fight |
| Coordinated control | Every step coordinates with peers, no authority | No single point of failure; consensus costs |

The LLM version exists too. [Zhang et al., "The Vision of Autonomic Computing: Can LLMs Make It a Reality?"](https://arxiv.org/html/2407.14402v1) (Nanjing University and Microsoft) gives each microservice a low-level agent and puts a group manager above them that splits cross-service goals, over a message queue. On Sock Shop it reached their level 3: 74% of detection tasks, 50% of root-cause analysis, 25% of mitigation.

How it maps: Morphogen's Improver is a lower loop over one cell, run often. A stack manager would be the upper loop, run rarely: which cell to work on next, which agent needs a component swap, when to ask Pete. That is the split Cascode §10 already draws between learned policy (the agent's own, continuous) and component swaps (the manager's, rare, judged).

## Pattern 3: supervisor, orchestrator and manager agents

Every major framework has a manager pattern, and the lessons agree: the manager keeps state in a ledger outside its context, hands work out by reference, and must be unable to do the work itself.

| Source | What it does well | What goes wrong | Maps onto |
| --- | --- | --- | --- |
| [LangGraph supervisor](https://docs.langchain.com/oss/python/agent-supervisor) | One handoff tool per worker; workers always return to the supervisor; a variant sends each worker only a task written by the supervisor. | Supervisor sees every message, so context grows. | A manager with one tool per Substrate part. |
| [OpenAI Agents SDK](https://openai.github.io/openai-agents-python/multi_agent/) | Two patterns: "agents as tools" (the manager keeps control and owns the answer) and handoffs (a specialist takes over). Also says orchestration in code is more predictable in speed, cost and performance. | LLM-led flow "depends heavily on good prompts, monitoring, and evaluation". | Agents as tools for the manager; code for the fixed parts (start, stop, judge). |
| [Magentic-One](https://arxiv.org/html/2411.04468v1) (Microsoft) | An Orchestrator with a task ledger (facts, guesses, plan) and a progress ledger checked every step; a stall counter (threshold 2) sends it back to replan. | Dozens of LLM calls per task, "tens of minutes per task". | The portfolio in PR #34 is a task ledger; the supervisor's stall check is the progress ledger. |
| [CrewAI hierarchical process](https://towardsdatascience.com/why-crewais-manager-worker-architecture-fails-and-how-to-fix-it/) (Sarkar, 2025) | A built-in manager LLM. | The built-in manager ran every task in sequence and the last answer won; fixed with an explicit custom manager. | A warning: a framework's manager is not a design. |
| [Anthropic's multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system) (June 2025) | Lead saves its plan to memory; subagents write to the filesystem and pass "lightweight references". Beat single-agent Opus 4 by 90.2% on their research eval. | About 15x the tokens of chat; early versions spawned "50 subagents for simple queries". | References, not transcripts, between manager and workers. |
| [Cognition, "Multi-agents: what's working"](https://cognition.com/blog/multi-agents-working) (April 2026) | Works: read-only subagents, a clean-context reviewer of the diff, manager-child delegation in Devin. | Fails: parallel writers, swarms, weak models not knowing when to escalate, children not reporting discoveries. | One writer per repo; Morphogen as the clean-context reviewer. |
| [Kim et al., "Towards a Science of Scaling Agent Systems"](https://arxiv.org/abs/2512.08296) | 260 configurations: from +80.8% on decomposable tasks to -70.0% on sequential planning; centralised verification limits error spread. | Gains shrink when a single agent is already strong. | Substrate's work splits by repo, the favourable case. |

The repeated finding, which PR #34's principles already state: take the work tools away from the manager, because an instruction not to work does not hold (Claude Code's own docs say the lead "sometimes starts implementing tasks itself").

## Pattern 4: Claude Code as manager, and coding-agent orchestrators

Claude Code now ships most of a manager's plumbing: background sessions with a supervisor, a JSON listing of their states, teams with a shared task list, and an SDK for hosting sessions in containers. Plain Claude Code is a credible manager; the missing parts are the ledger, the gates and the judge.

| Source | What it gives | Limits | Maps onto |
| --- | --- | --- | --- |
| [Agent view](https://code.claude.com/docs/en/agent-view) (research preview) | `claude --bg` starts background sessions run by a supervisor process; `claude agents --json` lists them as Working, Needs input, Idle, Completed, Failed, Stopped; `attach`, `logs`, `stop`, `respawn`. | Research preview; one machine. | The workers and their states, without writing a supervisor. |
| [Agent teams](https://code.claude.com/docs/en/agent-teams) (experimental) | A lead and teammates with a shared task list (file-locked claims, dependencies) and mailboxes; hooks `TeammateIdle`, `TaskCreated`, `TaskCompleted` can refuse a finish. | No nested teams, no resume of in-process teammates, task status can lag, teammates inherit the lead's permission mode. | Good for parallel research or review inside one repo; not the stack manager. |
| Subagents | Read-only helpers whose results return to the caller. | Die with the session. | The manager's quick lookups. |
| [Agent SDK hosting](https://code.claude.com/docs/en/agent-sdk/hosting) | One session is one `claude` subprocess. Four patterns: ephemeral, long-running, hybrid (with a `SessionStore`), multi-agent container. OTel export; `ANTHROPIC_BASE_URL` to route calls through a proxy that holds the key. Rough sizing: 1 GiB RAM, 5 GiB disk, 1 CPU per agent. | No session timeout; memory grows with session length. | How a manager container would run, with Bifrost as the proxy that holds keys. |
| [Gas Town](https://dark-factory-kb.pages.dev/steve-yegge-hierarchy.html) (Yegge, Jan 2026) | A long-lived Mayor that talks to the person, persistent Crew, ephemeral Polecats per work item (Beads), a Witness as quality gate, a Deacon daemon that kills a stuck worker and requeues its item. Borrows Erlang supervisor trees ([Klabnik](https://steveklabnik.com/writing/how-to-think-about-gas-town/)). | "Aggressively not rigorous"; agents merge to trunk. | Same roles as PR #34: manager, workers, supervisor, judge. |
| [Open-source orchestrators](https://www.augmentcode.com/tools/open-source-agent-orchestrators) | Vibe Kanban (Apache-2.0), Claude Squad (AGPL-3.0), Bernstein (planner, deterministic scheduler, a Janitor that verifies before merge), Baton and Code Conductor (agents claim GitHub issues). All use one git worktree per task. | Mostly UIs for a person running agents, not a manager agent. | Worktree per worker, issues as the ledger. |
| [OpenHands agent server](https://docs.openhands.dev/sdk/guides/agent-server/overview) | The same SDK runs locally or in a Docker sandbox; HTTP and WebSocket event stream; one image. | No compose recipe in the docs. | A worker runtime option if a worker must run sandboxed. |

What this means for "plain Claude Code or a Cascode environment": plain Claude Code can be the manager today, with agent view as its worker supervisor. Cascode adds value only where the manager's decisions recur (Pattern 5).

## Pattern 5: dual-process agents that cut expensive calls

The dual-process literature supports a cheap learned path with escalation, which is Cascode. It says little about a manager, because a manager's decisions are rare and varied; only its routing recurs enough to compile.

| Work | What it does | Maps onto |
| --- | --- | --- |
| [SOFAI](https://www.arxiv.org/pdf/2110.01834) (Ganapini, Campbell, Rossi and others) | System 1 solvers answer from experience; a metacognitive module keeps System 1's answer when its confidence beats the expected reward, and calls System 2 only when the expected gain exceeds the cost. A model updater retrains System 1, so problems move from System 2 to System 1 over time. | Cascode's gate and its compiling skills. Already in Cascode's `prior-art.md`. |
| [Talker-Reasoner](https://arxiv.org/abs/2410.08328) (Christakopoulou, Mourad, Matarić; Google DeepMind, 2024) | A fast Talker holds the conversation; a slow Reasoner plans, calls tools and updates the agent's beliefs. | A manager that answers Pete at once while slow work runs elsewhere: the PR #34 goal of a manager that "stays free to answer". |
| [Routers vs cascades](https://web.stanford.edu/~shuhuiq/blog/review-routing-cascades.html) (review) | Routers pick a model before the call (RouteLLM: 3.66x cheaper at 95% of GPT-4 on MT Bench, but fell to random on MMLU); cascades try cheap, check, escalate (FrugalGPT: up to 98% cost cut). The check is the weak point. | Cascode is a cascade with a calibrated gate; Bifrost is where a router would sit. |

For the manager: Substrate already has a labelled workload for its routing, the 43 scenarios in `scripts/trials/manager/` with Haiku at 81.4% as the System 2 baseline. Its README names the next step: routing as a Cascode decision. That is the honest place for "a Cascode environment with Claude Code behind System 2": the manager's triage compiles, its rare judgement stays with Claude Code.

## Pattern 6: running and supervising long-lived agents

Three pieces recur in production agent ops: a durable record of each step so an agent survives a crash, a person's inbox of things that wait on them, and standard traces. Substrate has the trace store (Bifrost's call log) and none of the other two yet.

| Source | What it gives | Maps onto |
| --- | --- | --- |
| [Durable execution for long-horizon agents](https://martinfowler.com/articles/durable-execution-agents.html) (Prakash, Nov 2026) | Record each step's result; replay after a crash; idle waits, signals for approvals, timers. Caveats: retries duplicate actions without idempotency keys, facts go stale during long waits, untrusted text can steer the agent. | Cascode's plan already names Prefect and DBOS as stage engines; the same engine could hold the manager's long waits. |
| [Temporal Agent Harness](https://temporal.io/blog/temporal-agent-harness-durable-agent-infrastructure) (Aug 2026) | Each agent a Temporal workflow; a policy layer pauses a tool call for approval and resumes hours later; an event stream for progress and audit. Wraps OpenAI Agents SDK, Gemini, PydanticAI; not Claude Code. | A heavier option than agent view's supervisor. |
| [LangChain ambient agents and Agent Inbox](https://www.langchain.com/blog/introducing-ambient-agents) (Jan 2025) | Agents driven by event streams that reach a person only to notify, ask a question, or ask for review of a proposed action. | The person's side of the manager: PR #34's "decisions" table. |
| [OpenTelemetry GenAI agent spans](https://raw.githubusercontent.com/open-telemetry/semantic-conventions-genai/main/docs/gen-ai/gen-ai-agent-spans.md) (in development) | `invoke_agent`, `invoke_workflow`, `plan`, `execute_tool`; attributes such as `gen_ai.agent.name` and `gen_ai.conversation.id`. Claude Code and the Agent SDK export OTel. | Morphogen's `otel` observer and the manager's Monitor step read the same spans. |

The salvaged principles add the part these sources skip: a supervisor outside the manager's reach owns worker state, so the manager can be restarted with nothing lost and can never mark its own work done.

## Pattern 7: the whole stack as one compose deployment

Putting the agents themselves in the compose file is well supported, and it also gives the judge the operating-system separation Cascode's Opus review asked for. Today only the gateway, decider, cascode service and desktop are containers; the agent, graphboard and Morphogen run on the host.

| Source | What it shows | Maps onto |
| --- | --- | --- |
| [Docker, "Build and run agentic AI applications"](https://docs.docker.com/guides/agentic-ai/) and [docker/compose-for-agents](https://github.com/docker/compose-for-agents) (Apache-2.0 or MIT) | One compose file holds the agent app, a model (a top-level `models:` element for Docker Model Runner) and an MCP gateway service; demos for LangGraph, CrewAI, ADK, Agno and others; `docker compose up --build`. | The shape Pete wants. `models:` and `docker/mcp-gateway` are Docker-only, and the gateway needs the Docker socket, which Substrate ruled out in S-204; Bifrost and llama.cpp already fill those roles. |
| [Agent SDK hosting](https://code.claude.com/docs/en/agent-sdk/hosting) | Claude Code runs in a container as a subprocess of a small app with an HTTP or WebSocket port; `ANTHROPIC_BASE_URL` points it at a proxy that holds the key; per-agent `CLAUDE_CONFIG_DIR`, `cwd` and `setting_sources=[]` keep agents apart. | A `manager` service and an `agent` service, each with `ANTHROPIC_BASE_URL=http://gateway:8080/anthropic`. That replaces `graphboard.yaml` as the way the agent reaches Bifrost. |
| [Podman Quadlet](https://www.redhat.com/en/blog/multi-container-application-podman-quadlet) (Red Hat) | systemd units (`.container`, `.kube`, `.network`, `.volume`) generated by Podman, rootless under `~/.config/containers/systemd/`. | The long-running form on Pete's machine; `podman compose` for development from the same file. |
| [OpenHands agent server](https://docs.openhands.dev/sdk/guides/agent-server/overview) | An agent server image with an HTTP and WebSocket API. | Shows the agent-as-a-service shape; not needed if the Agent SDK is used. |

The judge as its own container, with its own user and the held-out answers mounted only there, is the enforcement the open item asks for ("by the operating system ... not by deny rules"). Workers that edit code need the repositories as volumes and one worktree each.

## Pattern 8: a voice front end on the manager (added Dec 14)

On Dec 14, Pete asked whether the voice trial could become the manager. The trial ran in the scratchpad, not the repo:
- Parakeet for speech to text, the decider choosing reply or delegate, Gemma 4 26B-A4B on the CPU as the talker, and Kokoro for speech.
- First audio came about 1.8 s after Pete stopped talking. That needed Gemma's cache warmed with partial transcripts and llama.cpp run with `--swa-full`.

Pete's proposal: one mid-level model manages the context on its own loop, delegates every task to the best model behind the gateway within limits, and the speech parts and the decider work inside that context. Every piece of this has been built before. These sources come from search excerpts; the papers were not read in full.

| Source | What it does | Maps onto |
| --- | --- | --- |
| [Talker-Reasoner](https://arxiv.org/abs/2410.08328) (Pattern 5) | The Reasoner writes its conclusions to memory and the Talker reads them; a flag makes the Talker wait when it needs System 2. | Graphboard as that memory: the talker answers only from what hooks put in its context. |
| [SALMONN-duo](https://arxiv.org/pdf/2609.34247) (2026) | A full-duplex front model trained (supervised, then RL with a cost term) to call an async System 2 only when it lacks the knowledge or needs a tool. | The decider's reply/delegate choice, learned by training instead of by calibration. |
| [Asynchronous Tool Usage for Real-Time Agents](https://arxiv.org/html/2410.21620v1) (Salesforce, 2024) | An event-driven state machine: the agent talks while tools run, answers as soon as any result returns, and gives tasks context by forking (a copy) or spawning (a brief). | The manager on its own loop, woken by speech, results and graph changes. Spawning matches "workers get briefs". |
| [Speculative Interaction Agents](https://arxiv.org/pdf/2605.13360) and [speculative tool execution on device](https://arxiv.org/pdf/2610.07641) (2026) | Start tool calls while the person is still speaking; reported 1.3–2.2x speedups. | A later step after partial-transcript prefill. |
| [Gemini Live async function calling](https://docs.cloud.google.com/gemini-enterprise-agent-platform/models/live-api/asynchronous-function-calling) | Tools are non-blocking by default; each result is scheduled `INTERRUPT`, `WHEN_IDLE` or `SILENT`. | The terms for whether a returning result is spoken now, at the next pause, or only added to context. |
| [Pipecat](https://docs.pipecat.ai/pipecat/fundamentals/interruptions) and NVIDIA's [multi-thread voice agent](https://huggingface.co/spaces/nvidia/voice-agent-examples/tree/b38ed38d245fcee001a833e7bdba6603a30afd3b/examples/voice_agent_multi_thread) | Pipecat 1.0 added async function calls (`cancel_on_interruption=False`): the model keeps talking while a call runs. NVIDIA's example puts a LangGraph agent behind a Pipecat pipeline. | The framework for transport, interruptions and turns, in place of a hand-written bridge. |
| [LiveKit preemptive generation](https://docs.livekit.io/agents/logic/turns/tuning.md) | Starts the model, and optionally TTS, on the transcript before the turn is confirmed; an end-of-turn model decides when the person has finished. | The trial's partial-transcript prefill goes a step further: it warms the cache while the person talks. |
| LLM routing: [RouteLLM and others](https://www.research.ibm.com/blog/LLM-routers), [LLMRouterBench](https://arxiv.org/html/2601.07206) | Routers trained on benchmarks pick a model per request (Pattern 5 covers routers against cascades). | Picking the worker model as a decider skill whose options are the gateway's models. |

What the sources do not cover:
- A model router that learns from real outcomes (Pete's labels and real checks), recalibrates (`refit`), and has each change judged by Morphogen on held-out cases.
- New skills grown from delegations that recur.
- The whole loop running locally on one 8 GB Pascal GPU and a CPU.

## Where a manager agent should live

The prior art points to two MAPE-K loops at two levels, not one. Morphogen stays the lower loop over each cell; a stack manager in Substrate is the upper loop over everything, and it is the agent Pete talks to.

1. **Two levels, as in hierarchical control.** Morphogen's Improver, Adversary and Judge run often, on one cell. The manager runs rarely, over the whole stack: which project or cell to work on next, which agent needs a component swap, what waits on Pete. This keeps the Dec 8 correction intact (Morphogen is MAPE-K over a cell) and restores the Dec 7 idea (a manager at the top) without making Morphogen manage the stack.
2. **It lives in Substrate.** Substrate is the composition, so the manager belongs with the compose file, the gateway and the pins. Morphogen stays a part with files-only contracts; graphboard stays the Knowledge (the map) and a worker that maps.
3. **It is plain Claude Code first, with every skill and tool it needs (changed Dec 10; it was "no work tools").** Its tools: read the map and the portfolio, start, message and stop workers, start a Morphogen improve run, ask Pete, report. Its model goes through Bifrost (`ANTHROPIC_BASE_URL`), so any provider works. PR #34's principles already say how to keep it honest.
4. **Cascode comes in at the manager's triage.** Its rare judgements stay with Claude Code as System 2. Its recurring routing (start, message, ask, answer) becomes a Cascode decision once the 43 labelled scenarios run as a Cascode workload; Haiku's 81.4% is the bar to beat.
5. **Workers are ordinary sessions, one writer per repo.** Start with Claude Code's agent view (`claude --bg`, `claude agents --json`) as the supervisor, or a container per worker in the compose stack. graphboard's agent becomes one kind of worker, not the front door.
6. **The judge is its own container and user.** That gives the operating-system separation the open item asks for, and makes "bypass permissions" safe to discuss for workers.

Mapped onto MAPE-K at the stack level: Monitor is the supervisor's events, Bifrost's call log and OTel spans; Analyse is the graphboard map plus each Morphogen project's `status`; Plan is the manager (Claude Code, Cascode for triage); Execute is starting workers and Morphogen runs; Knowledge is graphboard. The judge sits outside both loops.

Proposed shape, not built: a stack manager above Morphogen's per-cell loops.

```mermaid
flowchart TB
  Pete <--> Manager["Manager (Substrate)"]
  Manager -- starts --> Workers
  Manager -- "starts runs" --> Improver["Morphogen Improver"]
  Knowledge["Knowledge: graphboard"] -- reads --> Manager
  Improver -- candidates --> Judge["Morphogen Judge"]
  Workers -- changes --> Judge
  subgraph Gateway["Bifrost gateway: every model call"]
  end
```

The manager starts work and reads the map but never grades; only the judge's verdict marks a change done, and Pete merges.

## Open questions for Pete (seven answered Dec 10, one open)

1. **Is the manager the agent you talk to?** The recommendation makes it the front door and graphboard's agent a worker. *Answered: yes. graphboard becomes skills and tools the manager loads, with no separate agent.*
2. **Substrate or Morphogen?** The recommendation puts the manager in Substrate. *Answered: Substrate. Manager and awareness stay separate from Morphogen's role.*
3. **Revive PR #34's design, or start smaller?** Its portfolio, supervisor and decision inbox were built for the Kernel era. *Answered: start smaller, borrowing PR #34's principles as needed.*
4. **Which model runs the manager?** PM-1a measured Haiku at 81.4%, Inkling at 69.8% and LFM3 at 20.9% on routing. *Answered: the smartest model available, Opus or the best free NIM model, through Bifrost; it delegates or distills down to medium-size models.*
5. **Host processes or containers for workers?** Agent view is a research preview on one machine; a container per worker fits the compose goal and isolates repos, but costs about 1 GiB RAM each. *Still open: containers are an option and could be a setting.*

   **Substrate's runtime slot (found Dec 10).** Substrate already had the interface Pete remembers, and part of it is still in the tree. S-92 and S-93 (Nov 12) split components into *controlled* ones, which a control plane starts, stops, restarts and changes through `runtime-api`, and *reached* ones (a model provider, a registry, another owner's system), which are only addressed and observed. Nomad, Kubernetes and a BEAM node were named as `runtime-api` fillers but never built. S-174 (Nov 22) made runtimes pluggable, Compose first, described interfaces in a WoT Thing Description's shape, and kept a compatibility list of 10 service runtimes and 15 workflow engines. S-228 (Dec 8) removed that list and the kernel's encoders with the other kernel-era parts.

   What survives: `scripts/lib.sh` picks a runtime by the `RUNTIME` setting and calls four verbs (`rt_up`, `rt_down`, `rt_status`, `rt_logs`, plus `rt_pull`), with Compose on Podman or Docker as the one filler in `scripts/runtime/compose.sh`. A secrets slot works the same way (`sec_get` and friends, `.env` as the one filler). `catalog/` keeps Backstage entities that record what each part provides and consumes, and reached APIs with their schema (for example `anthropic-api`).

   **Recommendation:** this answers question 5 in shape. Widen the runtime slot into a worker slot: the same verbs plus `message`, as a setting with three fillers (host process through Claude Code's agent view, a Podman or Docker container, later Nomad or k3s). Register reached endpoints as catalog entries with their schema and a key from the secrets slot. Two gaps: the verbs are shell functions today, so the manager needs them as MCP tools; and the compatibility list and the kernel's decoders should stay gone.
6. **Docker or Podman as the primary target?** Docker's `models:` and MCP gateway are Docker-only. *Answered: Podman first, with a compose file that stays Docker-compatible.*
7. **Does the dogfood change?** CLAUDE.md says the dogfood is Pete's conversation with a blank agent. *Answered: it moves to the manager, which has every skill and tool it needs.*
8. **Is a durable engine needed now?** Cascode's plan names Prefect and DBOS for stages. *Answered: state files first; DBOS or Prefect later, when needed.*
