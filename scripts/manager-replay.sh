#!/bin/sh
# System 1's answers for the manager's logged turns (S-263): the decider (compose, profile decider) is started if it is
# not running, skills/manager-triage is served by the pinned harness on 127.0.0.1:MANAGER_REPLAY_PORT (8091) with its
# model through the gateway, scripts/manager_shadow.py replay answers every logged turn not yet answered under TAG,
# then the service stops, and the decider too if this started it (only models in use stay in VRAM, S-251).
#
#   scripts/manager-replay.sh [TAG]     # TAG: a name per version of the skill (default: current)
#   then: python3 -I scripts/manager_shadow.py report --tag TAG, and `cascode calibrate --decisions` on its file
set -eu
. "$(dirname "$0")/lib.sh"
tag=${1:-current}
port=$(env_value MANAGER_REPLAY_PORT || true); port=${port:-8091}
harness=$(pinned cascode)
[ -n "$(env_value DECIDER_MODEL || true)" ] || { echo "$0: DECIDER_MODEL is empty" >&2; exit 1; }
[ -x "$harness/.venv/bin/cascode" ] || { uv venv -q --python 3.12 "$harness/.venv" &&
  uv pip install -q --python "$harness/.venv/bin/python" "$harness[mcp,claude]"; } >&2

started=""; serve=""
stop() { [ -z "$serve" ] || kill "$serve" 2>/dev/null || true; [ -z "$started" ] || compose --profile decider stop decider >&2; }
trap stop EXIT INT TERM
if ! compose --profile decider ps --status running decider 2>/dev/null | grep -q decider; then
  compose --profile decider up -d decider >&2; started=1
fi
i=0; until compose --profile decider exec -T decider curl -sf -m3 http://127.0.0.1:8080/health >/dev/null 2>&1; do
  i=$((i + 1)); [ "$i" -lt 60 ] || { echo "$0: the decider is not healthy (scripts/logs.sh decider)" >&2; exit 1; }; sleep 3
done
out="$ROOT/.state/manager-triage/serve-$tag"; mkdir -p "$out"; chmod 700 "$ROOT/.state/manager-triage"
( harness_env; cd "$ROOT" &&
  exec "$harness/.venv/bin/cascode" serve --skill skills/manager-triage --arm s1_only --s1-wire systemone \
    --s1-model "$CASCODE_GATEWAY_URL" --calibration none --host 127.0.0.1 --port "$port" --out "$out" \
    >> "$out.log" 2>&1 ) &
serve=$!
i=0; until curl -sf -o /dev/null "http://127.0.0.1:$port/health"; do
  i=$((i + 1)); [ "$i" -lt 90 ] || { echo "$0: the service did not answer (log $out.log)" >&2; exit 1; }
  kill -0 "$serve" 2>/dev/null || { echo "$0: the service stopped (log $out.log)" >&2; exit 1; }
  sleep 2
done
python3 -I "$ROOT/scripts/manager_shadow.py" replay --s1 "http://127.0.0.1:$port" --tag "$tag"
