#!/bin/sh
# Start the stack (deploy/compose.yaml) and wait until it answers. Safe to run again: what runs is left alone.
# With MORPHOGEN_ON=host in .env, Morphogen runs on this machine, as a unit of your own systemd, and the rest in containers.
#
#   scripts/up.sh                # all the assistant needs; then scripts/assistant.sh
#   scripts/up.sh SERVICE...     # and these: decider, graph
set -eu
. "$(dirname "$0")/lib.sh"
sh "$ROOT/scripts/settings.sh"
for n in LOCAL_LLM_MODEL MEMORY_MODELS_DIR; do
  [ -n "$(env_value $n)" ] || { echo "$0: set $n in $ENV_FILE" >&2; exit 1; }
done

# what compose is given by name: the folders, and the images built here, each named by all that goes into it (a pin and the
# files in deploy/, or for Morphogen's and the graph's, which are built from their own repositories, the pin)
image() { echo "localhost/substrate-$1:$({ echo "$2"; cat "$ROOT/deploy/$1/"*; } | sha256sum | cut -c1-12)"; }
data="$HOME/.local/share/substrate"
COGNEE_HOME=$(realpath -m "$(setting COGNEE_HOME "$data/cognee")")
ASSISTANT_HOME=$(realpath -m "$(setting ASSISTANT_HOME "$(dirname "$COGNEE_HOME")/assistant")")
mkdir -p "$COGNEE_HOME" "$ASSISTANT_HOME" "$ROOT/.state/traces" "$ROOT/.state/coder" "$ROOT/.state/maintain" "$ROOT/.state/public"
chmod 700 "$COGNEE_HOME" "$ASSISTANT_HOME" "$ROOT/.state/traces" "$ROOT/.state/coder" "$ROOT/.state/maintain"
COGNEE_REF=$(part_field cognee checked)
graph_images
MORPHOGEN_REF=$(part_field morphogen system) VIEWSPACE_REF=$(part_field viewspace checked)
COGNEE_IMAGE=$(image cognee "$COGNEE_REF $GRAPHBOARD_REF") MORPHOGEN_IMAGE=localhost/substrate-morphogen:$(echo "$MORPHOGEN_REF" | cut -c1-12)
DESKTOP_IMAGE=$(image desktop "$VIEWSPACE_REF") CODER_IMAGE=$(image coder "")
KEEP_IMAGE=$(image local-llm "")
export COGNEE_HOME ASSISTANT_HOME COGNEE_REF COGNEE_IMAGE MORPHOGEN_REF MORPHOGEN_IMAGE VIEWSPACE_REF DESKTOP_IMAGE CODER_IMAGE KEEP_IMAGE
# what the assistant is made of, so that a change to it starts Morphogen again; compose labels the container with it
ASSISTANT_SUM=$({ cat "$ROOT"/deploy/assistant/* "$ROOT/deploy/recipes.json"; agent_files; } | sha256sum | cut -c1-12)
export ASSISTANT_SUM
if [ "$MORPHOGEN_ON" = host ]; then MORPHOGEN_SYSTEM=$(morphogen_system); fi
MAINTAIN=$(env_value MORPHOGEN_MAINTAIN)
case "$MAINTAIN" in on | '') ;; *) echo "$0: MORPHOGEN_MAINTAIN must be on or empty" >&2; exit 1 ;; esac
if [ "$MAINTAIN" = on ]; then
  for n in uv git gh; do command -v "$n" >/dev/null || { echo "$0: MORPHOGEN_MAINTAIN needs $n" >&2; exit 1; }; done
  grep -q '^maintain:' "$ROOT/morphogen.local.yaml" 2>/dev/null ||
    { echo "$0: MORPHOGEN_MAINTAIN needs \`maintain:\` in morphogen.local.yaml (README, \"Morphogen looks after it\")" >&2; exit 1; }
fi
for n in graphboard cascode morphogen viewspace; do clone "$n"; done   # what the assistant's `read` tool reads

memory=$(env_value ASSISTANT_MEMORY)
case "$memory" in
  graph) case " $* " in *" graph "*) ;; *) set -- "$@" graph ;; esac ;;
  '') ;;
  *) echo "$0: ASSISTANT_MEMORY must be graph or empty" >&2; exit 1 ;;
esac

office=$(env_value OFFICE_DIR)
if [ -n "$office" ]; then
  [ -d "$office" ] || { echo "$0: OFFICE_DIR is not a folder: $office" >&2; exit 1; }
  OFFICE_DIR=$(realpath "$office"); export OFFICE_DIR
  case " $* " in *" graph "*) ;; *) set -- "$@" graph ;; esac
else
  compose --profile office rm -sf office >/dev/null 2>&1 || true   # off is off
fi

case "$(env_value ASSISTANT_WEB)" in
  on) set -- "$@" web ;;
  '') compose --profile web rm -sf web searxng >/dev/null 2>&1 || true ;;   # off is off
  *) echo "$0: ASSISTANT_WEB must be on or empty" >&2; exit 1 ;;
esac
# open look-ups: off unless ASSISTANT_OUTSIDE names a model. Its folder is mounted, or handed on, only then
public=
claude=
outside=$(env_value ASSISTANT_OUTSIDE | tr ',' ' ')
for w in $outside; do
  case $w in
    claude)
      [ "$MORPHOGEN_ON" = host ] || { echo "$0: claude in ASSISTANT_OUTSIDE needs MORPHOGEN_ON=host (README, \"Open look-ups\")" >&2; exit 1; }
      claude=on ;;
    nvidia) [ -n "$(env_value NVIDIA_API_KEY)" ] || { echo "$0: nvidia in ASSISTANT_OUTSIDE needs NVIDIA_API_KEY" >&2; exit 1; } ;;
    *) echo "$0: ASSISTANT_OUTSIDE takes claude and nvidia, not '$w'" >&2; exit 1 ;;
  esac
done
if [ -n "$outside" ]; then
  public=$(public_folder "$(env_value ASSISTANT_PUBLIC_DIR)" "$ASSISTANT_HOME" "$COGNEE_HOME" "$(env_value OFFICE_DIR)")
fi
export ASSISTANT_PUBLIC_DIR="$public"
if [ "$claude" = on ]; then
  CLAUDE_ACP=$(setting CLAUDE_ACP "$(command -v claude-agent-acp || true)")
  CLAUDE_CODE=$(setting CLAUDE_CODE "$(command -v claude || true)")
  [ -x "$CLAUDE_ACP" ] && [ -x "$CLAUDE_CODE" ] ||
    { echo "$0: claude in ASSISTANT_OUTSIDE needs claude and claude-agent-acp (.env.example)" >&2; exit 1; }
  export CLAUDE_ACP CLAUDE_CODE
fi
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
if [ -z "$(env_value COGNEE_API_KEY)" ]; then
  compose up -d --wait --no-recreate cognee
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
[ "$notes" != on ] || [ "$memory" = graph ] || { echo "$0: ASSISTANT_NOTES needs ASSISTANT_MEMORY=graph" >&2; exit 1; }
compose_up "$@"
# the board that notes about you are proposed on (S-351), asked of the graph as it runs now
if [ "$notes" = on ]; then
  graph_notes || { echo "$0: the graph did not take the board for notes" >&2; exit 1; }
fi
if [ "$MORPHOGEN_ON" = host ]; then
  settings="PERSON PERSON_PRONOUN PERSON_BUILDS CASCODE_GATEWAY_KEY ASSISTANT_PRIVATE_KEY DESKTOP_PASSWORD COGNEE_API_KEY ASSISTANT_ASK ASSISTANT_WEB WEB_PORT
    ASSISTANT_MEMORY ASSISTANT_NOTES GRAPH_ASSISTANT_KEY OFFICE_DIR GRAPH_PORT GATEWAY_PORT COGNEE_PORT COLLECTOR_PORT ASSISTANT_PORT PAGE_PORT OTLP_PORT"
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
