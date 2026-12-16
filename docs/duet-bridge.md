# duet-bridge: Claude Duet as an MCP server, an A2A agent and a Messages-shaped API (S-296, a draft)

The owner, 2026-12-16: "i'm thinking we should write a wrapper specifically for exposing an own-browser instance of duet
as a sub-agent or tool so it can be used by my claude code agent." Then: "i want an MCP server basically that can talk
to a Duet webapp and handle its i/o ... which could also be turned into an API endpoint like "ccapi" (on github)". Asked whether an agent API standard would fit better than a chat API, the owner chose to keep both:
the Messages shape and A2A.

**In short:** `deploy/duet-bridge/duet_bridge.py` is one process with three faces over the same two moves, send and
receive: an MCP server on stdio (`duet_send`, `duet_receive`, `duet_ask`); an [A2A 1.0][a2a] agent on 127.0.0.1
(JSON-RPC at `/a2a/v1`, Agent Card at `/.well-known/agent-card.json`), where each request is a task that is working
until Duet answers; and an API shaped like Anthropic's Messages API (`POST /v1/messages` with JSON or SSE,
`GET /v1/models`), as [ccapi][ccapi] is. Both HTTP faces take an `x-api-key` kept in a mode-600 file. It sends on a documented path and receives on one Duet already has; it does **not** script
the claude.ai web page, because Anthropic's terms forbid that (next section). Three checks with a real Duet thread
come before anyone relies on it.

## Why not drive the web page

The obvious build (Playwright or a headless Chrome signed in to claude.ai, typing into the Duet composer and reading the
answer out of the page, or calling claude.ai's private web API with the session cookie) would work technically, but
Anthropic's [Consumer Terms][terms] (section 3) forbid accessing the Services "through automated or non-human means,
whether through a bot, script, or otherwise" except with an API key "or where we otherwise explicitly permit it", and
forbid scraping. Using the owner's session cookie in a script also leaves a credential on disk that opens the whole
account. So the owner's account is what that build puts at risk. The bridge keeps a transport seam (`send` and
`receive`) where a page driver could go if the owner decides otherwise, or if Anthropic permits it; none is written.

## What exists (checked 2026-12-16, Claude Code 2.1.349)

| Need | What exists | Source |
| --- | --- | --- |
| Start a cloud session from a local agent | `claude --cloud "task"` makes a new cloud session for the current GitHub repository | [cloud docs][web] |
| Send a message into a running cloud session | `claude -p "msg" --cloud <session-id> [--output-format json]` queues it and exits; prints `{ok, session_id, url}`; does not wait for a reply | [cloud docs][web] |
| Start a session over HTTP | `POST https://api.anthropic.com/v1/claude_code/routines/{trig_...}/fire` with a per-routine token; returns the new session's id and URL; the token has "no read access"; 30 fires an hour per routine, 100 per account | [routine fire API][fire] |
| Read a cloud session's answer from a local agent | **None documented.** `claude --teleport <id>` copies the conversation into an interactive terminal (from a checkout of the same repository). Cloud sessions themselves get the Claude Code Remote MCP server (`list_sessions`, `list_events`, `send_message`), which the control plane attaches to cloud sessions only | [cloud docs][web], [self-hosted config][ccr] |
| Catch a message in a session before Claude reads it | A mod's `session.receive` hook sees each arriving message and can return `{ consumed }` to keep it from Claude; `$.fs.write` writes files | [mods API][mods] |
| Message between sessions | Built-in `SendMessage`: a local session connected to Remote Control reaches the user's cloud sessions; "A cloud session ... can't use `SendMessage` to answer a message from another machine ... Read the cloud session's response in its transcript" | [cross-session messaging][xsm] |
| Start a Projects/Duet thread from the CLI | **None.** Projects "aren't available in the terminal CLI, the VS Code extension, or the JetBrains plugin" | [Projects docs][proj] |
| A browser in a cloud session | A plain cloud session has Chrome for Testing at `/usr/bin/google-chrome`, behind its environment's network allowlist (the Default environment is "Limited") | [cloud environments][env] |

