# Substrate

> **Being reshaped in place (2026-12-19).** The OpenReplicant re-plan ([docs/replan-2026-12-18.md](docs/replan-2026-12-18.md), recorded as S-312 in [DECISIONS.md](DECISIONS.md); where the build stands: [docs/replan-handoff.md](docs/replan-handoff.md)) puts Cascode at the core and has Morphogen grow the system; Substrate shrinks to a compose file and configs, the first demo of the two. The scripts-driven stack this README describes is kept at the tag `archive/scripts-1`.

Substrate composes four projects into one agent stack that starts blank from a conversation (S-224, S-228):

- **graphboard**: the map and memory: typed graphs whose items cite their sources, with the skills and tools to work them.
- **Cascode**: the dual-process harness, System 1 skills that compile themselves and call System 2 when needed.
- **Morphogen**: the judge, which grades changes to skills and configuration (its plugin and MCP server).
- **Viewspace**: the desktop, one web page of windows: the other three's views (an MCP Apps host) and web UIs, with one
  sign-in for them all (S-274, S-279).

graphboard's memory beyond the board is **Cognee** (S-246, S-247), run with graphboard's plugins on its own embedded
stores (SQLite, LanceDB, Ladybug; no Postgres) and two local models on the GPU.

**How they fit, in plain language:** [`docs/composition.md`](docs/composition.md): who proposes a change, who judges it,
what is yours to decide, and how the judge and the benchmarks get better.

Each runs from the commit `repos.yaml` pins, never from a sibling folder (S-230): it is cloned into `repos/NAME` when
missing and that commit is exported into `.state/NAME-<sha7>` once (Cascode gets its own Python 3.12 `.venv` there).

Around them, one container stack (`deploy/compose.yaml`, on Podman or Docker): the **model gateway** (Bifrost; every model
call from the agent, the harness and the judge carries its caller's key and is counted, logs in SQLite; Cognee reaches its
extractor and embedder directly), the **decision model** (System 1, llama.cpp on the GPU,
profile `decider`), the memory engine's **extractor** (NuExtract 2.0 2B) and **embedder** (Qwen3-Embedding
0.6B), **Cognee** and the learner's two `cascode serve` services (profile `memory`), the **judge** and the **agent**
(profile `agent`), the **assistant** with its trace collector (profile `assistant`), and the desktop's web server
(profile `desktop`). Cognee, the learners, the judge and the agent run
from their pinned checkouts in one image (`deploy/runtime`), each seeing only the folders it is given (S-267).

## Start

Needs git, `uv`, Python 3 and Podman (or Docker: `CONTAINER_ENGINE` in `.env`) with compose; an NVIDIA GPU for the decider; Go only for the desktop's test server (`DESKTOP_FIXTURE=1`).

    cp .env.example .env && chmod 600 .env    # then set NVIDIA_API_KEY, DECIDER_MODELS_DIR and DECIDER_MODEL
    scripts/settings.sh                       # generates the missing secrets
    scripts/start.sh [ROOT]                   # the stack (scripts/up.sh) when it is not up, ROOT's judge and desktop, then the agent
    scripts/down.sh                           # stops all of it

    scripts/up.sh                             # the stack alone: gateway, decider, Cognee and its models, the learners
    scripts/assistant.py                      # write to the assistant, once the stack is up
    SUBSTRATE_DRY=1 scripts/start.sh [ROOT]   # prepares everything, starts no container or agent, prints what would run
    AGENT_CONTAINER=0 scripts/start.sh [ROOT] # the agent on the host instead of in its container (S-266, S-267)

