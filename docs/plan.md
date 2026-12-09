# Plan (after the overhaul, S-228, 2026-12-08)

1. **Start blank once**: `scripts/start.sh` brings up the gateway, then graphboard's agent; a conversation maps
   something, grows one skill through the harness's MCP server, and Morphogen judges a change to it.
2. **Repositories** for the harness and graphboard (the owner's), so they join `repos.yaml` and `start.sh` reads
   their checkouts from it instead of from `../`.
3. **The harness renamed to Cascode** (package, CLI, settings), then its names here follow.
4. The open decisions in `docs/composition.md`.
