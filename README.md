# Substrate

A system of AI agents that runs on your own machine, and a starter for building yours.

You clone it, say which model to use, and get an assistant that remembers, looks things up in your files, and has code changed in a sandbox.
You add agents of your own, one file each. Everything it does is written down, and a lab watches the system, tries improvements and offers what is
better as a pull request that you accept or not.

It is for people who want agents on their own terms: with a model of their choice, private unless they say otherwise, and in parts that can be
read, changed or replaced.

![The desktop in a browser: on the left the page Today, with a to-do for a made-up project that waits for a yes, and the assistant and the project manager below it; on the right Morphogen's map of this system](docs/desktop.png)

## What it is made of

Four projects that also work alone, and a compose file that joins them:

| | What it does here |
| --- | --- |
| [Cascode](https://github.com/OpenReplicant/Cascode) | the agent loop: a cheap answer when one has proved right, a language model when none has, and a ledger of every step |
| [Graphboard](https://github.com/OpenReplicant/Graphboard) | the memory: one graph that you and the agents read and write, with who said what |
| [Morphogen](https://github.com/OpenReplicant/Morphogen) | the orchestration: every agent is a supervised process on the BEAM (Erlang's virtual machine), started again when it fails. And the improvement: the map, the trials, the lab |
| [Viewspace](https://github.com/OpenReplicant/Viewspace) | the desktop in your browser, with a window for each |

Beside them run a gateway that every model call goes through ([Bifrost](https://github.com/maximhq/bifrost)) and, if the model is on your machine,
[llama.cpp](https://github.com/ggml-org/llama.cpp).

## Start

You need Linux, Podman or Docker with Compose, git, curl and jq. The model can be one you already serve (Ollama, LM Studio, vLLM), a hosted API, or a file
that Substrate runs on an NVIDIA GPU.

    git clone https://github.com/OpenReplicant/Substrate && cd Substrate
    scripts/setup.sh       # asks for your name and the model, and tries it
    scripts/up.sh          # starts it all

Then open http://127.0.0.1:8100/ and sign in as `owner`, with `DESKTOP_PASSWORD` from `.env`. [docs/start.md](docs/start.md) goes through it step by step, with
sizes, updating and removing it. `scripts/down.sh` stops it; your data stays.

## Make it yours

- **You**: `PERSON` in `.env` is your name, and `PERSON_ABOUT` a line about you that the assistant is told.
- **An agent**: write [`agents/NAME.md`](agents/README.md), in the form that Claude Code's sub-agents have, and run `scripts/up.sh`.
- **A program of your own that needs the graphics card**: write [`services/NAME.json`](services/README.md), and it takes turns with the chat model.
- **What it answers by itself**: rules and skills that come before the model, on the page "Design" of the assistant's window, by hand or by asking.
- **More**: web search, a project manager, an office folder it looks after, notes about you, look-ups by a hosted model, and Morphogen's improvements are off until you
  switch them on: [docs/using.md](docs/using.md).
- **How it fits together**, what is yours and what an update brings: [docs/starter.md](docs/starter.md).

## What stays on your machine

Every service listens on 127.0.0.1 only. The assistant's messages, memory and files go to the model you name and nowhere else; name a hosted one and they go
there. Everything that sends more is off by default, and [docs/using.md](docs/using.md) says for each what leaves.

## What is young

- It has been run on one Linux machine, with Podman and with Docker. With Docker it was run without a GPU, against a stand-in model;
  rootless Docker, macOS and Windows are not tested.
- One owner, one machine.
- The assistant answers with a language model unless you give it rules or skills, on its page "Design". None come with it.
- On a small machine it is slow: with the model here, a look-up takes most of a minute.
- Morphogen's trials for this system run on Kaggle, with an account of yours.

## Read on

[Using it](docs/using.md) · [the whole, and what is not built](docs/the-whole.md) · [every default and why](DECISIONS.md) · [where the build stands](docs/replan-handoff.md) · [what is new](CHANGELOG.md)

- `deploy/`: the services, their images and the assistant's configuration. `repos.yaml`: every part, pinned to a commit. `catalog/`: the map.
- `scripts/`: shell only. `scripts/test.sh` runs the offline tests.

Apache-2.0 ([LICENSE](LICENSE)).
