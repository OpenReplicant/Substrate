# Using it

What the parts do once [the first start](start.md) is done, and what can be switched on.

## The assistant

Configuration only (`deploy/assistant/assistant.exs`, its words in `deploy/assistant/prompt.md`, `deploy/recipes.json`): a Cascode loop, `assistant`, that
talks with you and hands everything else to sub-agents: `reader` looks things up in memory and files, `coder` changes code,
`researcher` searches the web when that is on (S-331). Its only other tool, `file_gap`, notes something it was missing.
What memory holds near a message comes with it, and each answer is remembered two seconds after it (S-391), and forgotten when you mark
it Bad (S-326). The assistant and `reader` think briefly before they answer (S-334); `coder` and `researcher` think as
they otherwise would (S-325).

**The desktop** (S-329) is at http://127.0.0.1:8100/ (`DESKTOP_PORT`): [Viewspace](https://github.com/OpenReplicant/Viewspace)'s
page, with a window for each project, by its name: Cascode (the assistant), Morphogen (the lab), Graphboard (the graph), and
Bifrost, the model gateway: which models there are, and every call with its time and tokens (never what was said). A change made there lasts until the
gateway starts again; to keep one, change `deploy/gateway/config.json`.
The windows are tabs in the bar on top, beside Start; drag one by its tab, or float it and drop it at an edge, to have
several in sight. A first visit opens the assistant beside what holds its memory; "Default layout" in the Start menu goes back to that. You sign
in once, as `owner`, with `DESKTOP_PASSWORD` from `.env`, and every window lets you in. Opened by its own address, the graph asks for `owner` and
`GRAPH_OWNER_KEY`. A browser sends the cookies of these sign-ins to every program that listens on 127.0.0.1, whatever its port, so do not open
a page of a program that you do not trust there while you are signed in.

