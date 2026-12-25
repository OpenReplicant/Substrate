#!/bin/sh
# Start the stack (deploy/compose.yaml) and wait until it answers. Safe to run again: what runs is left alone.
# The first time, it makes .env and says all that is missing in one message (docs/start.md).
# With MORPHOGEN_ON=host in .env, Morphogen runs on this machine, as a unit of your own systemd, and the rest in containers.
#
#   scripts/up.sh                # all the assistant needs; then scripts/assistant.sh
#   scripts/up.sh SERVICE...     # and these: decider, graph
set -eu
. "$(dirname "$0")/lib.sh"
sh "$ROOT/scripts/settings.sh"

# First everything that can be checked, so that one message says all that is missing or wrong, before anything is changed
problems=
no() { problems="$problems
- $*"; }
engine_ok=
if command -v "$ENGINE" >/dev/null; then
  if ! "$ENGINE" info >/dev/null 2>&1; then no "$ENGINE does not answer: start it, or see \`$ENGINE info\`"
  elif ! "$ENGINE" compose version >/dev/null 2>&1; then no "$ENGINE has no compose: install Docker's compose plugin (docs/start.md)"
  else engine_ok=1; fi
else no "install $ENGINE (or set CONTAINER_ENGINE in $ENV_FILE to the one you have)"; fi
for n in git curl jq; do command -v "$n" >/dev/null || no "install $n"; done

llm=$(env_value LOCAL_LLM_URL)
memory=$(env_value ASSISTANT_MEMORY)
office=$(env_value OFFICE_DIR)
case "$memory" in graph|'') ;; *) no "ASSISTANT_MEMORY must be graph or empty" ;; esac
case "$(env_value COGNEE_KEEP)" in on|'') ;; *) no "COGNEE_KEEP must be on or empty" ;; esac
cognee=; [ -n "$memory" ] && [ "$(env_value COGNEE_KEEP)" != on ] || cognee=on
decider=; llama=
for s in "$@"; do
  case $s in decider) decider=on ;; cognee) cognee=on ;; esac
done
graph=; { [ "$memory" != graph ] && [ -z "$office" ]; } || graph=on
case " $* " in *" graph "*) graph=on ;; esac
embedder=$cognee
[ -z "$graph" ] || [ "$(embedder_url)" != http://embedder:8080/v1 ] || embedder=on

# the chat model: a server elsewhere, or llama.cpp here
here=
if [ -n "$llm" ]; then
  llm=${llm%/}; llm=${llm%/v1}
  if at=$(llm_address "$llm" "$(env_value LOCAL_LLM_URL_TRUST)"); then
    model=$(env_value LOCAL_LLM_URL_MODEL)
    [ -n "$model" ] || no "set LOCAL_LLM_URL_MODEL: the model's name as the server at LOCAL_LLM_URL has it"
    ask=$llm
    case $at in
      'here '*)
        here=${at#here }
        case $llm in *://\[::1\]*) relay_to="TCP6:[::1]:$here" ;; *) relay_to="TCP:127.0.0.1:$here" ;; esac
        ask=$(printf %s "$llm" | sed -E 's#://(host\.containers\.internal|host\.docker\.internal|0\.0\.0\.0)#://127.0.0.1#') ;;
    esac
    # does it answer, and have that model? The key goes through a pipe
    if command -v curl >/dev/null && command -v jq >/dev/null; then
      key=$(env_value LOCAL_LLM_URL_KEY)
      got=$({ [ -z "$key" ] || printf 'header = "Authorization: Bearer %s"\n' "$key"; } |
        curl -s -m 10 -K - -w '\n%{http_code}' "$ask/v1/models" 2>/dev/null) || got=000
      case ${got##*
} in
        000) no "nothing answers at LOCAL_LLM_URL ($llm): start the server, or correct the address" ;;
        401|403) no "the server at LOCAL_LLM_URL refuses the key: set LOCAL_LLM_URL_KEY" ;;
        200)
          ids=$(printf '%s' "${got%
*}" | jq -r '.data[]?.id' 2>/dev/null || true)
          [ -z "$model" ] || [ -z "$ids" ] || printf '%s\n' "$ids" | grep -qxF -e "$model" -e "$model:latest" ||
            no "the server at LOCAL_LLM_URL has no model '$model' in LOCAL_LLM_URL_MODEL. It has: $(printf '%s' "$ids" | head -8 | tr '\n' ' ')" ;;
      esac
    fi
  else no "LOCAL_LLM_URL $at"; fi
