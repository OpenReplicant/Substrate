#!/bin/sh
# The map and compose agree (catalog-info.yaml, catalog/*.yaml): every service of compose is a component of the same name,
# and every service that a description names ("compose service NAME") is one. Offline.
set -eu
cd "$(dirname "$0")/../.."
engine=docker; docker compose version >/dev/null 2>&1 || engine=podman
services=$($engine compose --env-file .env.example -f deploy/compose.yaml -f deploy/compose.host.yaml --profile '*' config --services 2>/dev/null)
[ -n "$services" ] || { echo "FAIL compose lists no services" >&2; exit 1; }
components=$(awk '/^kind:/ {kind = $2} /^metadata:/ {meta = 1; next} meta && /^  name:/ {if (kind == "Component") print $2} /^[^ ]/ {meta = 0}' \
  catalog-info.yaml catalog/*.yaml)
named=$(cat catalog-info.yaml catalog/*.yaml | grep -oE 'compose service [a-z0-9][a-z0-9-]*' | awk '{print $3}' | grep -vx and)
bad=0
for s in $services; do
  printf '%s\n' "$components" | grep -qxF "$s" || { echo "FAIL the map has no component for compose's service $s" >&2; bad=1; }
done
for s in $named; do
  printf '%s\n' "$services" | grep -qxF "$s" || { echo "FAIL the map names a compose service that is not there: $s" >&2; bad=1; }
done
[ "$bad" = 0 ] || exit 1
echo "map checked"
