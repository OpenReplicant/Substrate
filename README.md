# Substrate

The first demo of the OpenReplicant parts working together: a compose file and their configuration, nothing else
([the plan](docs/replan-2026-12-18.md), S-312; [where the build stands](docs/replan-handoff.md)). It runs one assistant
for your software projects, on a model on your own machine.

- **[Cascode](https://github.com/OpenReplicant/Cascode)**, the core: the cascading agent loop, which answers from the
  cheapest thing that is sure (a cache, a rule, a skill) and asks a language model only when none is.
- **[Morphogen](https://github.com/OpenReplicant/Morphogen)** runs the Cascode loops as supervised cells and watches
  what the parts report. Later it judges and grows them.
- **[Graphboard](https://github.com/OpenReplicant/Graphboard)**'s plugins for **Cognee**, the memory.
- **Bifrost**, the gateway every model call goes through and is counted at, and **llama.cpp**, which runs the models.

Everything listens on 127.0.0.1 only. The stack that was driven by scripts (the agent in its container, the judge's
service, the desktop, the learners, the trials) is kept at the tag `archive/scripts-1`.

## Start

Needs Podman (or Docker: `CONTAINER_ENGINE`) with compose, git, curl, jq and an NVIDIA GPU.

    cp .env.example .env && chmod 600 .env   # then set LOCAL_LLM_MODELS_DIR, LOCAL_LLM_MODEL and its alias,
                                             # MEMORY_MODELS_DIR, EXTRACTOR_MODEL and EMBEDDER_MODEL
    scripts/up.sh                            # makes the secrets, builds five images the first time, starts it all
                                             # then http://127.0.0.1:8100/: sign in as owner, VIEWSPACE_APP_PASSWORD
    scripts/assistant.sh                     # or write to the assistant in a terminal
    scripts/down.sh                          # stops it; data stays

`scripts/up.sh decider` also starts the decision model, which nothing here asks yet. `scripts/logs.sh SERVICE`
shows a service's log. A second `scripts/up.sh` leaves what runs alone, so after editing a file in
`deploy/`, run `scripts/down.sh` first.

### A backup

    scripts/down.sh
    scripts/backup.sh /path/on/another/disk          # one dated file, encrypted; gpg asks for a passphrase
    scripts/backup.sh --restore FILE                 # puts it back, only where there is nothing yet

It holds Cognee's data, the assistant's ledgers and `.env`, with every key in it. Without the passphrase the file cannot be
read, so keep that somewhere else. Old copies are yours to delete.

### Two ways to run Morphogen

Morphogen, with Cascode in it, is one Elixir release with its own Erlang. `MORPHOGEN_ON` in `.env` says where it runs;
the configuration is the same file, and everything else stays in containers.

| | `container` (the default) | `host` |
|---|---|---|
| Runs as | an Alpine container (58 MB), read-only | a unit of your own systemd, `substrate-morphogen` |
| Needs on your machine | nothing more | Elixir 1.18.4 on OTP 27.3.4 (`mix`) and systemd |
| The assistant's `read` tool is held by | the folders mounted into it; `.env` is not there | Cascode alone: this repository, less `.env`, `.git`, `.state` and the other names in `assistant.exs` |
| Traces reach it | on compose's network | through a small relay (`deploy/compose.host.yaml`) |

On the host it runs as you, with your files, so the container is the safer of the two. After changing `MORPHOGEN_ON`, run
`scripts/up.sh` again: it stops the one and starts the other.

## The assistant

Configuration only (`deploy/assistant/assistant.exs`, `deploy/recipes.json`): a Cascode loop, `assistant`, that
talks with you and hands everything else to sub-agents: `reader` looks things up in memory and files, `coder` changes code,
`researcher` searches the web when that is on (S-331). It has no other tools. What memory holds near a message comes with
it, and answers are remembered after five idle minutes, unless you marked them Bad (S-326). The model answers without
thinking first; `coder` and `researcher` think (S-325). With `ASSISTANT_TRIAGE=on` a second loop, `triage`, first says
which class of task a message is, and the class picks the recipe; it takes the model a turn before each answer.

**The desktop** (S-329) is at http://127.0.0.1:8100/ (`DESKTOP_PORT`): [Viewspace](https://github.com/OpenReplicant/Viewspace)'s
page, with two windows, the chat and Cognee's own page with the graph of what it remembers. You sign in once, as `owner`, with
`VIEWSPACE_APP_PASSWORD` from `.env`, and both windows let you in.

**The chat window** is in it, and alone at http://127.0.0.1:8110/ (any name, the same password). It shows
each step as it happens, and the answer as it is written. Say something while it works and it stops and takes that instead. The tools named in
`ASSISTANT_ASK` wait there for your yes. In a terminal:

    scripts/assistant.sh                 # a conversation; /good and /bad say how the last answer did
    scripts/assistant.sh "a question"    # one message
    scripts/logs.sh morphogen            # what Morphogen reports, e.g. that most model requests fail

- **What it can do:** read this project's docs, scripts and repositories, remember, and have code changed by its coder. It
  cannot change your files or run a command, and it uses the web only when you let it.
- **The web** (S-328) is off until you set `ASSISTANT_WEB=on` in `.env` and run `scripts/up.sh`. Then the `researcher` may
  search, through a [SearXNG](https://docs.searxng.org) of your own, and read public pages, and answers with its sources.
  What it searches for reaches public search engines and sites, from your address. It sees only the question the assistant
  gives it, never your files, memory or messages; but the assistant writes that question, and it has seen them. To read
  each search before it goes, put `web_search` and `web_fetch` in `ASSISTANT_ASK`, and say yes in the chat window.
- **The coder** (S-327) is Qwen Code with its own tools, in a container that reaches only the gateway. It works in copies of
  what is committed here and in `repos/`, can run the shell and Elixir tests there, and hands back a patch; one job at a
  time, some minutes each. `scripts/changes.sh` lists the patches; `scripts/changes.sh N` shows one and, on your yes, puts it
  on a new local branch `coder/N`. Nothing is pushed, and your checkout stays as it is.
- **Private:** every message counts as private, so no model but the one on this machine sees it. The gateway holds its key to
  that model too.
- **Routing** (with `ASSISTANT_TRIAGE=on`) starts blank: the model sorts each message until you correct it. A message you corrected is sorted from
  memory the next time, without the model. `/class` in the terminal does that, or the list under each answer.
- **The record:** the ledgers in `ASSISTANT_HOME` (default `~/.local/share/substrate/assistant`) hold the class, recipe,
  cost, time and result of every message.

## What is here

- `deploy/compose.yaml`: the services. `deploy/gateway/config.json`: the gateway's providers and its three callers.
  `deploy/coder/`, `deploy/cognee/`, `deploy/desktop/`, `deploy/morphogen/` and `deploy/viewspace/`: the five images built
  here.
- `repos.yaml`: every part pinned to a commit; moving a pin makes a new image at the next start.
- `scripts/`: shell only. `test.sh` runs the offline tests (no stack, no keys).
- `cases/triage/`: made-up messages with the right decision for each, for judging the `triage` cell later (step 10). The
  assistant cannot read them.
- `DECISIONS.md`: every default and why (append-only). [docs/composition.md](docs/composition.md) describes the parts as
  they were before the plan.

Apache-2.0 licensed (`LICENSE`).