else
  llama=on
  models=$(setting LOCAL_LLM_MODELS_DIR "$(env_value DECIDER_MODELS_DIR)")
  file=$(env_value LOCAL_LLM_MODEL)
  if [ -z "$file" ] || [ -z "$models" ]; then
    no "name a model: LOCAL_LLM_MODELS_DIR and LOCAL_LLM_MODEL (a GGUF file), or LOCAL_LLM_URL (a server you have)"
  elif [ ! -f "$models/$file" ]; then no "no model at $models/$file (LOCAL_LLM_MODELS_DIR, LOCAL_LLM_MODEL)"; fi
fi

# the models of the memory
models=$(env_value MEMORY_MODELS_DIR)
if [ -n "$cognee" ] && [ -z "$models" ]; then
  no "Cognee needs MEMORY_MODELS_DIR; or set ASSISTANT_MEMORY=graph, which needs no model"
elif [ -n "$embedder" ]; then
  file=$(setting EMBEDDER_MODEL qwen3-embedding-0.6b/Qwen3-Embedding-0.6B-Q8_0.gguf)
  [ -f "$models/$file" ] || no "no embedder at $models/$file (EMBEDDER_MODEL); or empty MEMORY_MODELS_DIR and the graph finds by words"
  file=$(setting EXTRACTOR_MODEL nuextract-2.0-2b/NuExtract-2.0-2B-Q8_0.gguf)
  [ -z "$cognee" ] || [ -f "$models/$file" ] || no "no extractor at $models/$file (EXTRACTOR_MODEL)"
fi
# the GPU, only when a service that starts uses it
if [ -n "$llama$decider$embedder" ]; then
  if [ ! -e "${SUBSTRATE_DEV:-/dev}/nvidia0" ] || [ ! -e "${SUBSTRATE_DEV:-/dev}/nvidia-uvm" ]; then
    no "no NVIDIA GPU here (/dev/nvidia0, /dev/nvidia-uvm; \`nvidia-smi\` makes them). Without one: set LOCAL_LLM_URL, and leave MEMORY_MODELS_DIR empty with ASSISTANT_MEMORY=graph"
  fi
  lib=$(setting NVIDIA_LIB_DIR /usr/lib/x86_64-linux-gnu)
  for n in libcuda.so.1 libnvidia-ml.so.1 libnvidia-ptxjitcompiler.so.1; do
    [ -e "$lib/$n" ] || no "no $lib/$n: set NVIDIA_LIB_DIR to the folder of the GPU driver's libraries"
  done
fi

MAINTAIN=$(env_value MORPHOGEN_MAINTAIN)
case "$MAINTAIN" in on | '') ;; *) no "MORPHOGEN_MAINTAIN must be on or empty" ;; esac
if [ "$MAINTAIN" = on ]; then
  for n in uv git gh; do command -v "$n" >/dev/null || no "MORPHOGEN_MAINTAIN needs $n"; done
  grep -q '^maintain:' "$ROOT/morphogen.local.yaml" 2>/dev/null ||
    no "MORPHOGEN_MAINTAIN needs \`maintain:\` in morphogen.local.yaml (docs/using.md, \"Morphogen looks after it\")"
fi
[ "$MORPHOGEN_ON" != host ] || command -v systemctl >/dev/null || no "MORPHOGEN_ON=host needs systemd; set MORPHOGEN_ON=container"
[ -z "$office" ] || [ -d "$office" ] || no "OFFICE_DIR is not a folder: $office"
case "$(env_value ASSISTANT_WEB)" in on|'') ;; *) no "ASSISTANT_WEB must be on or empty" ;; esac
[ "$(env_value ASSISTANT_NOTES)" != on ] || [ "$memory" = graph ] || no "ASSISTANT_NOTES needs ASSISTANT_MEMORY=graph"

data="$HOME/.local/share/substrate"
COGNEE_HOME=$(realpath -m "$(setting COGNEE_HOME "$data/cognee")")
ASSISTANT_HOME=$(realpath -m "$(setting ASSISTANT_HOME "$(dirname "$COGNEE_HOME")/assistant")")

