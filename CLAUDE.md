# Substrate

The composition of graphboard (the front), Cascode (the dual-process harness, still `cascode` in code) and Morphogen
(the judge), with a model gateway, a decision model and the harness's service (S-224, S-228). Read `README.md`, then
the last rows of `DECISIONS.md` (append-only; add a row for every default you set, with the owner's words).

The Knowledge Kernel, the desktop, the MCP router, the environment, the UI, Postgres and the local chat models were
removed on 2026-12-08 (S-228); they are in git history and the tag `v0.1.0-preview.1`. Do not bring them back.

## Rules

1. **Interfaces, not implementations.** Parts meet through files, commands and HTTP contracts (Morphogen's meter is a
   command; the gateway is OpenAI-compatible); never another project's code or store.
2. **Look it up, then pin it.** Read a tool's docs or source for the pinned version before relying on it; pin exact
   versions in `repos.yaml` or `.env.example`.
3. **Secrets live in `.env`** (gitignored, mode 600), read through `env_value` (`scripts/lib.sh`). Never print one.
4. **The simplest working path wins** (S-224 d). Containers where they help; the harness and graphboard run on the
   host from their own checkouts.
5. **Clean up after yourself**: no stray branches, worktrees or containers; restore services you stop.
6. Changes to other projects go to their repositories by pull request; the owner merges.
