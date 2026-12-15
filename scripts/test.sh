#!/bin/sh
# The offline tests (S-228): no stack, no keys.
set -eu
cd "$(dirname "$0")/.."
python3 scripts/tests/test_gateway.py
python3 -c "import json,sys; [json.load(open(f'deploy/dogfood-plugin/{p}')) for p in ('.claude-plugin/plugin.json','hooks/hooks.json')]; assert open('deploy/dogfood-plugin/instructions.md').read().strip()" 
python3 scripts/tests/test_friction_note.py
python3 scripts/tests/test_agent_container.py
python3 -I scripts/tests/test_manager_trial.py
sh scripts/tests/check_pins.sh
python3 -I scripts/tests/test_desktop.py
if command -v node >/dev/null 2>&1; then node scripts/tests/desktop_bridge.test.mjs; else echo "desktop_bridge.test: skipped (no node)"; fi
sh -n scripts/start.sh scripts/up.sh scripts/memory.sh scripts/desktop.sh scripts/tests/desktop_e2e.sh scripts/lib.sh scripts/down.sh scripts/logs.sh
echo "all tests passed"
