#!/bin/sh
# The offline tests (S-228): no stack, no keys.
set -eu
cd "$(dirname "$0")/.."
python3 scripts/tests/test_gateway.py
python3 -c "import json,sys; [json.load(open(f'deploy/dogfood-plugin/{p}')) for p in ('.claude-plugin/plugin.json','hooks/hooks.json')]; assert open('deploy/dogfood-plugin/instructions.md').read().strip()" 
sh -n scripts/start.sh scripts/lib.sh scripts/down.sh scripts/logs.sh
echo "all tests passed"
