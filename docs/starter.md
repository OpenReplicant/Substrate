# Substrate as a starter

What Substrate gives somebody who wants a system of their own, and how the parts hold together. Asked for by the owner on 2026-12-24.

**You take one repository, say which model to use, and have a running system: agents that you describe in files, a memory, a desktop, and a lab that
improves it all by pull request.** Each part also works alone.

## What ties the parts together

Not a library that everything is written against. Four things, which any program in any language can keep to:

| | What it is | Who writes it | Who reads it |
| --- | --- | --- | --- |
| **The map** (`catalog-info.yaml`, `catalog/`) | every part, what it needs, its goal, and what may change in it | you, and Morphogen's map skill | Morphogen (what to improve), the lab (the picture), Graphboard (what stops with what) |
| **Compose** (`deploy/compose.yaml`) | what runs, and who may talk to whom | Substrate | Podman or Docker |
| **Events and calls**: OpenTelemetry, HTTP, MCP, an OpenAI-compatible gateway | what happens while it runs | each part | Morphogen's goals, Cascode, any program of yours |
| **Pins** (`repos.yaml`) | which version of each part runs together | Substrate | `scripts/up.sh` |

The map is the one that matters most. What is not on it cannot be watched, improved or shown.

## What is yours, and what is Substrate's

An update is `git pull`. So that it never meets your changes, yours are in places of their own:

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
