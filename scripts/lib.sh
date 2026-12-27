# Shared by the scripts: where things are, the settings in .env, compose, and Morphogen's release.
# shellcheck shell=sh

ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENV_FILE="${SUBSTRATE_ENV_FILE:-$ROOT/.env}"

# a setting's value (empty if unset): the environment wins, then .env; one pair of quotes around a value goes
env_value() {
  eval "_v=\${$1:-}"
  if [ -n "$_v" ]; then printf '%s' "$_v"; return; fi
  [ -f "$ENV_FILE" ] || return 0
  sed -n "s/^$1=//p" "$ENV_FILE" | tail -1 | sed -e 's/^"\(.*\)"$/\1/' -e t -e "s/^'\(.*\)'\$/\1/" | tr -d '\n'
}
setting() { _s=$(env_value "$1"); printf '%s' "${_s:-$2}"; }   # NAME DEFAULT

# set NAME in .env to the value on stdin, which is never an argument of a program; `empty` as $2 lets it be nothing
env_put() {
  _new=$(cat)
  [ -n "$_new" ] || [ "${2:-}" = empty ] || { echo "$0: no value for $1" >&2; return 1; }
  # the mode is set before anything is written: a folder's default ACL overrides umask
  ( : > "$ENV_FILE.new" && chmod 600 "$ENV_FILE.new" &&
    V=$_new awk -v n="$1" 'index($0, n "=") == 1 { if (!d) print n "=" ENVIRON["V"]; d = 1; next } { print }
      END { if (!d) print n "=" ENVIRON["V"] }' "$ENV_FILE" > "$ENV_FILE.new" ) && mv "$ENV_FILE.new" "$ENV_FILE"
}

ENGINE=$(setting CONTAINER_ENGINE podman)
case "$ENGINE" in docker|podman) ;; *) echo "CONTAINER_ENGINE must be docker or podman, not '$ENGINE'" >&2; exit 1 ;; esac
# What works on your files (Morphogen, the coder, the office) runs as you. Podman does that with keep-id (compose.yaml's
# default); Docker has none, so there the containers are given your user
if [ "$ENGINE" = docker ]; then
  SUBSTRATE_USER="$(id -u):$(id -g)" SUBSTRATE_USERNS='' SUBSTRATE_OFFICE_USERNS=''
  export SUBSTRATE_USER SUBSTRATE_USERNS SUBSTRATE_OFFICE_USERNS
fi
MORPHOGEN_ON=$(setting MORPHOGEN_ON container)
case "$MORPHOGEN_ON" in container|host) ;; *) echo "MORPHOGEN_ON must be container or host, not '$MORPHOGEN_ON'" >&2; exit 1 ;; esac
PROJECT=$(setting COMPOSE_PROJECT_NAME substrate)   # as compose names it, and its containers, network and volumes
UNIT=$PROJECT-morphogen.service   # Morphogen on the host: a unit of your own systemd
RESTART_UNIT=$PROJECT-restart   # what crashed is started again, by a timer (scripts/restart.sh)
MAINTAIN_UNIT=$PROJECT-maintain.service   # `morphogen maintain`, always on the host: it needs git, gh and the author

compose() {
  # one container at a time (S-269): Podman 4.9, creating several keep-id containers at once, gave some a user
  # namespace with only the user's id in it and once crashed its API service
  export COMPOSE_PARALLEL_LIMIT="${COMPOSE_PARALLEL_LIMIT:-1}"
  if [ "$MORPHOGEN_ON" = host ]; then set -- -f "$ROOT/deploy/compose.host.yaml" "$@"; fi
  "$ENGINE" compose --env-file "$ENV_FILE" -f "$ROOT/deploy/compose.yaml" "$@"
}

# a part's field in repos.yaml (FIELD of PART), read only inside that part
part_field() { awk -v n="$1:" -v f="$2:" '$1==n{m=1;next} m&&/^[a-z]/{exit} m&&$1==f{print $2; exit}' "$ROOT/repos.yaml"; }

# a part's clone in repos/, made when missing
clone() { [ -d "$ROOT/repos/$1/.git" ] || git clone -q "$(part_field "$1" url)" "$ROOT/repos/$1" >&2; }