# open look-ups: off unless ASSISTANT_OUTSIDE names a model. Its folder is mounted, or handed on, only then
public=
claude=
outside=$(env_value ASSISTANT_OUTSIDE | tr ',' ' ')
for w in $outside; do
  case $w in
    claude)
      [ "$MORPHOGEN_ON" = host ] || no "claude in ASSISTANT_OUTSIDE needs MORPHOGEN_ON=host (docs/using.md, \"Open look-ups\")"
      claude=on ;;
    nvidia) [ -n "$(env_value NVIDIA_API_KEY)" ] || no "nvidia in ASSISTANT_OUTSIDE needs NVIDIA_API_KEY" ;;
    *) no "ASSISTANT_OUTSIDE takes claude and nvidia, not '$w'" ;;
  esac
done
if [ -n "$outside" ]; then
  public=$(public_folder "$(env_value ASSISTANT_PUBLIC_DIR)" "$ASSISTANT_HOME" "$COGNEE_HOME" "$office" 2>&1) || { no "${public#*: }"; public=; }
fi
export ASSISTANT_PUBLIC_DIR="$public"
if [ "$claude" = on ]; then
  CLAUDE_ACP=$(setting CLAUDE_ACP "$(command -v claude-agent-acp || true)")
  CLAUDE_CODE=$(setting CLAUDE_CODE "$(command -v claude || true)")
  [ -x "$CLAUDE_ACP" ] && [ -x "$CLAUDE_CODE" ] || no "claude in ASSISTANT_OUTSIDE needs claude and claude-agent-acp (.env.example)"
  export CLAUDE_ACP CLAUDE_CODE
fi

# the ports on 127.0.0.1 that what starts will take, less those of the services that run already
if [ -n "$engine_ok" ] && command -v ss >/dev/null; then
  # (compose only reads here)
  running=$(compose --profile '*' ps --services --status running 2>/dev/null) ||
    no "compose cannot ask $ENGINE (with Podman: systemctl --user enable --now podman.socket)"
  running=" $(echo $running) "
  [ "$MORPHOGEN_ON" != host ] || ! systemctl --user is-active -q "$UNIT" 2>/dev/null || running="$running morphogen "
  listening=$(ss -ltnH 2>/dev/null | awk '{print $4}')
  taken() {   # SERVICE SETTING DEFAULT
    case $running in *" $1 "*) return 0 ;; esac
    _port=$(setting "$2" "$3")
    ! printf '%s\n' "$listening" | grep -q ":$_port\$" || no "port $_port is in use: stop what holds it, or set $2 to another"
  }
  taken gateway GATEWAY_PORT 8090
  taken morphogen ASSISTANT_PORT 8092
  taken morphogen PAGE_PORT 4322
  taken desktop DESKTOP_PORT 8100
  taken desktop DESKTOP_SANDBOX_PORT 8101
  taken desktop DESKTOP_CHAT_PORT 8111
  taken desktop DESKTOP_LAB_PORT 8112
  taken desktop DESKTOP_GRAPH_PORT 8121
  taken desktop COGNEE_UI_PORT 8807
  [ -z "$graph" ] || taken graph GRAPH_PORT 8120
  if [ -n "$cognee" ]; then
    taken cognee COGNEE_PORT 8096
    taken cognee-ui COGNEE_UI_INNER_PORT 8808
    taken extractor EXTRACTOR_PORT 8093
  fi
  [ -z "$embedder" ] || taken embedder EMBEDDER_PORT 8094
  [ "$(env_value ASSISTANT_WEB)" != on ] || taken web WEB_PORT 8098
  if [ "$MORPHOGEN_ON" = host ]; then
    taken collector COLLECTOR_PORT 13133
    taken morphogen OTLP_PORT 4318
  fi
fi
[ -z "$problems" ] || { printf '%s: before it can start (settings are in %s):%s\n' "$0" "$ENV_FILE" "$problems" >&2; exit 1; }

