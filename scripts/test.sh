#!/bin/sh
# The offline tests (S-228): no stack, no keys.
set -eu
cd "$(dirname "$0")/.."
python3 scripts/tests/test_gateway.py
sh -n scripts/start.sh scripts/lib.sh scripts/down.sh scripts/logs.sh
echo "all tests passed"
