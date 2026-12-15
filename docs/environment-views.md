# Environment views in the desktop (proposal (d), first cut)

Status: **proposal**, with a first working version on main (merged in #38, 2026-12-11). Source: Cascode's
`s1-specs/plan.md`, "Proposals 2026-12-10" (d) "Environment views"; the contract itself is in Cascode's
`s1-specs/environment-views.md`, where the plan says it belongs. Nothing here changes a recorded decision: views stay
MCP Apps `ui://` resources (S-236), named by what they show with the product as a badge (S-237), and opening a view runs
only a read-only tool.

## The idea

Every environment (the main agent, each sub-agent it starts, each product) has a contract: what it streams, who acts in
it, what feedback it takes, its tools and gates, its objective, budget, ledger and clock. A view renders that
environment's event stream. **A person is one more observer and actor**: the view reads the same stream an agent or a
monitor would, and sends messages, actions and feedback through the same permission gates. A view holds nothing of its
own and is never a source of truth.

## What the desktop consumes

The desktop needs only a small part of the contract, through MCP:

| Piece | How a server says it |
|---|---|
| that it offers environments | a tool named `environments`, `readOnlyHint: true`, no arguments |
| the environments | that tool's text result: `{"environments": [{id, title, kind, parent?, status?, about?, view, can, why_not?, stub?}]}` |
| `kind` | `agent`, `subagent` or `product` |
| `view` | a `ui://` view of **the same server** (anything else is dropped) |
| `can` | `{observe, message, stop}`: what a person may do there; the server's gate decides, the page only shows it |
| how a view opens one | its linked read-only tool is called with `{environment: id}`, and the view gets the same as `tool-input` |
| the stream | a view-only tool (`_meta.ui.visibility: ["app"]`), here `events(environment, after)`: `event.v1`-shaped records with `seq`, `environment`, `kind`, `who`, `text` |
| a person's acts | view-only tools (`send`, `stop`), each checked by the server and recorded in the stream like any other event |

A server with no `environments` tool is one **product environment**, opened through its views as before.

The desktop asks an environment server again every 4 s while the page is shown, so sub-agents appear as they start.
`desktop/web/js/environments.js` checks what a server returns (node-tested).

## The launcher

The top bar and Home are a launcher of environments: the agent's environments first (the main agent, then each
sub-agent under it, marked ↳), then each product's views. Home shows the agent's card across the row with one line per
environment (its state, Chat or Watch), then the product cards. Each environment opens docked like any view; a sub-agent's
panel sits beside the main agent's.

## The agent's environments: `desktop/env/agent_server.py`

An MCP server (`agent`, port `DESKTOP_AGENT_PORT`, default 8805), compose's `desktop-agent` (S-269), in a container like the agent's own:

- **The main agent** is the manager launched exactly as `scripts/start.sh` launches it (graphboard `agent.py`
  `command`: the memory and self boards, the root's `agent-servers.json` and plugins, `graphboard.yaml`'s model, the
  permission mode and deny rules). Each message runs one headless turn of that launch (`claude -p`, the prompt on stdin,
  `--output-format stream-json`), carrying on the latest conversation (S-270): the chat's own session, or, when the
  terminal was used last, the terminal's session forked (`--fork-session`; the terminal's file is never written). The
  terminal's messages are shown in the chat, marked "in the terminal"; the terminal sees what was said in the chat only
  if it resumes the chat's session.
- **Each sub-agent** started with the Task tool becomes an environment (`agent/<tool_use_id>`), parent `agent`, with
  its own stream (the task it was given, its messages, tool calls and result). Observe only: Claude Code has no way to
  message a running sub-agent, and the view says so.
- **The gate:** a message is refused (and the refusal recorded) when the environment takes none, when it is empty, or
  while a turn runs; one turn at a time; Stop ends the running turn. Tools the agent's settings would ask about are
  **denied**, and the denial is shown (`--permission-prompts none`): answering them from the chat is the next step.
- **The stream** is kept in `.state/desktop/agent-<root hash>/events.jsonl` with the session id; a restarted server
  reads it back.
- `DESKTOP_AGENT=stub` runs a labelled stub instead (no model, no login; every event carries `stub: true` and the view
  shows "stub: no agent runs"); `DESKTOP_AGENT=off` leaves the agent out. `desktop/dev/check_agent_env.py` checks the
  server in stub mode, in process (`scripts/test.sh`).

## Next steps (proposals)

1. **Permission prompts answered in the chat:** `--permission-prompt-tool` pointing at a tool on this server, so a
   prompt becomes an event and the person's Allow or Deny goes back through the same gate the terminal uses.
2. **Feedback:** a `feedback(environment, seq, value, note)` act, recorded in the stream, for Cascode's outcomes and
   Morphogen's evidence (only on the person's say, as the dogfood rules require).
3. **Product environments with a stream:** Cascode, graphboard and Morphogen add an `environments` tool (and an
   `events` tool) so their views render their own streams; until then each is one product environment.
4. **Views the agent may change:** an agent's own and preference views versioned like skills; judge, ledger and
   audit views operator-owned and locked (the desktop would refuse a proposed change to a locked view).
5. **The terminal session:** continuing the session a person runs in a terminal (`--resume` of its id), when wanted.
