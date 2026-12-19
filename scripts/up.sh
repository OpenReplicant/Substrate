#!/bin/sh
# The stack, in compose (S-267): the model gateway, the decider, Cognee's two models, Cognee and the learner's two
# services; each waits for what it needs and the command returns when all answer. Idempotent: what runs is left alone.
# The agent and its judge are scripts/start.sh's (it runs this first when something here does not answer).
#
#   scripts/up.sh                  # all of it
#   scripts/up.sh --no-learner     # without the learner's two services (no SYSTEM2_MODEL)
#   SUBSTRATE_DRY=1 scripts/up.sh  # prepare (the pinned checkouts, their environments, the settings), start nothing
set -eu
. "$(dirname "$0")/lib.sh"
learn=1
for a in "$@"; do
  case $a in --no-learner) learn=0 ;; *) echo "$0: unknown option $a" >&2; exit 2 ;; esac
done
graphboard=$(pinned graphboard)
harness=$(pinned cascode)
[ -d "$graphboard/skills/learner/adopt-term" ] || { echo "$0: the pinned graphboard has no skills/learner (Graphboard#11); bump its pin" >&2; exit 1; }
harness_venv "$harness"
python3 "$ROOT/scripts/gateway.py" render >/dev/null
# Cognee's environment and settings (scripts/memory.sh), then the folders compose gives the services, by name
eval "$(sh "$ROOT/scripts/memory.sh")"
lhome=$(env_value LEARNER_HOME || true); lhome=$(realpath -m "${lhome:-$(dirname "$COGNEE_HOME_DIR")/learner}")
mkdir -p "$lhome/adopt-term" "$lhome/match-terms"; chmod 700 "$lhome"
export COGNEE_HOME_DIR COGNEE_VENV COGNEE_FACTCHECK_ARGS LEARNER_HOME_DIR="$lhome" SUBSTRATE_GRAPHBOARD="$graphboard" \
  SUBSTRATE_HARNESS="$harness" UV_PYTHON_DIR="$(uv_python_dir)"
services="gateway extractor embedder cognee"
[ -z "$(env_value DECIDER_MODEL || true)" ] || services="$services decider"
[ -z "$(env_value LOCAL_LLM_MODEL || true)" ] || services="$services local-llm"
if [ "$learn" = 1 ]; then
  [ -n "$(env_value SYSTEM2_MODEL || true)$(env_value CASCODE_S2_MODEL || true)" ] ||
    { echo "$0: SYSTEM2_MODEL is empty: the learner hands its unsure decisions to it (--no-learner to start without)" >&2; exit 1; }
  services="$services learner-adopt learner-match"
fi
if [ -n "${SUBSTRATE_DRY:-}" ]; then echo "would start: compose up -d --wait $services"; exit 0; fi
# compose's health checks ask 127.0.0.1, so a Cognee started outside compose (memory.sh --here, an older memory.sh) on the
# same port would pass them while compose's own fails to bind: refuse instead
_p=$(env_value COGNEE_PORT || true)
if curl -sf -o /dev/null -m3 "http://127.0.0.1:${_p:-8096}/health" && [ -z "$(compose --profile memory ps -q cognee 2>/dev/null)" ]; then
  echo "$0: something outside compose already serves 127.0.0.1:${_p:-8096} (a Cognee from scripts/memory.sh?): stop it, then this" >&2; exit 1
fi
# shellcheck disable=SC2086
compose --profile decider --profile local-llm --profile memory up -d --wait $services >&2
_p=$(env_value COGNEE_PORT || true)
[ -n "$(env_value COGNEE_API_KEY || true)" ] || cognee_key "http://127.0.0.1:${_p:-8096}"
cognee_agent "http://127.0.0.1:${_p:-8096}" || { echo "$0: the agent's Cognee user was not made or given the boards" >&2; exit 1; }
echo "$0: the stack is up ($services); scripts/logs.sh SERVICE for a log, scripts/down.sh to stop it"