# The graph's two images, from Graphboard at repos.yaml's pin and named by it, so that a new pin is a new image
graph_images() {
  GRAPHBOARD_REF=$(part_field graphboard checked)
  GRAPH_IMAGE=localhost/substrate-graph:$(echo "$GRAPHBOARD_REF" | cut -c1-12)
  GRAPH_DB_IMAGE=localhost/substrate-graph-db:$(echo "$GRAPHBOARD_REF" | cut -c1-12)
  export GRAPHBOARD_REF GRAPH_IMAGE GRAPH_DB_IMAGE
}

# The gateway runs as a user of its own and keeps its call log in a volume. Podman gives a new volume to that user; Docker
# leaves it root's, and the gateway cannot start. Docker gives an empty volume the owner of the image's folder that it is first
# mounted on, so it is first mounted on one of the user's: /app/data. A volume with a log in it is left as it is (S-373)
docker_gateway_logs() {
  [ "$ENGINE" = docker ] || return 0
  _v=${PROJECT}_gateway-logs
  "$ENGINE" volume inspect "$_v" >/dev/null 2>&1 ||
    "$ENGINE" volume create --label com.docker.compose.project="$PROJECT" --label com.docker.compose.volume=gateway-logs "$_v" >/dev/null || return 1
  "$ENGINE" run --rm --network none --cap-drop ALL -v "$_v:/app/data" --entrypoint true "$(compose config --images gateway)"
}

# For MORPHOGEN_ON=host: Morphogen's system layer (S-321) at repos.yaml's `system:` commit, built on this machine as a
# release (compose builds its own, for Alpine: the target `system` of Morphogen's Containerfile). Needs mix (Elixir 1.18.4 on OTP 27.3.4)
# and, for a new commit, GitHub, for its one dependency, Cascode. Prints the release's folder.
morphogen_system() {
  _pin=$(part_field morphogen system)
  _dir="$ROOT/.state/morphogen-system-$(echo "$_pin" | cut -c1-7)"
  if [ ! -x "$_dir/bin/morphogen" ]; then
    _mix=$(command -v mix || echo "$HOME/.local/bin/mix")
    [ -x "$_mix" ] || { echo "$0: Morphogen's system layer needs mix (Elixir 1.18.4 on OTP 27.3.4) to be built" >&2; return 1; }
    clone morphogen
    git -C "$ROOT/repos/morphogen" cat-file -e "$_pin^{commit}" 2>/dev/null || git -C "$ROOT/repos/morphogen" fetch -q origin >&2
    rm -rf "$_dir" "$_dir.src"; mkdir -p "$_dir.src"
    git -C "$ROOT/repos/morphogen" archive "$_pin" system | tar -x -C "$_dir.src"
    ( cd "$_dir.src/system" && PATH="$(dirname "$_mix"):$PATH" && export PATH MIX_ENV=prod LANG=C.UTF-8 &&
      mix deps.get && mix release --path "$_dir.new" ) >&2 || { echo "$0: building Morphogen's system layer failed" >&2; return 1; }
    mv "$_dir.new" "$_dir"; rm -rf "$_dir.src"
  fi
  echo "$_dir"
}

