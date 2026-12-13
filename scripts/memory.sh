#!/bin/sh
# Cognee, the memory engine (S-246, S-247), at the commit repos.yaml pins, with graphboard's plugins (graphboard_cognee:
# the NuExtract extractor under the quote rule, POST /graphboard/v1/index). Cognee's own stores (SQLite, LanceDB,
# Ladybug) under COGNEE_HOME; no Postgres. Its two models run in containers on the GPU (deploy/compose.yaml, profile
# memory: extractor and embedder); Cognee makes no other model call, so it needs no gateway key. Access control is on
# (S-250): each dataset (each board) has its own graph and vector store, and every call carries COGNEE_API_KEY
# (X-Api-Key), which this script makes on the first start, logged in as Cognee's default user with COGNEE_PASSWORD.
#
#   scripts/memory.sh                # start the models, then Cognee on 127.0.0.1:COGNEE_PORT (8096), in the foreground
#   scripts/memory.sh --no-models    # Cognee only (the models already run elsewhere, as in a trial)
#   scripts/memory.sh --no-learner   # without the learner's two decision services (below)
#   SUBSTRATE_DRY=1 scripts/memory.sh   # install and write its settings, start nothing, print what would run
#
# graphboard keeps its boards there (S-253), at `cognee: http://127.0.0.1:8096` in ROOT/graphboard.yaml (the default;
# start.sh writes COGNEE_URL there when set). Cognee reads .env from its working folder or any parent, and that file's values win over the
# environment, so COGNEE_HOME must not sit under a folder whose .env holds secrets (checked below).
#
# The learner (graphboard's learner.py, S-258): Cascode serves graphboard's two skills, skills/learner/adopt-term on
# 127.0.0.1:LEARNER_ADOPT_PORT (8098) and skills/learner/match-terms on LEARNER_MATCH_PORT (8099), each `cascode serve`
# from the pinned harness on the host, its models through the gateway (S-259): System 1 the decider, System 2
# SYSTEM2_MODEL. Their decisions and outcomes, the calibration's input, are kept in LEARNER_HOME (beside COGNEE_HOME).
# start.sh names them in graphboard.yaml (`learner:`); they stop when Cognee does.
set -eu
. "$(dirname "$0")/lib.sh"
models=1; learn=1
for a in "$@"; do
  case $a in --no-models) models=0 ;; --no-learner) learn=0 ;; *) echo "$0: unknown option $a" >&2; exit 2 ;; esac
done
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
# The marker holds the requirements' digest, so a change to them installs again.
venv="$home/venv-$(basename "$cognee")"
wanted=$(sha256sum "$ROOT/deploy/cognee/requirements.txt" | cut -c1-64)
if [ "$(cat "$venv/.installed" 2>/dev/null)" != "$wanted" ]; then
  rm -rf "$venv"
  { uv venv -q --python 3.12 "$venv" &&
    uv pip install -q --python "$venv/bin/python" -r "$ROOT/deploy/cognee/requirements.txt" &&
    uv pip install -q --python "$venv/bin/python" --no-deps "$cognee"; } >&2 || { echo "$0: installing Cognee failed" >&2; exit 1; }
  echo "$wanted" > "$venv/.installed"
fi

# Cognee's settings, rewritten each start. The one secret is the default user's password (COGNEE_PASSWORD); the two
# models are local and take no key (the key fields only have to be set). Keys are kept hashed (HASH_API_KEY).
password=$(env_value COGNEE_PASSWORD || true)
[ -n "$password" ] || { echo "$0: COGNEE_PASSWORD is empty; run scripts/settings.sh" >&2; exit 1; }
umask 077
# The server holds 8192 (compose embedder; 16384 does not fit beside the decider, S-252). Cognee counts with TikToken
# when it cannot load Qwen's tokenizer, and a chunk it counted as 8192 came to 8303 on the server (trial, 2026-12-12):
# 1.4% over, so Cognee's cap is 7680, 6.6% under
cat > "$home/.env" <<EOF
# Written by Substrate's scripts/memory.sh (S-247); rewritten at every start
TELEMETRY_DISABLED=1
HF_HUB_DISABLE_IMPLICIT_TOKEN=1
SYSTEM_ROOT_DIRECTORY=$home/system
DATA_ROOT_DIRECTORY=$home/data
COGNEE_LOGS_DIR=$home/logs
ENABLE_BACKEND_ACCESS_CONTROL=true
DEFAULT_USER_PASSWORD=$password
HASH_API_KEY=true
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
EMBEDDING_MAX_COMPLETION_TOKENS=7680
# A cognify that names ontologies (graphboard's gb- keys) follows their equivalences and bridges (S-255); about 5 s
# for gist, BFO and the bridge, 14 s with schema.org, and nothing when no ontology is named
ONTOLOGY_REASONING=owl_rl
EOF
chmod 600 "$home/.env"

