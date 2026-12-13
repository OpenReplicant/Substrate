#!/bin/sh
# Cognee, the memory engine (S-246, S-247), at the commit repos.yaml pins, with graphboard's plugins (graphboard_cognee:
# the NuExtract extractor under the quote rule, POST /graphboard/v1/index). Cognee's own stores (SQLite, LanceDB,
# Ladybug) under COGNEE_HOME; no Postgres. Its two models run in containers on the GPU (deploy/compose.yaml, profile
# memory: extractor and embedder); Cognee makes no other model call, so it needs no gateway key.
#
#   scripts/memory.sh                # start the models, then Cognee on 127.0.0.1:COGNEE_PORT (8096), in the foreground
#   scripts/memory.sh --no-models    # Cognee only (the models already run elsewhere, as in a trial)
#   SUBSTRATE_DRY=1 scripts/memory.sh   # install and write its settings, start nothing, print what would run
#
# graphboard reaches it through `recall: {cognee: http://127.0.0.1:8096}` in ROOT/graphboard.yaml (start.sh writes it
# when COGNEE_URL is set). Cognee reads .env from its working folder or any parent, and that file's values win over the
# environment, so COGNEE_HOME must not sit under a folder whose .env holds secrets (checked below).
set -eu
. "$(dirname "$0")/lib.sh"
models=1; [ "${1:-}" = --no-models ] && models=0
cognee=$(pinned cognee)
graphboard=$(pinned graphboard)
[ -d "$graphboard/graphboard_cognee" ] || { echo "$0: the pinned graphboard has no graphboard_cognee (Graphboard#11); bump its pin" >&2; exit 1; }

home=$(env_value COGNEE_HOME || true); home=$(realpath -m "${home:-$HOME/.local/share/substrate/cognee}")
port=$(env_value COGNEE_PORT || true); port=${port:-8096}
extractor=$(env_value EXTRACTOR_PORT || true); extractor=${extractor:-8093}
embedder=$(env_value EMBEDDER_PORT || true); embedder=${embedder:-8094}
# Cascode's fact check on each extracted edge (graphboard_cognee/factcheck.py): a `cascode serve --skill skills/factcheck`
factcheck=$(env_value FACTCHECK_URL || true); check=${factcheck:+ --cascode $factcheck}
d=$(dirname "$home")
while [ "$d" != / ]; do
  [ ! -f "$d/.env" ] || { echo "$0: $d/.env is above COGNEE_HOME ($home); Cognee would read it. Choose another COGNEE_HOME" >&2; exit 1; }
  d=$(dirname "$d")
done
mkdir -p "$home"; chmod 700 "$home"

# One environment per pin: the packages the trial ran (deploy/cognee/requirements.txt, frozen from it), then Cognee at
# the pin without dependencies. (Cognee's uv.lock needs a newer uv than this machine's 0.8.6.)
venv="$home/venv-$(basename "$cognee")"
if [ ! -f "$venv/.installed" ]; then
  rm -rf "$venv"
  { uv venv -q --python 3.12 "$venv" &&
    uv pip install -q --python "$venv/bin/python" -r "$ROOT/deploy/cognee/requirements.txt" &&
    uv pip install -q --python "$venv/bin/python" --no-deps "$cognee"; } >&2 || { echo "$0: installing Cognee failed" >&2; exit 1; }
  : > "$venv/.installed"
fi

# Cognee's settings, rewritten each start. No secret is in them (the two models are local and take no key; the key
# fields only have to be set), but the file stays private like every .env.
umask 077
# The server holds 16384 (compose embedder): Cognee counts with TikToken when it cannot load Qwen's tokenizer, and a
# chunk it counts as 8192 came to 8303 on the server (trial, 2026-12-12)
cat > "$home/.env" <<EOF
# Written by Substrate's scripts/memory.sh (S-247); rewritten at every start
TELEMETRY_DISABLED=1
HF_HUB_DISABLE_IMPLICIT_TOKEN=1
SYSTEM_ROOT_DIRECTORY=$home/system
DATA_ROOT_DIRECTORY=$home/data
COGNEE_LOGS_DIR=$home/logs
ENABLE_BACKEND_ACCESS_CONTROL=false
CACHING=false
GRAPH_DATABASE_PROVIDER=ladybug
# Graph extraction is graphboard_cognee's NuExtract task; Cognee's LLM settings point at the same server for its
# connection probe, and summaries come from the extraction, so no other model is called
LLM_PROVIDER=custom
LLM_ENDPOINT=http://127.0.0.1:$extractor/v1
LLM_MODEL=openai/NuExtract
LLM_API_KEY=local
SUMMARY_METHOD=from_extraction
EMBEDDING_PROVIDER=openai_compatible
EMBEDDING_ENDPOINT=http://127.0.0.1:$embedder/v1
EMBEDDING_MODEL=qwen3-embedding
EMBEDDING_DIMENSIONS=1024
EMBEDDING_API_KEY=local
EMBEDDING_MAX_COMPLETION_TOKENS=8192
EOF
chmod 600 "$home/.env"

run="cd $home && PYTHONPATH=$graphboard NUEXTRACT_URL=http://127.0.0.1:$extractor/v1 $venv/bin/python -m graphboard_cognee.server --port $port --extractor nuextract$check"
if [ -n "${SUBSTRATE_DRY:-}" ]; then
  [ "$models" = 0 ] || echo "would start: compose --profile memory up -d extractor embedder"
  echo "would run: $run"; exit 0
fi
if [ "$models" = 1 ]; then
  compose --profile memory up -d extractor embedder >&2
  for p in "$extractor" "$embedder"; do
    i=0; until curl -sf -o /dev/null "http://127.0.0.1:$p/health"; do
      i=$((i + 1)); [ "$i" -lt 120 ] || { echo "$0: nothing answers on 127.0.0.1:$p (scripts/logs.sh extractor|embedder)" >&2; exit 1; }
      sleep 2
    done
  done
fi
cd "$home"
PYTHONPATH=$graphboard NUEXTRACT_URL=http://127.0.0.1:$extractor/v1 \
  exec "$venv/bin/python" -m graphboard_cognee.server --port "$port" --extractor nuextract $check