# The folder that open look-ups read (ASSISTANT_OUTSIDE) may be sent to a model outside, so it is not one that holds what is private: not
# your home, .env, or where the assistant, memory and the office keep things (KEPT), nor inside those or a hidden folder of your home.
# Prints its real path.
public_folder() {   # FOLDER KEPT...
  [ -n "$1" ] && [ -d "$1" ] || { echo "$0: ASSISTANT_PUBLIC_DIR is not a folder: '$1'" >&2; return 1; }
  _d=$(realpath "$1"); shift
  _home=$(realpath "$HOME")
  case $_d in /|"$_home"/.*) echo "$0: ASSISTANT_PUBLIC_DIR may hold what is private: $_d" >&2; return 1 ;; esac
  for _k in "$_home" "$ENV_FILE" "$ROOT/.state" "$@"; do
    [ -n "$_k" ] || continue
    _k=$(realpath -m "$_k")
    case $_k/ in "$_d"/*) echo "$0: ASSISTANT_PUBLIC_DIR holds what is private ($_k): $_d" >&2; return 1 ;; esac
    [ "$_k" = "$_home" ] || case $_d/ in "$_k"/*) echo "$0: ASSISTANT_PUBLIC_DIR is in what is private ($_k)" >&2; return 1 ;; esac
  done
  printf '%s' "$_d"
}

# The embedder that the graph may ask (empty: none, and recall goes by words alone). The stack's own one runs only when
# MEMORY_MODELS_DIR says where its model is
embedder_url() {
  _u=$(env_value GRAPHBOARD_EMBEDDER_URL)
  [ "$_u" != http://embedder:8080/v1 ] || [ -n "$(env_value MEMORY_MODELS_DIR)" ] || _u=
  printf '%s' "$_u"
}

# LOCAL_LLM_URL, a model server that is not ours: what is sent there is private, so only an address on this machine or a
# private network is taken. Any other needs TRUSTED (LOCAL_LLM_URL_TRUST) to be its host, and https. A name is not looked
# up, since what it points to can change: it counts as outside. Prints `here PORT`, `private` or `trusted`; else why not.
llm_address() {   # URL TRUSTED
  _no() { printf '%s\n' "$1"; return 1; }
  case $1 in
    *[[:space:]\"\'\\?#@]*) _no "holds a space, a quote, \\, ?, # or @: give the address alone, and a key in LOCAL_LLM_URL_KEY"; return 1 ;;
    http://*|https://*) ;;
    *) _no "does not start with http:// or https://"; return 1 ;;
  esac
  _a=${1#*://}; _a=${_a%%/*}
  case $_a in
    \[*\]|\[*\]:*) _h=${_a#\[}; _h=${_h%%\]*}; _p=${_a#*\]}; _p=${_p#:} ;;
    *:*:*|*\[*|*\]*) _no "has an address that cannot be read (an IPv6 one goes in [ ])"; return 1 ;;
    *:*) _h=${_a%:*}; _p=${_a##*:} ;;
    *) _h=$_a; _p= ;;
  esac
  _h=$(printf %s "$_h" | tr 'A-Z' 'a-z')
  [ -n "$_h" ] || { _no "names no host"; return 1; }
  case $_p in *[!0-9]*) _no "has a port that is not a number"; return 1 ;; esac
  _o='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
  _ip4=; ! printf %s "$_h" | grep -qxE "($_o\.){3}$_o" || _ip4=1
  _here=
  case $_h in localhost|::1|host.containers.internal|host.docker.internal) _here=1 ;; 127.*|0.0.0.0) _here=$_ip4 ;; esac
  if [ -n "$_here" ]; then
    case $1 in https://*) _no "is https on this machine: give the server's http:// address"; return 1 ;; esac
    echo "here ${_p:-80}"; return 0
  fi
  case $_h in
    10.*|192.168.*|169.254.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) [ -z "$_ip4" ] || { echo private; return 0; } ;;
    f[cd][0-9a-f][0-9a-f]:*) echo private; return 0 ;;
  esac
  [ "$(printf %s "$2" | tr 'A-Z' 'a-z')" = "$_h" ] ||
    { _no "is not on this machine or a private network ($_h), and what you write would be sent there. If you trust it with that, set LOCAL_LLM_URL_TRUST=$_h"; return 1; }
  case $1 in http://*) _no "is outside your network and not https"; return 1 ;; esac
  echo trusted
}

# The gateway's configuration with its provider `local-llm` at another server: BASE is the address without /v1, MODEL what
# that server calls the model. The names that deploy/recipes.json and the coder use for it stay, as the gateway's aliases.
# No key is written: the file names the variable that holds it
gateway_config() {   # BASE MODEL KEYED(true|false) NAME...
  _base=$1 _model=$2 _keyed=$3; shift 3
  jq --arg url "$_base" --arg model "$_model" --argjson keyed "$_keyed" --slurpfile recipes "$ROOT/deploy/recipes.json" \
    '.providers["local-llm"] |= (.network_config.base_url = $url
      | .keys[0].aliases = ([($recipes[0].classes[].models[]), $ARGS.positional[]
          | select(startswith("local-llm/")) | ltrimstr("local-llm/") | {(.): $model}] | add)
      | if $keyed then .keys[0].value = "env.LOCAL_LLM_URL_KEY" else . end)' \
    "$ROOT/deploy/gateway/config.json" --args -- "$@"
}

# The same when the model leaves the graphics card while nobody uses it (LOCAL_LLM_IDLE_MIN): it is asked through Morphogen, which starts it. The
# models are named, since the gateway lists only those when the server does not answer
gateway_turns() {   # NAME...: the models that are asked for beside those of the recipes
  jq --slurpfile recipes "$ROOT/deploy/recipes.json" \
    '.providers["local-llm"] |= (.network_config.base_url = "http://morphogen:4320/use/local-llm"
      | .keys[0].models = ([($recipes[0].classes[].models[]), $ARGS.positional[]
          | select(startswith("local-llm/")) | ltrimstr("local-llm/")] | unique))' \
    "$ROOT/deploy/gateway/config.json" --args -- "$@"
}

# The graph's API, asked as its owner: PATH and a body in JSON. The key goes through a pipe, never on a command line.
graph_api() {
  printf 'header = "Authorization: Bearer %s"\n' "$(env_value GRAPH_OWNER_KEY)" |
    curl -sSf -K - --json "$2" "http://127.0.0.1:$(setting GRAPH_PORT 8120)/api/$1"
}

# Passages of BOARD get the vectors that recall finds likeness by, when there is an embedder: Graphboard's step `embed` works
# only on the boards it may write to
graph_embed() {
  [ -z "$(embedder_url)" ] || graph_api access "{\"board\":\"$1\",\"principal\":\"embed\",\"level\":\"write\"}" >/dev/null
}

# The assistant in the graph (S-345), made once: an agent of its own that reads and writes the board `conversations` and
# nothing else. Its key is given only this once, and is kept in .env.
graph_assistant() {
  graph_api add '{"board":"conversations"}' >/dev/null || return 1
  graph_api principals '{"name":"assistant","kind":"agent"}' | jq -er .key | env_put GRAPH_ASSISTANT_KEY || return 1
  graph_api access '{"board":"conversations","principal":"assistant","level":"write"}' >/dev/null && graph_embed conversations
}

# Your own agents (agents/README.md), as scripts/up.sh reads them to tell that one changed
agent_files() {
  for _f in "$ROOT"/agents/*.md; do
    case ${_f##*/} in README.md | '*.md') ;; *) printf '%s\n' "${_f##*/}"; cat "$_f" ;; esac
  done
}

