# The first start

From `git clone` to an answer in the browser. Substrate is young: it has been run on one Linux machine (x86-64, an 8 GB NVIDIA
GPU, 32 GB of RAM), with Podman 4.9 (Docker Compose as its compose program) and with Docker 29 (Compose 5.8). With Docker it
was run without the GPU, against a stand-in model ([what differs](#with-docker)).

## What every case needs

- Linux, and Podman or Docker with Compose. With Podman, compose asks it over its socket:
  `systemctl --user enable --now podman.socket`. With Docker, your user must be able to run `docker` without `sudo`. Where there
  is Docker and no Podman, the first run writes `CONTAINER_ENGINE=docker` in `.env`; where both are, Podman is used unless you
  set that.
- git, curl and jq.
- Network access to GitHub and the image registries: the first start downloads images and builds some from source.

Then:

    git clone https://github.com/OpenReplicant/Substrate && cd Substrate
    scripts/setup.sh       # asks for your name and the model, and tries it
    scripts/up.sh

`setup.sh` makes `.env` (your settings and the secrets, readable by you only) and finds a model server that runs here by itself. You can also write
`.env` by hand, as below: `scripts/up.sh` starts nothing while something is missing, and lists it all in one message, each with what to do.

Then open http://127.0.0.1:8100/ and sign in as `owner` with the `DESKTOP_PASSWORD` in `.env`. The window "Cascode" opens on **Today**: what waits
for your yes, and what went wrong. "Chat" there is where you write to the assistant. Or in a terminal: `scripts/assistant.sh "hello"`.

Everything listens on 127.0.0.1 only. If a port is taken, the message names the setting that moves it.

The model is one of the three cases below.

## 1. A model you already have: Ollama, LM Studio, vLLM

No GPU is needed by Substrate itself. In `.env`:

    LOCAL_LLM_URL=http://127.0.0.1:11434
    LOCAL_LLM_URL_MODEL=the-model-name

Ports differ: Ollama 11434, LM Studio 1234, vLLM 8000 by default. A server on this machine may stay on 127.0.0.1: two small
relay containers take the calls there, so you need not open it to your network. A server on another machine of yours is named
by its private address, such as `http://192.168.1.20:8000`. A name such as `gpu.lan` also needs `LOCAL_LLM_URL_TRUST=gpu.lan`
and https, because what a name points to can change.

The model has to:

- **call tools.** The assistant hands work to its sub-agents that way.
- **read a long context:** 32,000 tokens at the least, and the assistant makes use of 65,000. Ollama's default is often much smaller, and it cuts
  what does not fit without saying so: set `OLLAMA_CONTEXT_LENGTH=32768` or more for the Ollama server.
- **take `reasoning_effort`**, which the assistant sends as `low`. Ollama refuses it for a model that cannot think
  ("does not support thinking"). Then set `"thinking": "none"` in `deploy/assistant/settings.json`.

These points are from the servers' and the assistant's source. The path was tried with a stand-in server that answers like
OpenAI's API, not with Ollama, LM Studio or vLLM.

## 2. A hosted API

**Everything the assistant is given goes to that company:** your messages, what it remembers, the files and code it reads,
and what you put in `OFFICE_DIR`. Parts of Substrate say "local" or "private" for calls that go through the gateway's
provider `local-llm`; with this setting that provider is the hosted API.

    LOCAL_LLM_URL=https://api.example.com
    LOCAL_LLM_URL_MODEL=the-model-name
    LOCAL_LLM_URL_KEY=your-key
    LOCAL_LLM_URL_TRUST=api.example.com

The API has to answer `/v1/chat/completions` under that address, as OpenAI's does, and the model needs what is listed
above. Only the gateway is given the key. The gateway counts the calls but records them as free: watch the cost on the
provider's side.

## 3. A model on this machine, with an NVIDIA GPU of 8 GB

Substrate runs llama.cpp. You need the NVIDIA driver (`nvidia-smi` works) and a model in GGUF form. In `.env`:

    LOCAL_LLM_MODELS_DIR=/path/to/models
    LOCAL_LLM_MODEL=the-file.gguf

The defaults are for one model, Qwen4 35B-A3B at 3 bits (AD-IQ3_S, two files, 31 GB on disk). Its weights stay in RAM, about
20 GB of it, and about 1 GB of the GPU is used. Its speed here: about 9 tokens a second written and 120 read. A 32 GB
machine holds it.

For another model, set `LOCAL_LLM_ARGS` to what llama.cpp needs for it, since the default options are for that model. For a
small one that fits on the GPU, `LOCAL_LLM_ARGS=--jinja -ngl 99 -c 32768` is a start; it was not tried here. Leave
`LOCAL_LLM_ALIAS` as it is: it is the name the assistant calls the model by.

## With Docker

The same commands. Where these pages write `podman`, write `docker`.

- What works on your files (Morphogen, the coder, the office folder) runs as your user, so that what it writes is yours.
- With `OFFICE_DIR`, the programs that read PDFs are not cut off from the network, as they are with Podman: Docker's default
  security profile forbids what Graphboard does that with. The load says `this system does not let the readers be kept from
  the network`. Do not put PDFs you do not trust into that folder.
- Not tried with Docker: rootless Docker, the GPU (the model or the embedder here), `MORPHOGEN_ON=host`,
  `MORPHOGEN_MAINTAIN`, and a job for the coder.

## The memory

The assistant remembers in the graph, which finds by words and names and needs no model. To also
find by likeness, set `MEMORY_MODELS_DIR` to a folder with the embedder's model,
`qwen3-embedding-0.6b/Qwen3-Embedding-0.6B-Q8_0.gguf` (0.64 GB). It runs on llama.cpp's GPU image, so it needs an NVIDIA GPU.

## Disk and time

Sizes of the images as Podman lists them here, unpacked:

| What | When | Size |
| --- | --- | --- |
| gateway, collector, coder, desktop, Morphogen, graph and its database | always | about 1.5 GB |
| relays | server on this machine | small (Alpine with socat) |
| llama.cpp with CUDA | model on this machine | 4.4 GB |
| llama.cpp with CUDA, a second version | embedder | 4.4 GB |
| web search (`ASSISTANT_WEB=on`) | | 0.5 GB |

Building needs more while it runs: base images and build caches, not measured. The source clones in `repos/` were 20 MB.

A first start from an empty machine was not timed; it depends mostly on your network and on compiling Graphboard, Morphogen
and the desktop. With those images already built, a new copy with a model server of its own was up in a few minutes.

## Updating

    scripts/update.sh

It says what is new, copies your data (the graph, the ledgers, `.env`) to `~/.local/share/substrate/before-update`, takes the new version and starts it. If that
does not start, it goes back to the version you had and says so. It gives `scripts/up.sh` what you give it. By hand it is `git pull` and `scripts/up.sh`.

New settings are added to your `.env`, each named as it is added. A value you set is not changed. If Cognee was the
memory until now, it says how what was said gets into the graph. After a change to
`deploy/gateway/config.json`, `deploy/searxng/` or a collector's file, run `scripts/down.sh` first; `update.sh` does.

**When it went back and still does not start**, a newer version may have changed the graph's tables, which going back leaves. This puts the graph of the copy in
its place. It asks first, since what was added after the copy goes, and keeps the graph that it replaces beside it:

    scripts/update.sh --graph ~/.local/share/substrate/before-update/THE-COPY

## Stopping

    scripts/down.sh

Data stays. After a restart of the machine, run `scripts/up.sh` again.

## Removing all of it

This cannot be undone. To keep a copy first: `scripts/backup.sh FOLDER` (after `scripts/down.sh`).

    scripts/down.sh --volumes                  # asks, then deletes the gateway's call log and the graph
    podman rmi $(podman images -q --filter reference='localhost/substrate-*')

Then delete:

- `~/.local/share/substrate/assistant` (or the folder you named in `ASSISTANT_HOME`): the assistant's ledger;
- the repository's folder, which holds `.env`, `.state/` and `repos/`;
- if you want them gone, your model files and the downloaded images (`podman images`: bifrost, llama.cpp,
  opentelemetry-collector, alpine, caddy, and searxng if it ran).

With Docker, write `docker` for `podman`. Docker also keeps what it used to build the images; `docker builder prune` removes
that, of every project on the machine.