# what compose is given by name: the folders, and the images built here, each named by all that goes into it (a pin and the
# files in deploy/, or for Morphogen's and the graph's, which are built from their own repositories, the pin)
image() { echo "localhost/substrate-$1:$({ echo "$2"; cat "$ROOT/deploy/$1/"*; } | sha256sum | cut -c1-12)"; }
mkdir -p "$COGNEE_HOME/system" "$COGNEE_HOME/data" "$ASSISTANT_HOME" "$ROOT/.state/traces" "$ROOT/.state/coder" "$ROOT/.state/maintain" "$ROOT/.state/public"
chmod 700 "$COGNEE_HOME" "$ASSISTANT_HOME" "$ROOT/.state/traces" "$ROOT/.state/coder" "$ROOT/.state/maintain"
COGNEE_REF=$(part_field cognee checked)
graph_images
MORPHOGEN_REF=$(part_field morphogen system) VIEWSPACE_REF=$(part_field viewspace checked)
COGNEE_IMAGE=$(image cognee "$COGNEE_REF $GRAPHBOARD_REF") MORPHOGEN_IMAGE=localhost/substrate-morphogen:$(echo "$MORPHOGEN_REF" | cut -c1-12)
DESKTOP_IMAGE=$(image desktop "$VIEWSPACE_REF") CODER_IMAGE=$(image coder "")
KEEP_IMAGE=$(image local-llm "") RELAY_IMAGE=$(image relay "")
COGNEE_ON=$cognee
export COGNEE_HOME ASSISTANT_HOME COGNEE_REF COGNEE_IMAGE MORPHOGEN_REF MORPHOGEN_IMAGE VIEWSPACE_REF DESKTOP_IMAGE CODER_IMAGE KEEP_IMAGE RELAY_IMAGE COGNEE_ON
# what the assistant is made of, so that a change to it starts Morphogen again; compose labels the container with it
ASSISTANT_SUM=$({ cat "$ROOT"/deploy/assistant/* "$ROOT/deploy/recipes.json"; agent_files; } | sha256sum | cut -c1-12)
export ASSISTANT_SUM
if [ "$MORPHOGEN_ON" = host ]; then MORPHOGEN_SYSTEM=$(morphogen_system); fi
# compose is given an empty one when no embedder runs
if [ "$(embedder_url)" != "$(env_value GRAPHBOARD_EMBEDDER_URL)" ]; then export GRAPHBOARD_EMBEDDER_URL=; fi

# the chat model elsewhere: a gateway configuration of its own, named by what is in it, so that a change makes the gateway anew
export LOCAL_LLM_URL="$llm"
if [ -n "$llm" ]; then
  base=$llm
  if [ -n "$here" ]; then
    export LOCAL_LLM_RELAY_TO="$relay_to"
    base="http://llm.internal:8080$(printf %s "$llm" | sed -E 's#^[a-z]+://[^/]*##')"
  fi
  keyed=false; [ -z "$(env_value LOCAL_LLM_URL_KEY)" ] || keyed=true
  made=$(gateway_config "$base" "$model" "$keyed" "$(setting CODER_MODEL local-llm/qwen4-35b-a3b)")
  GATEWAY_CONFIG=$ROOT/.state/gateway-$(printf %s "$made" | sha256sum | cut -c1-12).json
  ( umask 022; rm -f "$ROOT"/.state/gateway-*.json; printf '%s\n' "$made" > "$GATEWAY_CONFIG" )
  export GATEWAY_CONFIG
  if [ "$at" = trusted ]; then where="outside your network, as you said with LOCAL_LLM_URL_TRUST"
  elif [ -n "$here" ]; then where="on this machine"; else where="on your private network"; fi
  echo "the model is $model at $llm, $where: what you write to the assistant, and what it remembers and reads, is sent there"
else
  unset GATEWAY_CONFIG
fi

for n in graphboard cascode morphogen viewspace; do clone "$n"; done   # what the assistant's `read` tool reads

[ "$memory" != graph ] || case " $* " in *" graph "*) ;; *) set -- "$@" graph ;; esac
if [ -n "$office" ]; then
  OFFICE_DIR=$(realpath "$office"); export OFFICE_DIR
  case " $* " in *" graph "*) ;; *) set -- "$@" graph ;; esac
else
  compose --profile office rm -sf office >/dev/null 2>&1 || true   # off is off
fi
case "$(env_value ASSISTANT_WEB)" in
  on) set -- "$@" web ;;
  *) compose --profile web rm -sf web searxng >/dev/null 2>&1 || true ;;
esac
# what .env chose: the model here or the way to yours, and the memory's parts. What it no longer chooses is stopped
[ -z "$llama" ] || set -- "$@" llama
[ -n "$llama" ] || compose --profile llama rm -sf local-llm local-llm-keep >/dev/null 2>&1 || true
[ -z "$here" ] || set -- "$@" llm-here
[ -n "$here" ] || compose --profile llm-here rm -sf llm-relay llm-relay-host >/dev/null 2>&1 || true
[ -z "$cognee" ] || set -- "$@" cognee
[ -n "$cognee" ] || compose --profile cognee rm -sf cognee cognee-ui extractor >/dev/null 2>&1 || true
[ -z "$embedder" ] || set -- "$@" embedder
[ -n "$embedder" ] || compose --profile embedder rm -sf embedder >/dev/null 2>&1 || true
for s in "$@"; do set -- "$@" --profile "$s"; shift; done   # the services' profiles have their names

# Podman 4.9 names a network where compose looks for its id, so compose would recreate every container each time. So only
# those made from another configuration (compose labels each with its hash) are made anew, and all others are kept.
# So every `up` here says --no-recreate, or names what changed: one without either makes anew all that it names
compose_up() {
  want=$(compose "$@" config --hash '*')
  have=$("$ENGINE" ps -a --filter label=com.docker.compose.project="$PROJECT" \
    --format '{{index .Labels "com.docker.compose.service"}} {{index .Labels "com.docker.compose.config-hash"}}')
  changed=$(printf '%s\n--\n%s\n' "$want" "$have" |
    awk '$1 == "--" { h = 1; next } !h { w[$1] = $2; next } $1 in w && w[$1] != $2 { print $1 }')
  # shellcheck disable=SC2086  # names of services
  [ -z "$changed" ] || compose "$@" up -d --no-deps $changed
  compose "$@" up -d --wait --remove-orphans --no-recreate
}

# Morphogen runs in one place: stop it in the other
if [ "$MORPHOGEN_ON" = host ]; then
  ( MORPHOGEN_ON=container; compose rm -sf morphogen >/dev/null 2>&1 ) || true
  # a relay that was killed leaves its socket behind and could not listen again
  [ -n "$(compose ps -q --status running trace-relay)" ] || rm -f "$ROOT/.state/traces/otlp.sock"
else
  systemctl --user stop "$UNIT" 2>/dev/null || true
fi

# the assistant needs Cognee's key, and only a running Cognee gives one
if [ -n "$cognee" ] && [ -z "$(env_value COGNEE_API_KEY)" ]; then
  compose --profile cognee up -d --wait --no-recreate cognee
  cognee_key "http://127.0.0.1:$(setting COGNEE_PORT 8096)" || { echo "$0: Cognee gave no key" >&2; exit 1; }
  echo "made COGNEE_API_KEY"
fi
# and the graph's, when that is its memory or holds the office
if [ -n "$memory$office" ] && [ -z "$(env_value GRAPH_ASSISTANT_KEY)" ]; then
  [ -n "$(compose --profile graph ps -q --status running graph)" ] || compose --profile graph up -d --wait --no-recreate graph
  graph_assistant || { echo "$0: the graph gave the assistant no key" >&2; exit 1; }
  echo "made GRAPH_ASSISTANT_KEY"
fi
notes=$(env_value ASSISTANT_NOTES)
compose_up "$@"
# the board that notes about you are proposed on (S-351), asked of the graph as it runs now
if [ "$notes" = on ]; then
  graph_notes || { echo "$0: the graph did not take the board for notes" >&2; exit 1; }
fi
if [ "$MORPHOGEN_ON" = host ]; then
  settings="PERSON PERSON_ABOUT CASCODE_GATEWAY_KEY ASSISTANT_PRIVATE_KEY DESKTOP_PASSWORD COGNEE_API_KEY ASSISTANT_ASK ASSISTANT_WEB WEB_PORT
    ASSISTANT_MEMORY ASSISTANT_NOTES COGNEE_ON GRAPH_ASSISTANT_KEY OFFICE_DIR GRAPH_PORT GATEWAY_PORT COGNEE_PORT COLLECTOR_PORT ASSISTANT_PORT PAGE_PORT OTLP_PORT"
  [ -z "$outside" ] || settings="$settings ASSISTANT_OUTSIDE ASSISTANT_PUBLIC_DIR ASSISTANT_NIM_MODEL"
  # both are node programs, which a unit of systemd does not find without PATH
  [ "$claude" != on ] || settings="$settings CLAUDE_ACP CLAUDE_CODE PATH"
  made=$({ echo "$MORPHOGEN_SYSTEM $ASSISTANT_HOME $ASSISTANT_SUM"; for n in $settings; do echo "$n=$(env_value "$n")"; done; } |
    sha256sum | cut -c1-64)
  if ! systemctl --user is-active -q "$UNIT" || [ "$made" != "$(cat "$ROOT/.state/morphogen-made" 2>/dev/null)" ]; then
    systemctl --user stop "$UNIT" 2>/dev/null || true
    systemctl --user reset-failed "$UNIT" 2>/dev/null || true
    mkdir -p "$ROOT/.state/morphogen-tmp"
    export SUBSTRATE_ROOT="$ROOT" MORPHOGEN_CONFIG="$ROOT/deploy/assistant/assistant.exs" \
      RELEASE_DISTRIBUTION=none RELEASE_TMP="$ROOT/.state/morphogen-tmp" LANG=C.UTF-8
    names="SUBSTRATE_ROOT MORPHOGEN_CONFIG RELEASE_DISTRIBUTION RELEASE_TMP LANG ASSISTANT_HOME"
    for n in $settings; do
      export "$n=$(env_value "$n")"; names="$names $n"
    done
    set --; for n in $names; do set -- "$@" "--setenv=$n"; done   # by name: no value is on the command line
    systemd-run --user -q --collect --unit="$UNIT" --description="Substrate: Morphogen, running the assistant" \
      -p Restart=always -p RestartSec=2 -p NoNewPrivileges=yes "$@" "$MORPHOGEN_SYSTEM/bin/morphogen" start
    (umask 077; echo "$made" > "$ROOT/.state/morphogen-made")
  fi
  i=0; until curl -sf -o /dev/null "http://127.0.0.1:$(setting ASSISTANT_PORT 8092)/health"; do
    i=$((i + 1)); [ "$i" -lt 60 ] || { echo "$0: Morphogen does not answer; scripts/logs.sh morphogen" >&2; exit 1; }
    sleep 1
  done
fi
# the office last: its board and its key come from the graph as it runs now, and the assistant is there for the first thing that is late
if [ -n "$office" ]; then
  graph_office || { echo "$0: the graph did not take the office" >&2; exit 1; }
  compose_up "$@" --profile office
fi
# since when the assistant runs as it is now, for scripts/live.sh: whether a change that was merged helps in use
started="$ROOT/.state/started.jsonl"
if [ "$(tail -n 1 "$started" 2>/dev/null | jq -r .sum)" != "$ASSISTANT_SUM" ]; then
  as_committed=true; [ -z "$(git -C "$ROOT" status --porcelain -- deploy/assistant deploy/recipes.json agents)" ] || as_committed=false
  jq -cn --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg sum "$ASSISTANT_SUM" --arg commit "$(git -C "$ROOT" rev-parse HEAD)" \
    --argjson as_committed "$as_committed" '{at: $at, sum: $sum, commit: $commit, as_committed: $as_committed}' >> "$started"
fi
# Morphogen looks after all this: what misses its target becomes a pull request (S-354). It is a program of its own, on this machine,
# as it needs git, gh and an author, and none of the keys that the assistant has
if [ "$MAINTAIN" = on ]; then
  kit=$(part_field morphogen kit) made="$(part_field morphogen kit) $(sha256sum < "$ROOT/scripts/up.sh" | cut -c1-12)"   # how it is started is in here
  if ! systemctl --user is-active -q "$MAINTAIN_UNIT" || [ "$made" != "$(cat "$ROOT/.state/maintain-made" 2>/dev/null)" ]; then
    systemctl --user stop "$MAINTAIN_UNIT" 2>/dev/null || true
    systemctl --user reset-failed "$MAINTAIN_UNIT" 2>/dev/null || true
    systemd-run --user -q --collect --unit="$MAINTAIN_UNIT" --description="Substrate: morphogen maintain" --setenv=PATH --setenv=PYTHONUNBUFFERED=1 \
      --working-directory="$ROOT" -p Restart=always -p RestartSec=60 -p NoNewPrivileges=yes -p Nice=10 \
      uv tool run --python '>=3.11' --from "git+https://github.com/OpenReplicant/Morphogen@$kit" morphogen maintain --every 30
    (umask 077; echo "$made" > "$ROOT/.state/maintain-made")
  fi
else
  systemctl --user stop "$MAINTAIN_UNIT" 2>/dev/null || true
fi
echo "the stack is up, Morphogen on the $MORPHOGEN_ON; scripts/down.sh stops it"
[ "$MAINTAIN" != on ] || echo "morphogen maintain runs; its questions are at http://127.0.0.1:$(setting PAGE_PORT 4322) (any name, and DESKTOP_PASSWORD), its log is scripts/logs.sh maintain"
[ -z "$(compose --profile graph ps -q --status running graph)" ] ||
  echo "the graph is at http://127.0.0.1:$(setting GRAPH_PORT 8120) (the key is GRAPH_OWNER_KEY in .env); scripts/graph-load.sh reads the projects into it"
echo "the desktop is at http://127.0.0.1:$(setting DESKTOP_PORT 8100) (sign in as owner; the password is DESKTOP_PASSWORD in .env); scripts/assistant.sh is the terminal's"
