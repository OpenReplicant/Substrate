# Substrate's desktop: a plan (2026-12-10)

Substrate becomes more than a stack declaration. It gets a web desktop that hosts every product's views. Each view is an
MCP App (SEP-1865, stable 2026-01-26): an HTML `ui://` resource a product's MCP server declares. So every view also
works in any other MCP Apps host, and each product stays a product on its own. The desktop moves here from the Kernel
(`modules/ui`, which supersedes S-214's placement; the user, 2026-12-10: "pull together the web UI under substrate").

Shape:
- **One origin behind Caddy (no CORS).** `/` serves the desktop; `/mcp/<product>` reaches each product's MCP server over
  Streamable HTTP; views run sandboxed on a second origin.
- **The desktop is an MCP Apps host.** It lists every connected server's `ui://` views in a launcher, opens each in a
  Dockview window (MIT, vendored from history: dockview-core 8.6.2), and bridges postMessage JSON-RPC between a view and
  its server. The Kernel desktop's Alpine shell is the starting point.
- **A view never talks to a server directly.** The host relays its calls, through the same permission gates as an
  agent's (a person is another actor).
- **The layout is a JSON document** (Dockview `toJSON`), so an agent can propose a rearrangement. Judge, ledger and audit
  views are operator-owned.

## Readiness (before the desktop)
- [x] R1 Live smoke: the gateway and decider start and answer; the cascode MCP `decide` answers through them
- [x] R2 graphboard's plugin loads in real Claude Code (`--plugin-dir`): skills listed, MCP server starts, hooks run
- [ ] R3 Push Substrate `main` (e84a161 and this plan; the user's go-ahead)

## Desktop
- [x] D1 Host notes: what an MCP Apps host must implement (from the spec and `mcp.server.apps`) -> `docs/mcp-apps-host-notes.md`
- [x] D2 Each product's MCP server can serve Streamable HTTP (`--http PORT`): Cascode, graphboard, Morphogen (a small change in each product, with a test)
- [x] D3 `desktop/`: the Kernel shell ported into Substrate, Dockview windows, a launcher of `ui://` views, the host bridge; offline tests
- [x] D4 Caddy in compose: one origin, `/mcp/<product>` routes, a sandbox origin for views
- [x] D5 First MCP Apps: Cascode's skills and ledger (decisions, call rate); graphboard's board as a second
- [x] D6 `scripts/start.sh` (or `scripts/desktop.sh`) brings the desktop up; a Playwright check opens a view and calls a tool through it
- [x] D7 Docs: README section; DECISIONS row (the desktop moves here; MCP Apps is the view standard)

## Found on the way
- [x] F1 Cascode: `new-skill` accepts the reserved action name `escalate` (cascode/core/actions.py:132) and writes the skill; `decide` then fails, and over MCP it shows only "Error executing tool decide" (the cause, ActionSpaceError, goes to stderr from cascode/mcp_server.py:213). Reject reserved names when writing; put the cause in the tool error. (After D2, which edits mcp_server.py.)
- [ ] F2 The decider container had exited 139 (segfault) about 3 hours before the smoke test; it loaded and answered fine on restart. Watch for it in the dogfood.
- [x] F3 Caddy must set `header_up Host {upstream_hostport}` on /mcp routes: the MCP SDK rejects a non-localhost Host with 421 (DNS-rebinding protection). Sandbox files on a second hostname, no script-restricting CSP header on sandbox.html (D4).
