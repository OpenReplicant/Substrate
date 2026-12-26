# Substrate as a starter

What Substrate gives somebody who wants a system of their own, and how the parts hold together. Asked for by the owner on 2026-12-24.

**You take one repository, say which model to use, and have a running system: agents that you describe in files, a memory, a desktop, and a lab that
improves it all by pull request.** Each part also works alone.

## What ties the parts together

Not a library that everything is written against. Five things, which any program in any language can keep to:

| | What it is | Who writes it | Who reads it |
| --- | --- | --- | --- |
| **The map** (`catalog-info.yaml`, `catalog/`) | every part, what it needs, its goal, and what may change in it | you, and Morphogen's map skill | Morphogen (what to improve), the lab (the picture), Graphboard (what stops with what) |
| **Compose** (`deploy/compose.yaml`) | which services run, and who may talk to whom | Substrate | Podman or Docker |
| **The running system** (`deploy/assistant/assistant.exs`) | the agents, conversations and watched services, each a process that Morphogen keeps running | Substrate; your agents come from `agents/` | Morphogen (starts, watches and restarts them), the lab's page "Running" |
| **Events and calls**: OpenTelemetry, HTTP, MCP, an OpenAI-compatible gateway | what happens while it runs | each part | Morphogen's goals, Cascode, any program of yours |
| **Pins** (`repos.yaml`) | which version of each part runs together | Substrate | `scripts/up.sh` |

The map is the one that matters most. What is not on it cannot be watched, improved or shown.

## Who runs what

Two layers, and each does what it is good at:

- **Compose starts the services**: the gateway, the model server, the graph, the desktop. It keeps them apart on their networks.
- **Morphogen orchestrates the agents**, on the BEAM (Erlang's virtual machine, made for telephone exchanges that may not stop). Each agent loop, conversation,
  timer and watched service is a process of its own. One that fails is started again without the others noticing, and a conversation goes on where its ledger
  ends. It asks each service how it is, holds the measures against their limits, and turns one that stays beyond its limit into work for the lab.

Morphogen can also run containers as such processes, and share a GPU between them by turns: a container that needs it starts when it is asked for, waits while
another has it, and gives it back. **Substrate does not use that yet**, since it means giving Morphogen the container engine's socket, which is as good as
your whole account ([what it gives away](https://github.com/OpenReplicant/Morphogen/blob/main/system/docs/actors.md)). It is the next step for a machine
with one GPU and more than one model.

## What is yours, and what is Substrate's

An update is `scripts/update.sh`, a `git pull` that goes back when the new version does not start. So that it never meets your changes, yours are in places of their own:

| Yours | Substrate's |
| --- | --- |
| `.env`: your name, your model, what is on | `deploy/`, `scripts/` |
| `agents/NAME.md`: an agent of yours, one file | the assistant and its `reader`, `coder` and `researcher` |
| your parts on the map, your questions, your cases | the map of its own services |
| the data folders | the pins |

When Morphogen improves your system, the pull request goes to your copy.

## Adding something

| | You write |
| --- | --- |
| An agent | one file, `agents/NAME.md`: what it is for, its tools, its words |
| A service | its lines in a compose file, its component on the map, and a window on the desktop if it has a page |
| Something Morphogen may improve | on the map, what may change and how far; a trial that measures it; the goal |
| A body | not built yet ([the whole](the-whole.md#a-body)) |

## What is not there yet

- Two agents for two people on one system: there is one owner.
- A second machine. All parts are on one.
- A customer's system: it would be a copy of this one, with the customer's own models and keys. NVIDIA's free models are for trials only, and a
  Claude subscription is for the person who has it.
