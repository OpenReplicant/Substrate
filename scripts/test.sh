#!/bin/sh
# The offline tests (S-228): no stack, no keys. Needs jq, git and docker compose (or podman's).
set -eu
cd "$(dirname "$0")/.."
for f in scripts/*.sh scripts/tests/*.sh; do
  case $(head -1 "$f") in *bash) bash -n "$f" ;; *) sh -n "$f" ;; esac
done
find deploy cases .claude -name '*.json' -exec jq -e 'true' {} + > /dev/null
# env_value reads a line whole, so a comment after a value becomes part of it: comments go on their own line
! grep -nE '^[A-Za-z_][A-Za-z0-9_]*=.*[[:space:]]#' .env.example || { echo ".env.example: a comment after a value"; exit 1; }
sh scripts/tests/test_scripts.sh
sh scripts/tests/check_pins.sh
sh scripts/tests/check_promises.sh
sh scripts/tests/check_trials.sh
sh scripts/tests/check_map.sh
sh scripts/tests/check_stack.sh
engine=docker; docker compose version >/dev/null 2>&1 || engine=podman
for also in "" "-f deploy/compose.host.yaml"; do
  # shellcheck disable=SC2086
  $engine compose --env-file .env.example -f deploy/compose.yaml $also --profile '*' config -q
done
echo "all tests passed"