# Your own services (services/README.md): their files, and the containers they name, with a | between them
service_files() {
  for _f in "$ROOT"/services/*.json; do
    [ ! -e "$_f" ] || { printf '%s\n' "$_f"; cat "$_f"; }
  done
}
service_containers() {
  _all=
  for _f in "$ROOT"/services/*.json; do
    [ -e "$_f" ] || continue
    _one=$(jq -er '.container | strings | select(test("^[A-Za-z0-9_-]+$"))' "$_f") ||
      { echo "$_f: it needs the name of a container (services/README.md)" >&2; return 1; }
    _all="${_all:+$_all|}$_one"
  done
  printf %s "$_all"
}

# Who the assistant works for, as a record has it (PERSON; empty: User), and as deploy/assistant/assistant.exs does
person_name() { setting PERSON User; }

# Notes about you (S-351): the board `people`, private to its owner; the assistant reads it and may propose one action there, which waits for a yes
graph_notes() {
  graph_api add "$(jq -cn --arg name "$(person_name)" '($name | ascii_downcase | gsub("[^a-z0-9]+"; "-") | gsub("^-|-$"; "")) as $key
    | {board: "people", nodes: [{type: "Person", key: (if $key == "" then "user" else $key end), name: $name}]}')" >/dev/null &&
    graph_api access '{"board":"people","principal":"assistant","level":"read"}' >/dev/null &&
    graph_api allow '{"board":"people","action":"note about them","ask":"agents","propose":"read"}' >/dev/null
}

# The projects of the project manager (S-387), NAMES with commas or spaces between: on the board `projects`, where scripts/graph-load.sh puts pull requests
# and decisions too. The assistant's key reads it and may propose to-dos, which wait for a yes. One whose day is over is told as late
graph_projects() {
  graph_api add "$(jq -cn --arg names "$1" '{board: "projects", nodes: [$names | splits("[, ]+") | select(. != "") | sub(".*/"; "") | {type: "Project", key: ascii_downcase, name: .}]}')" >/dev/null &&
    graph_api access '{"board":"projects","principal":"assistant","level":"read"}' >/dev/null && graph_embed projects || return 1
  for _a in "add a to-do" "say how it stands" "change its day" "assign it"; do
    graph_api allow "{\"board\":\"projects\",\"action\":\"$_a\",\"ask\":\"agents\",\"propose\":\"read\"}" >/dev/null || return 1
  done
  graph_api expectations '{"board":"projects","expectation":{"name":"done by its day","of":{"type":"Todo"},"from":"Due","days":0,"until":{"property":"Status","is":["completed","cancelled"]}}}' >/dev/null
}

