# Substrate

Substrate composes three projects into one agent stack that starts blank from a conversation (S-224, S-228):

- **graphboard**: the agent's front, Claude Code over a map, with memory (`../graphboard`).
- **Cascode**: the dual-process harness, System 1 skills that compile themselves and call System 2 when needed
  (`../Dual-Process Harness`; its package and CLI are still named `cascode`).
- **Morphogen**: the judge, which grades changes to skills and configuration (its plugin, pinned in `repos.yaml`).

Around them, one container stack (`deploy/compose.yaml`): the **model gateway** (Bifrost; every model call carries
its caller's key and is counted, logs in SQLite), the **decision model** (System 1, llama.cpp on the GPU) and the
harness's **decision service**.

## Start

    cp .env.example .env && chmod 600 .env    # then set NVIDIA_API_KEY, DECIDER_MODELS_DIR and DECIDER_MODEL
    python3 scripts/settings.sh               # generates the missing secrets
    scripts/start.sh [ROOT]                   # the gateway (and the decider), then graphboard's agent in ROOT

Talk to it: it maps, grows skills and improves them, with Morphogen judging the changes.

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

- `scripts/gateway.py`: the gateway's config, rendered from `.env`; Morphogen's meter (`meter-open|meter-close`).
- `scripts/test.sh`: the offline tests. `scripts/down.sh`, `scripts/logs.sh SERVICE`.
- `repos.yaml`: every part pinned to a commit; a swap is one pin.
- `DECISIONS.md`: every default and why (append-only). The kernel-based stack is in git history and the tag
  `v0.1.0-preview.1`.

MIT licensed.
