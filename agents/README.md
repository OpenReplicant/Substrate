# Agents of your own

A file here is one more sub-agent of the assistant, beside `reader`, `coder` and `researcher`. Write `agents/NAME.md`, run
`scripts/up.sh`, and the assistant can hand work to it. No Elixir is needed. Nothing ships here but this file, so an update
never touches yours.

The form is that of [Claude Code's sub-agents](https://code.claude.com/docs/en/sub-agents): fields between two lines of
`---`, then the prompt. For example `agents/release-notes.md`:

```markdown
---
name: release-notes
description: writes release notes for one of the repositories, from its CHANGELOG.md and DECISIONS.md. Say which one, and since when
tools: read
---
You write release notes for {person}. Find the repository's CHANGELOG.md, and DECISIONS.md where it has one, and read what is
newer than what the brief says. Answer with at most ten lines, the changes a user would notice first, each with the file it
is from. Say when the files do not tell.
```

Then ask: "Have release-notes tell me what is new in Cascode since October."

## The fields

Only these four. Anything else stops the assistant from starting, with a message that names the file.

| Field | | |
|---|---|---|
| `name` | needed | small letters, digits, `-` and `_`; not `reader`, `coder`, `researcher`, `claude` or `nvidia` |
| `description` | needed | the assistant chooses an agent by this: what it does, and what to tell it |
| `tools` | | a list with commas; without it, `read, recall` |
| `model` | | leave it out, or `inherit`: an agent runs on the model on this machine |

Each field is on one line. Lists and text over several lines, as YAML has them, are not read. `{person}` in the description
or the prompt stands for `PERSON` of `.env`.

| Tool | Claude Code's names for it | What it does |
|---|---|---|
| `read` | `Read`, `Grep`, `Glob` | reads and searches the folders that `reader` reads; read only |
| `recall` | | searches the assistant's memory |
| `web_search` | `WebSearch` | searches the web |
| `web_fetch` | `WebFetch` | reads a web page |

Every agent also has `file_gap`, which notes something it was missing.

The two web tools need `ASSISTANT_WEB=on`, and an agent that has one may have no `read` and no `recall`: what it searches for
leaves this machine, so it is given nothing but the brief the assistant writes (as `researcher`). `ASSISTANT_ASK=delegate` in
`.env` shows you each brief before it goes.

## What an agent gets

It sees only the brief, not the conversation. It has 8 calls of the model, the last one to report, at most 300,000 tokens
(400,000 with the web) and 15 minutes. These are fixed. The machine's model answers one request at a time, so the assistant
waits meanwhile.

`scripts/up.sh` starts the assistant anew when a file here changed. If it stops there, `scripts/logs.sh morphogen` says which
file is wrong and why. `scripts/backup.sh` copies your agents, and `--restore` puts back those that are not here.
