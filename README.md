# Substrate

Substrate composes three projects into one agent stack that starts blank from a conversation (S-224, S-228):

- **graphboard**: the agent's front, Claude Code over a map, with memory (`../graphboard`).
- **Cascode**: the dual-process harness, System 1 skills that compile themselves and call System 2 when needed
  (`../Dual-Process Harness`; its package and CLI are still named `cascode`).
- **Morphogen**: the judge, which grades changes to skills and configuration (its plugin, pinned in `repos.yaml`).

Around them, one container stack (`deploy/compose.yaml`): the **model gateway** (Bifrost; every model call carries
its caller's key and is counted, logs in SQLite), the **decision model** (System 1, llama.cpp on the GPU) and the
harness's **decision service**.

## Start

    cp .env.example .env && chmod 600 .env    # then set NVIDIA_API_KEY, DECIDER_MODELS_DIR and DECIDER_MODEL
    python3 scripts/settings.sh               # generates the missing secrets
    scripts/start.sh [ROOT]                   # the gateway (and the decider), then graphboard's agent in ROOT

Talk to it: it maps, grows skills and improves them, with Morphogen judging the changes.

## The rest

- `scripts/gateway.py`: the gateway's config, rendered from `.env`; Morphogen's meter (`meter-open|meter-close`).
- `scripts/test.sh`: the offline tests. `scripts/down.sh`, `scripts/logs.sh SERVICE`.
- `repos.yaml`: every part pinned to a commit; a swap is one pin.
- `DECISIONS.md`: every default and why (append-only). The kernel-based stack is in git history and the tag
  `v0.1.0-preview.1`.

MIT licensed.
