# Substrate

The composition of graphboard (the map and memory), Cascode (the dual-process harness, `cascode` in code) and Morphogen
(the judge), with a model gateway, a decision model, the harness's service and a desktop of the products' views (Viewspace, S-274; S-224,
S-228, S-236). The agent you talk to is to be a manager in Substrate that loads graphboard's skills and tools (S-239);
`start.sh` runs it on OpenCode (S-275) with graphboard's tools and hooks; the harness is chosen per role, and Claude Code
is an option, not the base. Read `README.md`, then
the last rows of `DECISIONS.md` (append-only; add a row for every default you set, with the owner's words).

Roll forward: git history and `DECISIONS.md` say how we got here, but they are not a reason to keep or restore an
old part. Cognee (the memory engine, S-246, S-247; no Postgres) and the desktop (Viewspace, an MCP Apps host, S-236, S-274) are current.

## Rules

1. **Interfaces, not implementations.** Parts meet through files, commands and HTTP contracts (Morphogen's meter is a
   command; the gateway is OpenAI-compatible); never another project's code or store.
   *Current direction, 2026-12-17 (S-308):* the contract between graphboard and Morphogen is a map, catalogs and
   blueprints as versioned files in git (`morphogen-spec`), written by graphboard's agents from Cognee; Morphogen reads
   the files, never Cognee.
2. **Look it up, then pin it.** Read a tool's docs or source for the pinned version before relying on it; pin exact
   versions in `repos.yaml` or `.env.example`.
3. **Secrets live in `.env`** (gitignored, mode 600), read through `env_value` (`scripts/lib.sh`). Never print one.
4. **The simplest working path wins** (S-224 d). Everything runs in compose (S-267): the parts from their pinned
   checkouts, mounted into one image (`deploy/runtime`); `scripts/up.sh` and `scripts/start.sh` prepare what compose cannot.
5. **Clean up after yourself**: no stray branches, worktrees or containers; restore services you stop.
6. Changes to other projects go to their repositories by pull request; the owner merges.