The agent runs in its own container: it sees its root and the pinned parts read-only, and nothing else of your machine
(not `~/.claude`, `.env` or ROOT's operator folder); the judge runs in another, so the agent cannot write its verdicts or
move `main`. That holds for files: the agent's container shares your machine's network, so it can reach any service
listening on 127.0.0.1. With `AGENT_CONTAINER=0` none of this holds: the agent runs as you, with your files, and the
judge is its child. Use it to debug, not to dogfood.

The judge runs each candidate in a container of its own, started through your user's Podman service, so a candidate
never runs beside your held-out answers (S-297). Turn the service on once: `systemctl --user enable --now
podman.socket`. `start.sh` writes `sandbox: podman` into ROOT's operator file (`ROOT.operator/morphogen.local.yaml`)
unless you set `sandbox:` there yourself, and keeps the candidates' trees in `ROOT.judge`. Without the service, or on
Docker, Morphogen refuses verdicts on held-out answers unless that file says `unhidden_answers: true`, which accepts
that a candidate could read them. The socket lets the judge start containers as you, which is why nothing the agent
writes may run in the judge (Morphogen's `gitsafe`).

Talk to it: it maps, grows skills and improves them, with Morphogen judging the changes. ROOT defaults to
`~/substrate-agent`; the skills live in `ROOT/skills`, a git repo that is Morphogen's project (S-234), and
the verdicts are yours: the judge's server offers the agent only reading the map and the evidence, and `probe`
(practice cases), and you run a verdict yourself (S-298):

    scripts/judge.sh judge cell:NAME BRANCH   # the agent's branch, by main's rules, in the judge's container
    scripts/judge.sh measure cell:NAME        # main's score; also tune, status, --help

Without a `DECIDER_MODEL` the decider is not started.

The agent `start.sh` launches is the manager, in its smallest form (S-239, S-270): OpenCode (S-275) with graphboard's
boards and the parts' MCP servers and skills, opened by Substrate's text (`deploy/manager/about.md`), and working in a
plain folder, `ROOT/work`. Its settings are written by `start.sh` into ROOT's operator folder and mounted read-only as
OpenCode's managed settings, so the agent cannot change them; a plugin (`deploy/manager/opencode/substrate.js`) runs
graphboard's and Cascode's hooks on each message. Morphogen's `worker` and `reviewer` are its subagents, beside
OpenCode's own (`general`, `explore`). It asks before anything outside its rules (`opencode --auto` approves
all but what they deny). `AGENT_HARNESS=claude` runs graphboard's Claude Code launch instead. The image also has
little-coder (pi tuned for small local models), for roles a small local model plays; `AGENT_HARNESS=little-coder`
runs the agent on it through the gateway, without MCP servers yet (S-295). Web search is a
setting, `AGENT_WEBSEARCH` in `.env`: empty (off), `exa` or `parallel`; the queries go to that service's hosted search (S-278). It runs in a tmux session in its container that your terminal and the desktop's Agent
window (a web terminal, ttyd) both attach to, so the two are one conversation (S-271). Ctrl-b d leaves the terminal
and the agent keeps running; `/exit` ends it, and the next attach starts a new one; `scripts/down.sh` stops it.

With `NVIDIA_API_KEY` set and no `graphboard.yaml` in ROOT, `start.sh` writes one: the agent then runs on the gateway's
NIM models (`AGENT_MODEL`, default `nim/nvidia/nemotron-3.5-super-vl-120b-a12b` (S-244), and `AGENT_SMALL_MODEL`; S-232),
reached on the gateway's OpenAI-compatible `/v1`. OpenCode needs that model; with `AGENT_HARNESS=claude`, deleting
ROOT's `graphboard.yaml` uses your Claude login.

## The assistant

The re-plan's first job (S-321): write to it about your projects with `scripts/assistant.py`. `scripts/up.sh` starts it
when `LOCAL_LLM_MODEL` is set. It is configuration only (`deploy/assistant/`, `deploy/recipes.json`): Morphogen's system
layer runs two Cascode loops, `triage`, which says which class of task a message is, and `assistant`, which does it with
that class's recipe, hands work to sub-agents (`researcher`, `reader`, `coder`) and remembers through Cognee.

    scripts/assistant.py                 # a conversation; /class, /good and /bad say how the last answer did
    scripts/assistant.py "a question"    # one message
    scripts/logs.sh morphogen            # what Morphogen reports, e.g. that most model requests fail

- **What it can do:** read this project's docs, scripts and repositories, remember, and propose. It cannot change a file,
  run a command or use the web.
- **Private:** every message counts as private, so only the model on this machine sees it.
- **Routing starts blank:** the model sorts each message until you correct it. A message you corrected is sorted from
  memory the next time, without the model.
- **The record:** two ledgers in `ASSISTANT_HOME` (default `~/.local/share/substrate/assistant`) hold the class, recipe,
  cost, time and result of every message.
- **The first start** builds Morphogen's system layer and needs Elixir 1.18.4 on OTP 27.3.4 (`mix`).

## Memory (Cognee)

    scripts/up.sh                    # the extractor and embedder, Cognee with graphboard's plugins on 127.0.0.1:8096, the learners
    scripts/up.sh --no-learner       # without the learner's two services
    scripts/memory.sh --here         # Cognee alone on the host, its models already running (a trial with no container engine)

Set `MEMORY_MODELS_DIR` (the two GGUFs, under the names `EXTRACTOR_MODEL` and `EMBEDDER_MODEL`) in `.env`. Cognee is
installed at its pin into `COGNEE_HOME` (default `~/.local/share/substrate/cognee`) from `deploy/cognee/requirements.txt`, the
versions its trial ran, and gets its own generated `.env` there (telemetry off, no key). graphboard keeps every board
in Cognee (S-253): Cognee must be running for any board to open. `start.sh` writes `COGNEE_URL`, when set, as the top-level
`cognee:` of the agent's `graphboard.yaml` (default `http://127.0.0.1:8096`), and moves an older `recall: {cognee: URL}`
there. Needs graphboard with `graphboard_cognee` (Graphboard#11).
With `FACTCHECK_URL` set to a `cascode serve --skill skills/factcheck` (Cascode#15), each extracted edge is put to
Cascode, and a confident `drop_fact` leaves it out; held or failed, the quote rule's answer stands. Off by default.

**The learner** (graphboard's `learner.py`, S-258): compose also serves graphboard's two skills with Cascode,
`skills/learner/adopt-term` on 127.0.0.1:8098 (`LEARNER_ADOPT_PORT`) and `skills/learner/match-terms` on 8099
(`LEARNER_MATCH_PORT`), from the pinned harness and graphboard, through the gateway: System 1 is the decider, System 2
`SYSTEM2_MODEL` (S-259). `start.sh` names them as `learner:` in the agent's `graphboard.yaml` unless it names a learner
already. Their decisions, and the person's verdicts as outcomes, are kept in `LEARNER_HOME` (default
`~/.local/share/substrate/learner`).

## The desktop

    scripts/start.sh [ROOT]          # brings the desktop up for ROOT with the agent; prints http://127.0.0.1:8100/ (DESKTOP_PORT)
    scripts/desktop.sh [ROOT]        # the same without opening the agent in the terminal

A web page that brings the parts together as windows (S-271). It opens on a home screen with one card per part and its
windows, and the agent's folder. A window is one of two kinds: a product's view (below), or an existing program's own
web UI on its own loopback port, shown in a frame:

| Window | What it is | Port |
|---|---|---|
| Agent | the agent's terminal (ttyd) | `AGENT_TERMINAL_PORT` 8806 |
| Gateway | the model gateway's own UI (Bifrost's): its providers, models, keys and logs (S-278) | `GATEWAY_UI_PORT` 8809 |
| Cognee | the memory engine's own UI, `cognee/cognee-ui` built from the pinned Cognee commit; signed in by the desktop as `default_user@example.com` | `COGNEE_UI_PORT` 8807 |
| Skills, Memory graph, ... | the products' views: what the agent has learned to decide (Cascode), what it remembers (graphboard), how changes to it are judged (Morphogen) | the desktop's own, 8100 |

`start.sh` lists the web UIs in `.state/desktop/apps.json`, and the page may frame only those origins. Each also opens
in a tab of its own. The desktop is laid out like a computer's: a home screen with a card per part, a taskbar with Start
(bottom left) to open any window, and each view opens as a window floating over the home screen (Settings can dock new
ones instead). Views are named by what they show ("Skills", "Memory graph") with the product as a small badge. The
layout JSON and the bridge's log sit in the Developer drawer. One theme, light or dark as the system is, and the views
follow it.

### Signing in

One sign-in for the desktop's windows (S-279; Viewspace's README, "Signing in"). Open the address `start.sh` prints,
`http://127.0.0.1:8100/`: the browser's own prompt asks before the desktop shows anything; sign in as `owner` with
`DESKTOP_PASSWORD_OWNER` from `.env` (`scripts/settings.sh` makes it). The desktop then opens, and the Gateway window
opens signed in to Bifrost, the Cognee window to Cognee as `default_user@example.com`, the Agent window to the agent's
terminal (S-301: ttyd on a socket in `ROOT.terminal`, with a credential kept in `ROOT.operator/agent-terminal`; with no
key it asks for a password nobody is given). The browser remembers the password until it is closed, so a restart needs no new sign-in.

- **How:** the browser is given a key, random, made at each start and known only to the desktop's Caddy, in a cookie no
  page script reads and no other site's request carries. A request to a web UI the desktop serves (`apps.caddy`) with
  that key gets the user's credential for it (for Bifrost, a session of its admin that `start.sh` signs in for; for Cognee's UI and the Cognee it calls, a token of
  `default_user`'s, made the same way, which lasts 7 days); one
  without it gets the web UI's own sign-in. The key never reaches the web UI.
- **More users:** `DESKTOP_USERS` in `.env` names them (empty means `owner`); each signs in with
  `DESKTOP_PASSWORD_<NAME>`.
- **Limits:** a new start means a new sign-in. The browser sends the cookie to every page served from `127.0.0.1`,
  whatever its port.
- **Options:** Viewspace also has a sign-in page with one local user or an OpenID Connect provider (`VIEWSPACE_SIGNIN`
  `portal` or `sso`; tested with Dex) and credentials from a secret store (`VIEWSPACE_CREDENTIALS=endpoint`, with an
  adapter for OpenBao). Substrate keeps the password and its own list until one is needed (S-282); the windows stay as
  they are either way. Bifrost's own single sign-on is in its Enterprise edition only.

The desktop is [Viewspace](https://github.com/OpenReplicant/Viewspace) (S-274), pinned in `repos.yaml` and run by compose's `desktop` service behind its own Caddyfile; `start.sh` gives it Substrate's words and routes (`.state/desktop`). For the products' views it is an MCP Apps host (`docs/desktop-plan.md`): each view is an HTML `ui://` resource that a product's own
MCP server declares (MCP Apps, SEP-1865, stable 2026-01-26, is the view standard), so it also works in any other MCP
Apps host, and each product stays a standalone product. A view runs as a sandboxed iframe on a second origin and reaches
its server only through the host, which relays the call under the same gates as an agent's. Opening a view runs its
linked tool only when it is read-only and takes no arguments. One Caddy origin serves the page and proxies
`/mcp/<product>/`. Viewspace's README has the details; `scripts/tests/desktop_e2e.sh` is the browser check
(containers; not part of `test.sh`; `E2E_SHOTS=DIR` also saves screenshots).

## The rest

- `scripts/gateway.py`: the gateway's config, rendered from `.env` (`render`); its callers (`keys`); Morphogen's meter
  (`meter-open|meter-close RUN_ID`).
- `scripts/test.sh`: the offline tests (no stack, no keys). A pin that lacks what the agent's instructions rely on is a
  warning there; `STRICT_PINS=1` makes it a failure.
- `scripts/down.sh` (`--volumes` also deletes the data, after asking), `scripts/logs.sh SERVICE` (gateway, decider, extractor, embedder, morphogen, desktop).
- `deploy/dogfood-plugin/`: the agent's instructions, printed by a SessionStart hook (the agent's launch loads no CLAUDE.md).
- `repos.yaml`: every part pinned to a commit; a swap is one pin.
- `scripts/trials/manager/`: a labelled routing-decision trial.
- `scripts/manager_shadow.py` and `scripts/manager-replay.sh [TAG]`: the manager's triage in shadow (S-263, S-265); the
  replay answers the logged turns with the decider and stops what it started, then `manager_shadow.py report` writes
  the file `cascode calibrate --decisions` reads.
- `DECISIONS.md`: every default and why (append-only).

Apache-2.0 licensed (`LICENSE`).