# The stack in the graph (S-368): the board `stack` has the parts of the map (the file that `morphogen maintain` writes for the lab) and what
# needs what, less what has gone from it. The assistant's program tells it every 15 seconds which of them work (deploy/assistant/assistant.exs), and one
# rule says what follows: what needs a part that stops does not work within a minute. How often that comes true the graph counts itself
graph_stack() {
  graph_api add '{"board":"stack"}' >/dev/null &&
    graph_api access '{"board":"stack","principal":"assistant","level":"write"}' >/dev/null &&
    graph_api rules '{"board":"stack","rule":{"name":"what needs it stops too","when":{"works":"no"},"links":["depends_on"],"way":"in","then":{"works":"no"},"within":60}}' >/dev/null || return 1
  _map=$ROOT/.state/maintain/map.json
  [ -s "$_map" ] || return 0
  _new=$(jq -c '(.parts | map(select(.kind == "Component"))) as $parts | ($parts | map({(.id): ["Component", .name]}) | add // {}) as $of
    | {board: "stack", origin: "map",
       nodes: ($parts | map({type: "Component", key: .name, name: .title, props: ({about, type, lifecycle} | map_values(select(. != null)))})),
       edges: ([(.links[] | [$of[.from], "depends_on", $of[.to]]), ($parts[] | [$of[.id], "part_of", $of[.parent // ""]])]
         | map(select(.[0] and .[2] and .[0] != .[2]) | {source: .[0], relation: .[1], target: .[2]}) | unique)}' "$_map") || return 1
  _gone=$(printf 'header = "Authorization: Bearer %s"\n' "$(env_value GRAPH_OWNER_KEY)" |
    curl -sSf -K - "http://127.0.0.1:$(setting GRAPH_PORT 8120)/api/graph?boards=stack" |
    jq -c --argjson new "$_new" '(.nodes | map({(.id): [.type, .key]}) | add // {}) as $is
      | {board: "stack", nodes: ([.nodes[] | select(.type == "Component") | [.type, .key]] - [$new.nodes[] | [.type, .key]]),
         edges: [.edges[] | select(.origin == "map" and ({source: $is[.source], relation, target: $is[.target]} as $e | $new.edges | index([$e]) | not)) | .id]}') || return 1
  printf %s "$_gone" | jq -e '.nodes == [] and .edges == []' >/dev/null || graph_api forget "$_gone" >/dev/null || return 1
  # an end of a link that the graph does not know is said, not refused
  graph_api add "$_new" | jq -e '.missing == []' >/dev/null && graph_embed stack
}

# The office (S-347): the board `office`, which only what reads the folder may write; the assistant reads it and proposes.
# The key is made once. What may be done there and what is expected is said again each time
graph_office() {
  graph_api add '{"board":"office"}' >/dev/null || return 1
  if [ -z "$(env_value GRAPH_OFFICE_KEY)" ]; then
    graph_api principals '{"name":"office","kind":"agent"}' | jq -er .key | env_put GRAPH_OFFICE_KEY || return 1
  fi
  graph_api access '{"board":"office","principal":"office","level":"write"}' >/dev/null &&
    graph_api access '{"board":"office","principal":"assistant","level":"read"}' >/dev/null && graph_embed office || return 1
  for _a in "expect it later" "draft a follow-up"; do
    graph_api allow "{\"board\":\"office\",\"action\":\"$_a\",\"ask\":\"agents\",\"propose\":\"read\"}" >/dev/null || return 1
  done
  _f=$(setting OFFICE_EXPECTS "$ROOT/deploy/assistant/expectations.json")
  jq -e 'type == "array"' "$_f" >/dev/null || { echo "$0: OFFICE_EXPECTS is not a list in JSON: $_f" >&2; return 1; }
  jq -c '.[] | {board: "office", expectation: .}' "$_f" |
    while IFS= read -r _e; do graph_api expectations "$_e" >/dev/null || exit 1; done
}
