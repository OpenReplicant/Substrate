#!/bin/sh
# OpenCode vs little-coder on Aider Polyglot's 34 Python exercises, one model (S-295): little-coder's own protocol
# (v1.20.0 benchmarks/aider_polyglot.py: the prompt, the tests, one retry with their output, 900 s a prompt), both
# harnesses straight to the same llama-server, the harness that goes first alternating by exercise.
#
#   scripts/trials/harness-polyglot/run.sh OUT_DIR       # results in OUT_DIR/results.jsonl; run again to resume
#   python3 scripts/trials/harness-polyglot/summarize.py OUT_DIR/results.jsonl
#
# rpc_client.py is little-coder's (https://github.com/itayinbarr/little-coder, v1.20.0, Apache-2.0), unchanged.
# Needs the stack up with local-llm (scripts/up.sh) and the agent idle: one slot, the same cores. ONLY=a,b runs some.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out=$(mkdir -p "$1" && cd "$1" && pwd)
# local-llm publishes no port (S-298): the trial joins compose's network and calls it by name
url=${LLM_URL:-http://local-llm:8080}
poly="$out/polyglot"   # Aider's exercises at a fixed commit
[ -d "$poly" ] || { git clone -q https://github.com/Aider-AI/polyglot-benchmark "$poly" &&
  git -C "$poly" checkout -q 7e0611e77b54e2dea774cdc0aa00cf9f7ed6144f; }
exec podman run --rm --name harness-polyglot --network "${TRIAL_NETWORK:-substrate_default}" --userns keep-id --user "$(id -u):$(id -g)" \
  --security-opt no-new-privileges --cap-drop ALL -e LLM_URL="$url" -e ONLY="${ONLY:-}" \
  -v "$here:/trial:ro,Z" -v "$poly:/data:ro,Z" -v "$out:/out:Z" \
  --entrypoint sh localhost/substrate-runtime:dev /trial/inside.sh