# The learner's services: one `cascode serve` per skill. Through the gateway, so the decider is reached as the gateway's
# local/DECIDER_MODEL (--s1-model is Cascode's address when no gateway is set). System 1's calibration is
# LEARNER_HOME/<skill>/calibration.json when there is one (`cascode calibrate --decisions LEARNER_HOME/<skill>/decisions.jsonl
# --source human|s2_audit --bound-to ... --out` writes it; 200 labels per risk level before it sets a threshold), else none:
# `auto` would read the skill's own folder, which here is the pinned graphboard's.
learners=""
if [ "$learn" = 1 ]; then
  harness=$(pinned cascode)
  [ -d "$graphboard/skills/learner/adopt-term" ] || { echo "$0: the pinned graphboard has no skills/learner (Graphboard#11); bump its pin" >&2; exit 1; }
  lhome=$(env_value LEARNER_HOME || true); lhome=$(realpath -m "${lhome:-$(dirname "$home")/learner}")
  s2=$(env_value SYSTEM2_MODEL || true); [ -n "$s2" ] || s2=$(env_value CASCODE_S2_MODEL || true)
  [ -n "$s2" ] || { echo "$0: SYSTEM2_MODEL is empty: the learner hands its unsure decisions to it (--no-learner to start without)" >&2; exit 1; }
  for skill in adopt-term match-terms; do
    case $skill in adopt-term) p=$(env_value LEARNER_ADOPT_PORT || true); p=${p:-8098} ;;
                   match-terms) p=$(env_value LEARNER_MATCH_PORT || true); p=${p:-8099} ;; esac
    learners="$learners $skill:$p"
  done
fi
run="cd $home && PYTHONPATH=$graphboard NUEXTRACT_URL=http://127.0.0.1:$extractor/v1 $venv/bin/python -m graphboard_cognee.server --port $port --extractor nuextract$check"
if [ -n "${SUBSTRATE_DRY:-}" ]; then
  [ "$models" = 0 ] || echo "would start: compose --profile memory up -d extractor embedder"
  for l in $learners; do
    echo "would serve: cascode serve --skill $graphboard/skills/learner/${l%%:*} --arm pair_step --port ${l#*:} --out $lhome/${l%%:*}"
  done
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
# The API key, once: after the server answers, log in and make one, kept in the secrets slot as COGNEE_API_KEY. In the
# background, because the server runs in the foreground below.
if [ -z "$(env_value COGNEE_API_KEY || true)" ]; then
  (
    url=http://127.0.0.1:$port; i=0
    until curl -sf -o /dev/null "$url/health"; do i=$((i + 1)); [ "$i" -lt 300 ] || exit 1; sleep 2; done
    printf '%s' "$password" | python3 -c '
import json, sys, urllib.parse, urllib.request
url, password = sys.argv[1], sys.stdin.read()
form = urllib.parse.urlencode({"username": "default_user@example.com", "password": password}).encode()
token = json.load(urllib.request.urlopen(url + "/api/v1/auth/login", form))["access_token"]
made = urllib.request.Request(url + "/api/v1/auth/api-keys", json.dumps({"name": "substrate"}).encode(),
                              {"Authorization": "Bearer " + token, "content-type": "application/json"})
sys.stdout.write(json.load(urllib.request.urlopen(made))["key"])' "$url" | sec_put COGNEE_API_KEY &&
      echo "$0: made COGNEE_API_KEY (Cognee's key for this stack)" >&2
  ) &
fi
if [ -n "$learners" ]; then
  [ -x "$harness/.venv/bin/cascode" ] || { uv venv -q --python 3.12 "$harness/.venv" &&
    uv pip install -q --python "$harness/.venv/bin/python" "$harness[mcp,claude]"; } >&2
  mkdir -p "$lhome"; chmod 700 "$lhome"
  pids=""
  for l in $learners; do
    skill=${l%%:*}; p=${l#*:}
    cal=auto; [ ! -f "$lhome/$skill/calibration.json" ] || cal=$lhome/$skill/calibration.json
    ( harness_env; cd "$graphboard" &&
      exec "$harness/.venv/bin/cascode" serve --skill "skills/learner/$skill" --arm pair_step --s1-wire systemone \
        --s1-model "$CASCODE_GATEWAY_URL" --s2-model "$s2" --calibration "$cal" --port "$p" --out "$lhome/$skill" \
        >> "$lhome/$skill.log" 2>&1 ) &
    pids="$pids $!"
    echo "$0: learner $skill on 127.0.0.1:$p (log $lhome/$skill.log)" >&2
  done
  trap 'kill $pids 2>/dev/null' EXIT INT TERM
fi
cd "$home"
if [ -z "$learners" ]; then
  PYTHONPATH=$graphboard NUEXTRACT_URL=http://127.0.0.1:$extractor/v1 \
    exec "$venv/bin/python" -m graphboard_cognee.server --port "$port" --extractor nuextract $check
fi
# not exec: the learner's services stop with Cognee (the trap above)
PYTHONPATH=$graphboard NUEXTRACT_URL=http://127.0.0.1:$extractor/v1 \
  "$venv/bin/python" -m graphboard_cognee.server --port "$port" --extractor nuextract $check
