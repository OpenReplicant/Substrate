#!/bin/sh
# Promises of catalog/assistant.sysml that the configuration alone keeps, or breaks. Offline.
set -eu
cd "$(dirname "$0")/../.."
fail() { echo "FAIL $*" >&2; exit 1; }

# gatewayKeepsPrivate: the key for private tasks and the coder's reach the providers that recipes.json calls local, no other
jq -e --slurpfile recipes deploy/recipes.json '
  [.governance.virtual_keys[] | select(.name == "cascode:private" or .name == "coder")] as $held
  | ($held | length) == 2 and all($held[]; (.provider_configs | length) > 0 and
      all(.provider_configs[].provider; . as $p | $recipes[0].local | index($p) != null))' deploy/gateway/config.json >/dev/null ||
  fail "gatewayKeepsPrivate: a key for private work reaches more than the local models (deploy/gateway/config.json)"

# coderShutIn: the coder is on one network, which has no way out
engine=docker; docker compose version >/dev/null 2>&1 || engine=podman
for also in "" "-f deploy/compose.host.yaml"; do
  # shellcheck disable=SC2086
  $engine compose --env-file .env.example -f deploy/compose.yaml $also config --format json 2>/dev/null |
    jq -e '(.services.coder | (.networks | keys) == ["coder"] and (.network_mode // "") == "") and .networks.coder.internal == true' >/dev/null ||
    fail "coderShutIn: the coder has a way out besides the gateway (deploy/compose.yaml $also)"
done
# nothingLeavesByDefault: the open look-ups are off, and under their profile the assistant itself is on a local model
grep -qx 'ASSISTANT_OUTSIDE=' .env.example || fail "nothingLeavesByDefault: ASSISTANT_OUTSIDE is not empty in .env.example"
jq -e '.local as $l | .profile == "local only" and
  ([.classes[].models[] | split("/")[0]] | all(. as $p | $l | index($p) != null))' deploy/recipes.json >/dev/null ||
  fail "nothingLeavesByDefault: a recipe names a model outside (deploy/recipes.json)"
echo "promises checked"
