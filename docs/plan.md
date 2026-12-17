# Plan (updated 2026-12-17)

Done since the overhaul (S-228): Cascode and graphboard have repositories and run from their `repos.yaml` pins (S-230);
the harness is Cascode; the desktop hosts the products' views (S-236, S-237).

1. **Start blank once**: `scripts/start.sh` brings up the gateway, then the agent; a conversation maps something, grows
   one skill through the harness's MCP server, and Morphogen judges a change to it.
2. **The manager is the front door** (S-239). Done (S-270, S-275): `start.sh` launches the manager, on OpenCode by
   default, with graphboard's skills and tools; the dogfood is with it. Next, as it grows: borrowing
   `docs/manager-principles.md` as needed; state files before a workflow engine. Research:
   `docs/research/manager-agent-prior-art.md`, `docs/research/workers.md`.
3. **Workers**: where they run (host process or container) is open, possibly a setting.
4. The open decisions in `docs/composition.md`.
