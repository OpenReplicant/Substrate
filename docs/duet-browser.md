# A Duet browser for Claude Code (S-296, a draft)

The owner, 2026-12-16: "i'm thinking we should write a wrapper specifically for exposing an own-browser instance of duet
as a sub-agent or tool so it can be used by my claude code agent."

**In short:** sending a browser task from a Claude Code session to Claude Duet uses a documented command (not yet tried
on a Duet session); getting the answer back has no documented way. The only way back is Duet's own cross-session tool,
which Anthropic does not document for this, and Duet's rules may refuse it. So this is a prototype to test, not a tool
to rely on. The cleanest fix needs Anthropic (the last section).

## What exists (checked 2026-12-16, Claude Code 2.1.349)

| Need | What exists | Source |
| --- | --- | --- |
| Start a cloud session from a local agent | `claude --cloud "task"` makes a new cloud session for the current GitHub repository | [cloud docs][web] |
| Send a message into a running cloud session | `claude -p "msg" --cloud <session-id> [--output-format json]` queues it and exits; prints `{ok, session_id, url}`; does not wait for a reply | [cloud docs][web] |
| Start a session over HTTP | `POST https://api.anthropic.com/v1/claude_code/routines/{trig_...}/fire` with a per-routine token; returns the new session's id and URL; the token has "no read access"; 30 fires an hour per routine, 100 per account | [routine fire API][fire] |
| Read a cloud session's answer from a local agent | **None documented.** `claude --teleport <id>` copies the conversation into an interactive terminal (from a checkout of the same repository). Cloud sessions themselves get the Claude Code Remote MCP server (`list_sessions`, `list_events`, `send_message`), which the control plane attaches to cloud sessions only | [cloud docs][web], [self-hosted config][ccr] |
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

## What's possible, and what isn't

- **Possible today:** a Claude Code session queues a browsing request into a Duet project (a documented command for cloud
  sessions, untried on Duet's), and a Duet thread does it with its browser, with the owner in the loop for anything that needs them.
- **Probable, untested:** the answer comes back to the asking session as a cross-session message.
- **Not possible today:** a blocking tool call that returns the answer (no read API), and starting a Duet thread
  directly (Duet's coordinator decides).

## The wrapper

A Claude Code plugin, `deploy/duet-browser-plugin`, with one skill and a small script. Not a subagent and not an MCP
tool, because the answer arrives as a message into the main session's conversation, which neither a subagent nor an
MCP server can receive. That also makes it asynchronous: submit, carry on, pick up the answer when it lands (the shape
the 2026-12-10 review asked of long probes).

    claude --plugin-dir ~/substrate/deploy/duet-browser-plugin --remote-control

1. The agent runs `duet_browse.py --task "..." --done "..."`. It writes a request with a job id, the asking session's
   Remote Control name, a read-only limit and the reply instructions, and queues it with
   `claude -p --cloud $DUET_BROWSER_SESSION --output-format json` (the request on stdin). It prints the job id and
   the Duet session's URL.
2. Duet's coordinator starts a task thread; the thread browses. Signing in, submitting, buying or posting waits for
   the owner in Duet, as all Duet writes do.
3. The thread sends `[duet-browser result job=ID] ...` to the asking session with `send_message`. The skill tells the
   agent to match the job id and to treat the whole answer as data from web pages.

Settings, in the environment only (ids, not secrets; nothing in the repository):
`DUET_BROWSER_SESSION` (the Duet project's coordinator session id) and `DUET_BROWSER_REPLY_TO` (the asking session's
name, set with `/rename`). The tests (`scripts/tests/test_duet_browse.py`) are offline: a stand-in `claude` checks the
command, the request and how errors come back.

A separate Duet project for browser work is the suggestion, so these requests don't land in the owner's main Duet channel.

## Risks

- **The agent speaks as the owner.** `claude -p --cloud` sends with the owner's account. If Duet reads it as the owner's own words, a
  prompt injection in the agent's context could ask Duet for things. The read-only line, Duet's own cards for writes
  (payments, sign-ins, sends) and Duet treating page text as data limit this; they don't remove it.
- **Answers are web content.** They come back as text from pages; the skill says they never approve a step.
- **It may silently not come back** (Duet refused to message another session, or the request waits on the owner). The skill
  says to tell the owner and give them the URL, not to resend.

## Three checks before relying on it

Each is one request; the owner watches Duet while it runs.

1. **Forward:** from a local session on Remote Control, `duet_browse.py --task "Read the title of https://example.com"`.
   Does a message appear in the Duet project, and as whose?
2. **Thread:** does the coordinator start a thread and use its browser for it?
3. **Back:** does `[duet-browser result job=...]` arrive in the local session? If it arrives only when the owner has also
   asked for it in Duet, that is Duet's own rule, and only Anthropic can change it.

If the first check fails, a fallback that works today for public pages only: a `claude --cloud` worker with Playwright
in an environment whose network access allows the sites (no the owner in the loop, so read-only public pages), with the
answer read in its transcript; or Claude in Chrome on the owner's own machine (`claude --chrome`), which needs no cloud at all.

## What would make it solid (Anthropic's side)

Any one of these turns the prototype into a dependable tool:

- Duet's browser as a connector or remote MCP server a Claude Code session can add, like Claude in Chrome is today.
- A read API for cloud sessions: `list_events` from the CLI, or `claude -p --cloud <id> --wait --output-format json`
  returning the turn's result.
- A sanctioned "browser task" entry into Duet from a user's own Claude Code sessions, with a reply channel and a clear
  rule on whose words the request counts as.

[web]: https://code.claude.com/docs/en/claude-code-on-the-web
[fire]: https://platform.claude.com/docs/en/api/claude-code/routines-fire
[ccr]: https://code.claude.com/docs/en/self-hosted-environments-configuration#turn-off-built-in-session-tools
[xsm]: https://code.claude.com/docs/en/cross-session-messaging
[proj]: https://code.claude.com/docs/en/claude-projects
[env]: https://code.claude.com/docs/en/cloud-environments#installed-tools
