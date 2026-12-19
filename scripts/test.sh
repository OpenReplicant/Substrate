#!/bin/sh
# The offline tests (S-228): no stack, no keys.
set -eu
cd "$(dirname "$0")/.."
python3 scripts/tests/test_gateway.py
python3 scripts/tests/test_assistant.py
python3 -c "import json,sys; [json.load(open(f'deploy/dogfood-plugin/{p}')) for p in ('.claude-plugin/plugin.json','hooks/hooks.json')]; assert open('deploy/dogfood-plugin/instructions.md').read().strip()" 
python3 scripts/tests/test_friction_note.py
python3 scripts/tests/test_agent_container.py
python3 scripts/tests/test_isolation.py
python3 scripts/tests/test_lib.py
python3 -I scripts/tests/test_manager_trial.py
sh scripts/tests/check_pins.sh
# env_value reads a line whole, so a comment after a value becomes part of it: comments go on their own line
! grep -nE '^[A-Za-z_][A-Za-z0-9_]*=.*[[:space:]]#' .env.example || { echo ".env.example: a comment after a value"; exit 1; }
sh -n scripts/start.sh scripts/up.sh scripts/memory.sh scripts/desktop.sh scripts/tests/desktop_e2e.sh scripts/lib.sh scripts/down.sh scripts/logs.sh \
  scripts/judge.sh deploy/runtime/agent.sh scripts/trials/harness-polyglot/run.sh
# the compose file and the OpenCode plugin, where this machine has the tools (CI has both: .github/workflows/tests.yml)
if command -v docker >/dev/null && docker compose version >/dev/null 2>&1; then
  GATEWAY_ADMIN_PASSWORD=x docker compose -f deploy/compose.yaml config -q
elif [ -n "${CI:-}" ]; then echo "no docker compose to check deploy/compose.yaml" >&2; exit 1
else echo "docker compose absent: deploy/compose.yaml not checked"; fi
if command -v node >/dev/null; then node --check deploy/manager/opencode/substrate.js
elif [ -n "${CI:-}" ]; then echo "no node to check the OpenCode plugin" >&2; exit 1
else echo "node absent: deploy/manager/opencode/substrate.js not checked"; fi
echo "all tests passed"
