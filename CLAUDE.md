# Substrate

A compose file and configuration: the first demo of Cascode (the agent loop, the core) and Morphogen (which supervises and
watches the loops, and later judges and grows them), with a model gateway, local models and Graphboard as the memory (S-312,
S-366). It runs one assistant; `deploy/assistant/assistant.exs` is its configuration. Read `README.md`,
`docs/replan-handoff.md` (where the build stands), then the last rows of `DECISIONS.md` (append-only; add a row for every
default you set, with the owner's words).

Roll forward: git history and `DECISIONS.md` say how we got here, but they are not a reason to keep or restore an
old part. The stack that scripts drove is at the tag `archive/scripts-1`.

## Rules

1. **Interfaces, not implementations.** Parts meet through files, commands and HTTP contracts (Morphogen's meter is a
   command; the gateway is OpenAI-compatible); never another project's code or store.
2. **Look it up, then pin it.** Read a tool's docs or source for the pinned version before relying on it; pin exact
   versions in `repos.yaml` or `.env.example`.
3. **Secrets live in `.env`** (gitignored, mode 600), read through `env_value` (`scripts/lib.sh`). Never print one.
4. **The simplest working path wins** (S-224 d). Containers, configuration and a little shell; no Python here (S-322).
   An image holds only what it runs, on Alpine where the program allows it. Morphogen runs in compose or on the host
   (`MORPHOGEN_ON`); a change must work both ways.
5. **Clean up after yourself**: no stray branches, worktrees or containers; restore services you stop.
6. Changes to other projects go to their repositories by pull request, one per repository for a milestone. Claude may merge
   its own in Cascode, Viewspace and Substrate once their tests pass; Morphogen's are the owner's (S-332).