Seen from inside a Duet task thread, not documented anywhere:

- Duet's browser (its own cloud browser, the owner taking control from their phone, the CAPTCHA, sign-in and 1Password cards)
  is attached to Duet task threads only. Nothing documents a way to give it to a `--cloud` session or a routine run.
- Duet's `send_message` lists the owner's connected Remote Control session (their local Claude Code) as able to take a
  message. So a Duet thread can probably send an answer back, but Duet may refuse to message another session unless
  the owner asked for it in Duet. How it treats a message that arrives through `claude -p --cloud` (as the owner's own words, or
  as another session's) is untested.
- `list_sessions` from a Duet thread lists the owner's Claude Code sessions but no Duet sessions, so the local
  `SendMessage` most likely can't find a Duet session by name either: hence the explicit `--cloud <session-id>`.

## How it works

```
Claude Code agent ──MCP──▶ duet_bridge.py ──claude -p --cloud <duet session>──▶ Duet thread (its own browser)
any Messages client ─HTTP─▶     │  ▲                                                     │ send_message
                                │  └──── <spool>/<job>.json ◀── relay mod ◀── relay session (Remote Control)
```

1. **Send.** `duet_send` (or `POST /v1/messages`, which takes the last user message's text) wraps the text in a request:
   a header line `[duet-bridge request id=db-...]`, the text, a note that it comes from an agent and that any step
   needing the owner's yes waits for the owner in Duet, and how to reply. It queues it with
   `claude -p --cloud $DUET_BRIDGE_SESSION --output-format json` (the request on stdin) and records the job.
2. **Duet works.** The Duet thread does it with its browser; sign-ins, submits, purchases and sends wait for the owner's
   own yes in Duet, as all Duet writes do.
3. **Reply.** The thread sends `[duet-bridge reply id=db-...]` and the answer with its `send_message` tool to the relay
   session: a Claude Code session on the owner's computer, connected to Remote Control and named `$DUET_BRIDGE_REPLY_TO`,
   that has the relay mod loaded (`deploy/duet-bridge/relay-mod`). The mod's `session.receive` hook writes the reply to
   the spool directory and consumes it, so it never enters that session's conversation.
4. **Receive.** `duet_receive` (or the waiting HTTP request, which sends SSE `ping` events while it waits) reads the
   spool. A reply counts only for a job this machine sent.

Run it:

    export DUET_BRIDGE_SESSION=session_...      # the Duet session to talk to
    export DUET_BRIDGE_REPLY_TO="duet relay"    # the relay session's Remote Control name
    claude --plugin-dir deploy/duet-bridge/relay-mod --remote-control "duet relay"   # leave it running
    claude mcp add duet-bridge -- python3 /path/to/deploy/duet-bridge/duet_bridge.py mcp
    python3 deploy/duet-bridge/duet_bridge.py token && python3 deploy/duet-bridge/duet_bridge.py serve   # A2A and Messages on 127.0.0.1:18788

Settings live in the environment only (ids, not secrets): `DUET_BRIDGE_SESSION`, `DUET_BRIDGE_REPLY_TO`, optionally
`DUET_BRIDGE_REPLY_SESSION` (the relay's session id), `DUET_BRIDGE_PORT` (18788), `DUET_BRIDGE_TIMEOUT` (600 s),
`DUET_BRIDGE_STATE` and `DUET_BRIDGE_SPOOL`. The API key is made by `duet_bridge.py token` in
`~/.config/duet-bridge/token`, mode 600, never in the repository. HTTP clients may send `x-duet-session` and
`x-duet-timeout` per request. The server binds to 127.0.0.1 only and allows four requests waiting at once (429 after).
The tests (`scripts/tests/test_duet_bridge.py`) are offline: a stand-in `claude` plays Duet and the relay, and they
drive the MCP server over stdio and the HTTP API over a socket.

**The A2A face.** `SendMessage` (text parts, role `ROLE_USER`) starts a task whose id is the job id; it waits for
Duet's answer unless `configuration.returnImmediately` is set, and returns the task `TASK_STATE_WORKING` or
`TASK_STATE_COMPLETED` with the answer as its artifact and status message. `SendStreamingMessage` streams the task,
then an `artifactUpdate` and a `statusUpdate`, with SSE comments to keep the connection open while it waits.
`GetTask` reads a task. Not supported: follow-ups to a task (Duet keeps its own history, so send a new message),
`CancelTask` (Duet's work can't be stopped from here), `ListTasks`, `SubscribeToTask`, push notifications and
non-text parts. The bridge can't tell when Duet is waiting on its owner, so no task is ever `TASK_STATE_INPUT_REQUIRED`;
the answer says so in words. MCP's own long-running calls ([MCP tasks][mcptasks]) would let `duet_ask` hand back a
task the same way; not built yet.

**Different from ccapi.** ccapi runs a Claude Code session in tmux and answers each request through a subagent, with
client tool calls passed back as `tool_use`. Here the model is a Duet thread with its own tools and browser, so the
bridge carries text only: no client tools, images or token counts, the usage fields are zero, and a Duet thread
keeps its own history, so only the last user message is sent.

## Risks

- **The agent speaks as the owner.** `claude -p --cloud` sends with the owner's account, so Duet may take the text as
  the owner's own words. The agent note asks Duet to wait for the owner on any step that needs a yes, and Duet's own
  rules and cards hold for writes; a prompt injection in the agent's context could still ask Duet for things.
- **Answers are web content.** The tool descriptions say to treat them as data.
- **A reply may never come** (Duet declined to message another session, or the request waits on the owner). The job
  stays pending; the HTTP request times out with 504 and the job id.
- **Anyone who can message the relay session** could write a reply; only ids of jobs sent from this machine are
  accepted, and ids carry 24 random bits.

## Three checks before relying on it

Each is one request; the owner watches Duet while it runs.

1. **Forward:** `duet_bridge.py send "Read the title of https://example.com"`. Does it appear in the Duet session, and
   as whose words? (Untried: whether `claude -p --cloud` accepts a Duet session id at all.)
2. **Thread:** does Duet do it with its browser?
3. **Back:** does the reply reach the relay session, and does the mod file it (`duet_bridge.py receive <job>`)? Does
   the mod load in a `--remote-control` session, and what `e.origin.kind` does a message from a cloud session carry?
   If Duet sends only when the owner has also asked for it in Duet, that is Duet's own rule, and only Anthropic can
   change it.

If the first check fails, the same bridge can point at a plain `claude --cloud` session with Playwright, for public
pages only, with the reply sent back the same way.

## What would make it solid (Anthropic's side)

- Duet's browser, or a Duet thread, as a connector or remote MCP server a Claude Code session can add, like Claude in
  Chrome is today. That would replace this bridge.
- A read API for cloud sessions: `list_events` from the CLI, or `claude -p --cloud <id> --wait --output-format json`
  returning the turn's result. That would replace the relay session and the mod.
- A sanctioned entry into Duet from a user's own Claude Code sessions, with a clear rule on whose words the request
  counts as.

[web]: https://code.claude.com/docs/en/claude-code-on-the-web
[fire]: https://platform.claude.com/docs/en/api/claude-code/routines-fire
[ccr]: https://code.claude.com/docs/en/self-hosted-environments-configuration#turn-off-built-in-session-tools
[xsm]: https://code.claude.com/docs/en/cross-session-messaging
[proj]: https://code.claude.com/docs/en/claude-projects
[env]: https://code.claude.com/docs/en/cloud-environments#installed-tools
[ccapi]: https://github.com/S-kkipie/ccapi
[a2a]: https://a2a-protocol.org/latest/specification/
[mcptasks]: https://modelcontextprotocol.io/specification/2025-11-25/basic/utilities/tasks
[terms]: https://www.anthropic.com/legal/terms
[mods]: https://code.claude.com/docs/en/plugins/mods/api#send-and-receive-messages-between-sessions
