# Substrate

The OpenReplicant parts working together: a compose file and their configuration, nothing else. It is also a system that Morphogen
maps, watches and improves ([below](#morphogen-looks-after-it)); you merge what it offers ([the plan](docs/replan-2026-12-18.md), S-312; [where the build stands](docs/replan-handoff.md);
[what the parts add up to](docs/the-whole.md)). It runs one assistant
for your software projects, on a model on your own machine.

- **[Cascode](https://github.com/OpenReplicant/Cascode)**, the core: the cascading agent loop, which answers from the
  cheapest thing that is sure (a cache, a rule, a skill) and asks a language model only when none is.
- **[Morphogen](https://github.com/OpenReplicant/Morphogen)**, at the top: it runs the Cascode loops as supervised cells, watches
  what the parts report, and turns what misses its target into a pull request with a measured change.
- **Cognee**, the memory, with **[Graphboard](https://github.com/OpenReplicant/Graphboard)**'s extractor, so that a small
  local model can build its graph.
- **Bifrost**, the gateway every model call goes through and is counted at, and **llama.cpp**, which runs the models.

Everything listens on 127.0.0.1 only. The stack that was driven by scripts (the agent in its container, the judge's
service, the desktop, the learners, the trials) is kept at the tag `archive/scripts-1`.

## Start

Needs Podman (or Docker: `CONTAINER_ENGINE`) with compose, git, curl, jq and an NVIDIA GPU.

    cp .env.example .env && chmod 600 .env   # then set LOCAL_LLM_MODELS_DIR, LOCAL_LLM_MODEL and its alias,
                                             # MEMORY_MODELS_DIR, EXTRACTOR_MODEL and EMBEDDER_MODEL
    scripts/up.sh                            # makes the secrets, builds four images the first time, starts it all
                                             # then http://127.0.0.1:8100/: sign in as owner, DESKTOP_PASSWORD
    scripts/assistant.sh                     # or write to the assistant in a terminal
    scripts/down.sh                          # stops it; data stays

When a default in `.env.example` changes, the next `scripts/up.sh` moves `.env` to it only where the value was still the old
default, and says so in one line per name. A value you chose, one that is empty and every secret are left as they are.

`scripts/up.sh decider` also starts the decision model, which nothing here asks yet. `scripts/logs.sh SERVICE`
shows a service's log. A second `scripts/up.sh` recreates only the services whose configuration changed. It does not
see an edit to `deploy/gateway/config.json`, `deploy/searxng/` or a collector's file in `deploy/assistant/`
(`collector*.yaml`, `trace-relay.yaml`): run `scripts/down.sh` first.

### The graph

[Graphboard](https://github.com/OpenReplicant/Graphboard) is our own graph on Postgres (S-341). It runs beside Cognee. Either can be
the assistant's memory (S-345): Cognee, unless `.env` has `ASSISTANT_MEMORY=graph`.

    scripts/up.sh graph          # the services graph and graph-db, built from Graphboard the first time
    scripts/graph-load.sh        # reads pull requests, DECISIONS.md and the assistant's log into it; again for what is new

It is the desktop's window "Graph"; its page and API are at http://127.0.0.1:8120/ (`GRAPH_PORT`), with `GRAPH_OWNER_KEY`
from `.env`. A plain `scripts/up.sh` does not start it, and does not move it to a new pin, unless it is the memory.

To make it the assistant's memory, set `ASSISTANT_MEMORY=graph` in `.env`, then

    scripts/up.sh                # gives the assistant a key of its own, for the board `conversations` only
    scripts/graph-load.sh log    # what was said until now

What is said is in both the ledger and the memory, so to go back, empty the setting and run `scripts/up.sh`: Cognee then lacks only what was said
in between.

### Notes about you

With `ASSISTANT_NOTES=on` (and the memory in the graph) the assistant may propose to remember something of you, such as "prefers answers: short" (S-351).
Five minutes after the last message a second loop reads what you wrote, with the local model only. Each note waits on the graph's page for your yes, and you
may change it first. What you said no to is not proposed again. The notes are on the board `people`. The assistant does not use them in its answers yet.

### The office

The assistant can look after a folder of papers, saved mails (.eml) and tables (.csv, .xlsx) (S-347). The folder is only read. What is in it is
kept in step with the graph's board `office`; what is late there, such as an invoice without a payment after 30 days, wakes the assistant, and it
proposes one thing: to wait until a day that somebody named, or a message that asks. Nothing is sent or changed: it waits on the graph's page for your yes.

    scripts/example-office.sh ~/office-example    # made-up papers, to try it with
    # in .env: OFFICE_DIR=/home/you/office-example
    scripts/up.sh

What is expected is in `deploy/assistant/expectations.json`, written for the example's two tables; for your own, copy it, name the copy in
`OFFICE_EXPECTS`, and write it as [Graphboard has it](https://github.com/OpenReplicant/Graphboard/blob/main/docs/spec.md#what-should-be-so-and-is-not).
Its decisions are in `office.jsonl` beside the assistant's ledger. Empty `OFFICE_DIR` and run `scripts/up.sh` to stop it; the board stays.

### A backup

    scripts/down.sh
    scripts/backup.sh /path/on/another/disk          # one dated file, encrypted; gpg asks for a passphrase
    scripts/backup.sh --restore FILE                 # puts it back, only where there is nothing yet

It holds Cognee's data, the assistant's ledgers, the graph (a `pg_dump`), your `agents/` and `.env`, with every key in it. The graph is put
back into a new volume only: `podman volume rm substrate_graph-data` first, if it is there. Without the passphrase the file cannot be
read, so keep that somewhere else. Old copies are yours to delete.

### Two ways to run Morphogen

Morphogen, with Cascode in it, is one Elixir release with its own Erlang. `MORPHOGEN_ON` in `.env` says where it runs;
the configuration is the same file, and everything else stays in containers.

| | `container` (the default) | `host` |
|---|---|---|
| Runs as | an Alpine container (70 MB), read-only | a unit of your own systemd, `substrate-morphogen` |
| Needs on your machine | nothing more | Elixir 1.18.4 on OTP 27.3.4 (`mix`) and systemd |
| The assistant's `read` tool is held by | the folders mounted into it; `.env` is not there | Cascode alone: this repository, less `.env`, `.git`, `.state` and the other names in `assistant.exs` |
| Traces reach it | on compose's network | through a small relay (`deploy/compose.host.yaml`) |

On the host it runs as you, with your files, so the container is the safer of the two. After changing `MORPHOGEN_ON`, run
`scripts/up.sh` again: it stops the one and starts the other.

### Morphogen looks after it

With `MORPHOGEN_MAINTAIN=on` in `.env`, `scripts/up.sh` also starts `morphogen maintain` (S-354), a unit of your own systemd,
`substrate-maintain`. Every half hour it takes one question a step further: an answer that took too long becomes a question; Claude Code proposes
changes to one part, within what the map (`catalog/`) lets change; that part's trial measures them (`questions/trials/`, on Kaggle);
what is better twice comes as a pull request. **It merges nothing**: you merge it, or close it, which is a no. After the merge, pull and run
`scripts/up.sh`; it then looks at how long look-ups take in use (`scripts/live.sh`), and offers to take the change back if they got slower.

It runs on this machine, not in Morphogen's container, which holds keys that the author has no need of. It needs `uv`, `git`, `gh` and `claude`,
signed in, for the trials `kaggle` ([trials/kaggle](trials/kaggle/README.md)), and in `morphogen.local.yaml`:

```yaml
maintain:
  work: ~/.local/share/substrate/assistant/work   # where Morphogen writes what missed its target
  author: claude                                  # asked once a day at most, on your subscription
  hide: [cases]                                   # what the author is not given
  trials: sh trials/kaggle/push.sh
  live: sh scripts/live.sh
  dir: .state/maintain
```

Where its questions stand is a page at `http://127.0.0.1:4322` (`PAGE_PORT`; any name, and `DESKTOP_PASSWORD`): what waits for your yes, what was
tried and what came of it. It only shows. `scripts/logs.sh maintain` has the log. So far two parts can be improved this way: the reader (its words in
`deploy/assistant/reader.md`, its settings in `deploy/assistant/settings.json`), and what the assistant is told of it, by which it hands over. How far
each setting may go is in `catalog/assistant.yaml`.

## The assistant

Configuration only (`deploy/assistant/assistant.exs`, its words in `deploy/assistant/prompt.md`, `deploy/recipes.json`): a Cascode loop, `assistant`, that
talks with you and hands everything else to sub-agents: `reader` looks things up in memory and files, `coder` changes code,
`researcher` searches the web when that is on (S-331). Its only other tool, `file_gap`, notes something it was missing.
What memory holds near a message comes with it, and answers are remembered after five idle minutes, unless you marked
them Bad (S-326). The assistant and `reader` think briefly before they answer (S-334); `coder` and `researcher` think as
they otherwise would (S-325).

**The desktop** (S-329) is at http://127.0.0.1:8100/ (`DESKTOP_PORT`): [Viewspace](https://github.com/OpenReplicant/Viewspace)'s
page, with three windows: the assistant's page, Cognee's own with the graph of what it remembers, and the graph's (once started). A first
visit opens the assistant beside what holds its memory; "Default layout" in the Start menu goes back to that. You sign
in once, as `owner`, with `DESKTOP_PASSWORD` from `.env`, and the first two let you in. The graph asks once more, for `owner` and
`GRAPH_OWNER_KEY`, and then for 30 days no more.

**The assistant's page** is in it, and alone at http://127.0.0.1:8092/ (`ASSISTANT_PORT`, the same sign-in). It is
[Cascode](https://github.com/OpenReplicant/Cascode)'s own (S-332), with three views: the conversation, with each step as it
happens and the answer as it is written; one run as a tree, with the time and tokens of each step; and the decisions, with
Good and Bad for each. Say something while it works and it stops and takes that instead (the page's "Interrupting" panel
can change that). The tools named in `ASSISTANT_ASK` wait there for your yes. In a terminal, the same conversation:

    scripts/assistant.sh                 # a conversation; /good and /bad say how the last answer did
    scripts/assistant.sh "a question"    # one message
    scripts/logs.sh morphogen            # what Morphogen reports, e.g. that most model requests fail

- **What it can do:** read this project's docs, scripts and repositories, remember, and have code changed by its coder. It
  cannot change your files or run a command, and it uses the web only when you let it.
- **The web** (S-328) is off until you set `ASSISTANT_WEB=on` in `.env` and run `scripts/up.sh`. Then the `researcher` may
  search, through a [SearXNG](https://docs.searxng.org) of your own, and read public pages, and answers with its sources.
  What it searches for reaches public search engines and sites, from your address. It sees only the question the assistant
  gives it, never your files, memory or messages; but the assistant writes that question, and it has seen them. To read
  each search before it goes, put `web_search` and `web_fetch` in `ASSISTANT_ASK`, and say yes on the page.
- **The coder** (S-327) is Qwen Code with its own tools, in a container that reaches only the gateway. It works in copies of
  what is committed here and in `repos/`, can run the shell and Elixir tests there, and hands back a patch; one job at a
  time, some minutes each. `scripts/changes.sh` lists the patches; `scripts/changes.sh N` shows one and, on your yes, puts it
  on a new local branch `coder/N`. Nothing is pushed, and your checkout stays as it is.
- **Private:** every message counts as private, so no model but the one on this machine sees it. The gateway holds its key to
  that model too. Only [open look-ups](#open-look-ups) change that, and only for a conversation you mark.
- **The record:** the ledger in `ASSISTANT_HOME` (default `~/.local/share/substrate/assistant`) holds every message, each
  step, what it took and your word on it.

## Yours

`PERSON` in `.env` is your name, as the assistant and its memory have it (empty: "the user"). `PERSON_ABOUT` is an optional line that
it is told after your name, such as `builds these projects`. For an agent of your own, write one file, [agents/NAME.md](agents/README.md), and run `scripts/up.sh`.

## Open look-ups

Off unless `.env` has `ASSISTANT_OUTSIDE` (`claude`, `nvidia` or both) and `ASSISTANT_PUBLIC_DIR`. Then a conversation that you mark as
**Project work** on the assistant's page, before its first message, may hand a question to a model outside this machine. A program
(Cascode's labels) decides what may go, by where it came from: once anything private is read (memory, a file, the coder's report) the
conversation is private until a new one. The model outside gets the brief and reads `ASSISTANT_PUBLIC_DIR`, never the conversation.

- **What you put in it is what may leave.** Clone public repositories into a folder of its own; a working copy may hold files that are
  not committed. What you type in a marked conversation counts as open, and the brief is written by the local model, which has your
  messages and its own instructions (your name is in them): no program reads the brief for private things. To see each before it goes,
  set `ASSISTANT_ASK=delegate`. The ledger lists what went (entries `sent`).
- **claude**: Claude Haiku through your own signed-in Claude Code, unchanged, with `MORPHOGEN_ON=host`. It needs
  `npm install -g @agentclientprotocol/claude-agent-acp@0.119.2`. It does not work in the container: that would need Node, Claude Code
  and the adapter in Morphogen's image, and a sign-in of its own there (`claude` login or a token from `claude setup-token`); a login is
  never copied in.
- **nvidia**: a free hosted model (`ASSISTANT_NIM_MODEL`), through the gateway's open key. NVIDIA's terms allow trials only, not
  production, forbid personal and confidential data, and let NVIDIA use what is sent to improve its models.
- With the memory in the graph, a marked conversation is reminded only from the board `projects`, and only once you set its visibility
  to `public` on the graph's page. With Cognee it gets no reminder.
- With it on, the web `researcher` is refused in conversations you have not marked, since what it searches for leaves this machine.

## What is here

- `deploy/compose.yaml`: the services. `deploy/gateway/config.json`: the gateway's providers and its three callers.
  `deploy/coder/`, `deploy/cognee/`, `deploy/desktop/` and `deploy/local-llm/`: the images with a file here; Morphogen's and the graph's two are
  built from their own repositories' files.
- `repos.yaml`: every part pinned to a commit; moving a pin makes a new image at the next start.
- `scripts/`: shell only. `test.sh` runs the offline tests (no stack, no keys).
- `cases/triage/`: made-up messages with the right decision for each, for judging a classifier later (step 10). The
  assistant cannot read them.
- `DECISIONS.md`: every default and why (append-only). [docs/earlier/](docs/earlier/) holds what described the parts as
  they were before the plan.

Apache-2.0 licensed (`LICENSE`).
