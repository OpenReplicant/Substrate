# Substrate

Substrate composes three projects into one agent stack that starts blank from a conversation (S-224, S-228):

- **graphboard**: the agent's front, Claude Code over a map, with memory.
- **Cascode**: the dual-process harness, System 1 skills that compile themselves and call System 2 when needed.
- **Morphogen**: the judge, which grades changes to skills and configuration (its plugin and MCP server).

Each runs from the commit `repos.yaml` pins, never from a sibling folder (S-230): it is cloned into `repos/NAME` when
missing and that commit is exported into `.state/NAME-<sha7>` once (Cascode gets its own Python 3.12 `.venv` there).

Around them, one container stack (`deploy/compose.yaml`, on Podman or Docker): the **model gateway** (Bifrost; every model
call carries its caller's key and is counted, logs in SQLite), the **decision model** (System 1, llama.cpp on the GPU,
profile `decider`) and the harness's **decision service** (profile `cascode`, an image built locally from Cascode;
`start.sh` does not start it).

## Start

Needs git, `uv`, Python 3 and Podman (or Docker: `CONTAINER_ENGINE` in `.env`) with compose; an NVIDIA GPU for the decider.

    cp .env.example .env && chmod 600 .env    # then set NVIDIA_API_KEY (and DECIDER_MODELS_DIR, DECIDER_MODEL for the decider)
    scripts/settings.sh                       # generates the missing secrets
    scripts/start.sh [ROOT]                   # the gateway (and the decider), then graphboard's agent in ROOT (default ~/substrate-agent)
    SUBSTRATE_DRY=1 scripts/start.sh [ROOT]   # prepares everything, starts no container or agent, prints what would run

Talk to it: it maps, grows skills and improves them, with Morphogen judging the changes. The skills live in
`ROOT/memory/skills`, a git repo that is Morphogen's project (S-234); Morphogen's verdict tools stay manual.

With `NVIDIA_API_KEY` set and no `graphboard.yaml` in ROOT, `start.sh` writes one: the agent then runs on the gateway's
NIM models (`AGENT_MODEL`, default `nim/z-ai/glm-5.3-flash`, and `AGENT_SMALL_MODEL`; S-232), not on your Claude login.
Delete ROOT's `graphboard.yaml` to use your login. Without a `DECIDER_MODEL` the decider is not started.

## The desktop

    scripts/desktop.sh [ROOT]        # the products' MCP servers on loopback, then Caddy; prints http://127.0.0.1:8100/
    DESKTOP_DEV=1 scripts/desktop.sh # each product from its sibling folder, while the pins predate their `--http` commits

A web desktop that hosts every product's views (`desktop/`, `docs/desktop-plan.md`). It is an MCP Apps host: each view is an
HTML `ui://` resource that a product's own MCP server declares (MCP Apps, SEP-1865, stable 2026-01-26, is the view
standard), so it also works in any other MCP Apps host, and each product stays a standalone product. The launcher lists
every server's views; one opens in a Dockview window as a sandboxed iframe on a second origin, and a view reaches its server
only through the host, which relays the call under the same gates as an agent's. Clicking a launcher entry runs the view's
linked tool only when it is read-only and takes no arguments. One Caddy origin serves the page and proxies `/mcp/<product>/`;
the window layout is a JSON document. `desktop/README.md` has the details; `scripts/tests/desktop_e2e.sh` is the browser check
(containers; not part of `test.sh`).

## The rest

- `scripts/gateway.py`: the gateway's config, rendered from `.env` (`render`); its callers (`keys`); Morphogen's meter
  (`meter-open|meter-close RUN_ID`).
- `scripts/test.sh`: the offline tests (no stack, no keys). A pin that lacks what the agent's instructions rely on is a
  warning there; `STRICT_PINS=1` makes it a failure.
- `scripts/down.sh` (`--volumes` also deletes the data, after asking), `scripts/logs.sh SERVICE` (gateway, decider, cascode).
- `deploy/dogfood-plugin/`: the agent's instructions, printed by a SessionStart hook (the agent's launch loads no CLAUDE.md).
- `repos.yaml`: every part pinned to a commit; a swap is one pin. Its `kernel` pin is history: nothing runs it.
- `catalog/`: Substrate's parts as Backstage entities. `scripts/trials/manager/`: a labelled routing-decision trial.
- `DECISIONS.md`: every default and why (append-only). The kernel-based stack is in git history and the tag
  `v0.1.0-preview.1`.

Apache-2.0 licensed (`LICENSE`).