**The assistant's page** is the window "Cascode", and alone at http://127.0.0.1:8092/ (`ASSISTANT_PORT`, the same sign-in). It is
[Cascode](https://github.com/OpenReplicant/Cascode)'s own (S-332), with three views: the conversation, with each step as it
happens and the answer as it is written; one run as a tree, with the time and tokens of each step; and the decisions, with
Good and Bad for each. Say something while it works and it stops and takes that instead (the page's "Interrupting" panel
can change that). The tools named in `ASSISTANT_ASK` wait there for your yes. In a terminal, the same conversation:

    scripts/assistant.sh                 # a conversation; /good and /bad say how the last answer did
    scripts/assistant.sh "a question"    # one message
    scripts/logs.sh morphogen            # what Morphogen reports, e.g. that most model requests fail

- **Its design** is under "Design" on that page (S-379): what it senses, its rules and skills, and what it may do, as a map with how many of
  the last messages went where. Change a part by hand or ask for a change in words; the model on this machine makes a draft, you see what is
  different, and save it. A rule answers at once, before the model. It is the file `deploy/environments/assistant.json`, so git shows what you changed. The
  model's words, tools and helpers stay in the files named above.
- **What it can do:** read this project's docs, scripts and repositories, remember, and have code changed by its coder. It
  cannot change your files or run a command, and it uses the web only when you let it.
- **The web** (S-328) is off until you set `ASSISTANT_WEB=on` in `.env` and run `scripts/up.sh`. Then the `researcher` may
  search, through a [SearXNG](https://docs.searxng.org) of your own, and read public pages, and answers with its sources.
  What it searches for reaches public search engines and sites, from your address. It sees only the question the assistant
  gives it, never your files, memory or messages; but the assistant writes that question, and it has seen them. So
  each search and each page waits for your yes on the assistant's page. To let them go by themselves, empty `ASSISTANT_ASK`.
- **The coder** (S-327) is Qwen Code with its own tools, in a container that reaches only the gateway. It works in copies of
  what is committed here and in `repos/`, can run the shell and Elixir tests there, and hands back a patch; one job at a
  time, some minutes each. `scripts/changes.sh` lists the patches; `scripts/changes.sh N` shows one and, on your yes, puts it
  on a new local branch `coder/N`. Nothing is pushed, and your checkout stays as it is.
- **Private:** every message counts as private, so no model but the one on this machine sees it. The gateway holds its key to
  that model too. Only [open look-ups](#open-look-ups) change that, and only for a conversation you mark.
- **The record:** the ledger in `ASSISTANT_HOME` (default `~/.local/share/substrate/assistant`) holds every message, each
  step, what it took and your word on it.

## Off the record

**Off the record** on the assistant's page begins a conversation beside the one that is kept. It is in no ledger and no memory, only the model on
this machine answers, and the assistant can look things up in your files and its memory but not on the web, and can write nothing. It is
gone when you go back, close the page or lose the connection. The gateway still counts the call (when, which model, how many tokens), without
its text.

## Which model answers

**Settings** on the assistant's page lists the models that the gateway has. One outside this machine answers only in a conversation marked as
**Project work**, which needs `ASSISTANT_OUTSIDE=models` in `.env` (or [open look-ups](#open-look-ups), which allow it too); everywhere else the model of this machine answers, whatever is chosen. A chosen
model outside gets the whole of that conversation and the assistant's instructions, with your name in them (`PERSON`, `PERSON_ABOUT`), but
neither your files nor its memory. The terms of NVIDIA's free models, below, hold for this too.
**Claude, through your own subscription**, is listed once `.env` has `CLAUDE_CODE_OAUTH_TOKEN`: run `claude setup-token` on your machine, sign in,
and put there what it prints. A container of its own then runs the real Claude Code for each request; nothing else here sees that token. It is
for you alone (Anthropic does not let anyone offer their subscription to others), it counts towards your plan's limits, and a long conversation
may cost more of them than in Claude Code itself.
OpenRouter's free ones are listed by themselves once `OPENROUTER_API_KEY` is set; who serves one may keep what is sent and train on it.

## What strangers wrote

What the researcher finds on the web was written by strangers, and may hold orders meant for the assistant. So once it has read any, whatever acts or
sends something out of this machine waits for your yes on the page, which says why, until you begin a new conversation. Its answers then have no
pictures, and no address but those that you or a page gave.

## Open look-ups

Off unless `.env` has `ASSISTANT_OUTSIDE` (`claude`, `nvidia` or both) and `ASSISTANT_PUBLIC_DIR`. Then a conversation that you mark as
**Project work** on the assistant's page, before its first message, may hand a question to a model outside this machine. A program
(Cascode's labels) decides what may go, by where it came from: once anything private is read (memory, a file, the coder's report) the
conversation is private until a new one. The model outside gets the brief and reads `ASSISTANT_PUBLIC_DIR`, never the conversation, unless you [chose it to answer](#which-model-answers).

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
- A marked conversation is reminded only from the board `projects`, and only once you set its visibility
  to `public` on the graph's page.
- With it on, the web `researcher` is refused in conversations you have not marked, since what it searches for leaves this machine.

## The graph

[Graphboard](https://github.com/OpenReplicant/Graphboard) is the assistant's memory, and a graph of whatever else you load into it. Its page is the
desktop's window "Graphboard", or http://127.0.0.1:8120/ (`GRAPH_PORT`), with `GRAPH_OWNER_KEY` from `.env`.

    scripts/graph-load.sh        # reads pull requests, DECISIONS.md, the assistant's log and what was read in papers into it; again for what is new

The board `stack` is this stack itself (S-368): its parts and what needs what, from the map that `morphogen maintain` writes. The assistant's
program tells it every 15 seconds which of them work, and the graph counts how often a stop really took the others with it.

    scripts/what-stops.sh graph-db    # what would stop too, and how likely; nothing is stopped

## Good and Bad

Both are counted. More than two answers in a week that you called Bad are a missed target, `wrong-answers`, and `morphogen maintain` then
looks for a change to what the assistant is told that gets more of the practice look-ups right. It never sees the answers themselves: they are private.

## Notes about you

With `ASSISTANT_NOTES=on` the assistant may propose to remember something of you, such as "prefers answers: short" (S-351).
Five minutes after the last message a second loop reads what you wrote, with the local model only. Each note waits on the graph's page for your yes, and you
may change it first. What you said no to is not proposed again. The notes are on the board `people`. The assistant does not use them in its answers yet.

## The office

The assistant can look after a folder of papers, saved mails (.eml) and tables (.csv, .xlsx) (S-347). The folder is only read. What is in it is
kept in step with the graph's board `office`; what is late there, such as an invoice without a payment after 30 days, wakes the assistant, and it
proposes one thing: to wait until a day that somebody named, or a message that asks. Nothing is sent or changed: it waits on the graph's page for your yes.

    scripts/example-office.sh ~/office-example    # made-up papers, to try it with
    # in .env: OFFICE_DIR=/home/you/office-example
    scripts/up.sh

What is expected is in `deploy/assistant/expectations.json`, written for the example's two tables; for your own, copy it, name the copy in
`OFFICE_EXPECTS`, and write it as [Graphboard has it](https://github.com/OpenReplicant/Graphboard/blob/main/docs/spec.md#what-should-be-so-and-is-not).
Its decisions are in `office.jsonl` beside the assistant's ledger. Empty `OFFICE_DIR` and run `scripts/up.sh` to stop it; the board stays.

## Today

The first page of the window "Cascode" (S-388): what waits for your yes, in the assistant, the graph and the lab, each a link to where you give it; what went wrong; what
the project manager or the office last said by itself; and below, each environment. It is looked at again every half minute.

## The project manager

Name your projects in `.env`, such as `PROJECTS=website, ann/shop`, and run `scripts/up.sh` (S-387). A second page of the assistant, "Project manager" under "Today",
then looks at them at 8:30 on working days and says what is late, what waits for you and what to begin with. Tell it what is to be done, and it
proposes a to-do. Nothing is written before your yes on the graph's page. It knows what is on the graph's board `projects`: the to-dos, and what `scripts/graph-load.sh` read
there last (merged pull requests and decisions). Of a project written `OWNER/NAME` it also asks GitHub what is open now and what was merged in the last seven days
(S-392), and a pull request that is ready is on the page Today. That is for public repositories, without a key: GitHub then answers 60 questions an hour, so what you see
may be ten minutes old, and thirty for what was merged. A private one needs a key, which there is no place for yet. Its time, its days and its words are on its page `Design` and in `deploy/assistant/projects.md`.
Its decisions are in `projects.jsonl` beside the assistant's ledger.

## The graphics card

The chat model keeps the graphics card while it runs, about 7 of 8 GB with the settings here. With `LOCAL_LLM_IDLE_MIN=30` in `.env` and `scripts/up.sh` it leaves the
card when nobody has used it for 30 minutes, and the next question starts it again (S-393). Here that took 4 to 14 seconds with the answer; it takes longer when other
programs have pushed the model's file out of memory. What it had read of a conversation is read again.

    scripts/gpu.sh          # who has the card
    scripts/gpu.sh take     # it is yours, for a game or a program of your own; the assistant says so when it is asked
    scripts/gpu.sh give     # and back
    scripts/gpu.sh free     # the model leaves now; the next question starts it

It is off by default, as Morphogen needs a way to Podman for it. It gets the least: a filter (`engine`) that can look at, start and stop the model's container and nothing
else. It needs Podman without root, and Morphogen in its container.

A container of your own can take turns with the chat model: a file in `services/`, see [there](../services/README.md) (S-398).

## A backup

    scripts/down.sh
    scripts/backup.sh /path/on/another/disk          # one dated file, encrypted; gpg asks for a passphrase
    scripts/backup.sh --restore FILE                 # puts it back, only where there is nothing yet

It holds the assistant's ledgers, the graph (a `pg_dump`), your `agents/`, `services/` and `.env`, with every key in it. The graph is put
back into a new volume only: `podman volume rm substrate_graph-data` (or `docker volume rm ...`) first, if it is there. Without the passphrase the file cannot be
read, so keep that somewhere else. Old copies are yours to delete.

## Two ways to run Morphogen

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

## Morphogen looks after it

With `MORPHOGEN_MAINTAIN=on` in `.env`, `scripts/up.sh` also starts `morphogen maintain` (S-354), a unit of your own systemd,
`substrate-maintain`. Every half hour it takes one question a step further: an answer that took too long becomes a question; Claude Code proposes
changes to one part, within what the map (`catalog/`) lets change; that part's trial measures them (`questions/trials/`: what asks a language model on Kaggle, what memory brings back here, in a minute);
what is better twice comes as a pull request. **It merges nothing**: you merge it, or close it, which is a no. After the merge, pull and run
`scripts/up.sh`; it then looks at how long look-ups take in use (`scripts/live.sh`), and offers to take the change back if they got slower.

It runs on this machine, not in Morphogen's container, which holds keys that the author has no need of. It needs `uv`, `git`, `gh` and `claude`,
signed in, for the trials `kaggle` ([trials/kaggle](../trials/kaggle/README.md)), and in `morphogen.local.yaml`:

```yaml
maintain:
  work: ~/.local/share/substrate/assistant/work   # where Morphogen writes what missed its target
  author: claude                                  # asked once a day at most, on your subscription
  hide: [cases]                                   # what the author is not given
  trials: sh trials/run.sh
  live: sh scripts/live.sh
  dir: .state/maintain
```

**The lab** is the desktop's window "Morphogen", or http://127.0.0.1:4322 (`PAGE_PORT`; any name, and `DESKTOP_PASSWORD`): the system's map, what runs now and how it is, every
setting that may change, what is in trial, what waits for your yes, what was tried and what came of it. It only shows. `scripts/logs.sh maintain` has the log. So far these parts can be improved this way: what memory brings back (how much, and how the graph ranks it); the reader (its words in
`deploy/assistant/reader.md`, its settings in `deploy/assistant/settings.json`), and what the assistant is told of it, by which it hands over. How far
each setting may go is in `catalog/assistant.yaml`.

## A small model for one decision

`morphogen distill next . NAME` leads through handing one decision to something smaller and faster; `distill/` has those of this stack. The first one reads what memory
brings back once more, beside the question. To have it, put a reranker as a GGUF file into `MEMORY_MODELS_DIR`, name it in `GRADER_MODEL` (`.env`), set
`memory.graph.ranking.graded` to 30 in `deploy/assistant/settings.json`, and run `scripts/up.sh`. More of what is needed arrives, and each message is a little longer (S-396).

## Papers

Morphogen can look through new papers each day for what this system still asks, and try here what they claim. It is off, since a model reads them; to turn it
on, put `research: {papers: 3, usd: 2}` under `maintain:` in `morphogen.local.yaml`. The lab's page Papers shows what was read, what each claim would be worth
and what came of it, and `scripts/graph-load.sh research` puts that into the graph.

What it looks for, and what a claim is weighed by, is in `research/watch.yaml`: the goals with their weights are yours to change, and a change counts at once.
Tests go by worth times chance over hours. Nothing is taken over untried.

    morphogen research setup . --author claude    # proposes other questions and words from the map, for you to strike from
    morphogen research terms .                    # what each word finds, and how many tests came of it

## Settings that change

When a default in `.env.example` changes, the next `scripts/up.sh` moves `.env` to it only where the value was still the old
default, and says so in one line per name. A value you chose, one that is empty and every secret are left as they are.

`scripts/up.sh decider` also starts the decision model, which nothing here asks yet. `scripts/logs.sh SERVICE`
shows a service's log. A second `scripts/up.sh` recreates only the services whose configuration changed. It does not
see an edit to `deploy/gateway/config.json`, `deploy/searxng/` or a collector's file in `deploy/assistant/`
(`collector*.yaml`, `trace-relay.yaml`): run `scripts/down.sh` first.
