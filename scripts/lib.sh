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
MORPHOGEN_ON=$(setting MORPHOGEN_ON container)
case "$MORPHOGEN_ON" in container|host) ;; *) echo "MORPHOGEN_ON must be container or host, not '$MORPHOGEN_ON'" >&2; exit 1 ;; esac
UNIT=substrate-morphogen.service   # Morphogen on the host: a unit of your own systemd
MAINTAIN_UNIT=substrate-maintain.service   # `morphogen maintain`, always on the host: it needs git, gh and the author
PROJECT=$(setting COMPOSE_PROJECT_NAME substrate)   # as compose names it, and its containers, network and volumes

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

# The graph's API, asked as its owner: PATH and a body in JSON. The key goes through a pipe, never on a command line.
graph_api() {
  printf 'header = "Authorization: Bearer %s"\n' "$(env_value GRAPH_OWNER_KEY)" |
    curl -sSf -K - --json "$2" "http://127.0.0.1:$(setting GRAPH_PORT 8120)/api/$1"
}

# Passages of BOARD get the vectors that recall finds likeness by, when there is an embedder: Graphboard's step `embed` works
# only on the boards it may write to
graph_embed() {
  [ -z "$(env_value GRAPHBOARD_EMBEDDER_URL)" ] || graph_api access "{\"board\":\"$1\",\"principal\":\"embed\",\"level\":\"write\"}" >/dev/null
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

# Who the assistant works for, as a record has it (PERSON; empty: User), and as deploy/assistant/assistant.exs does
person_name() { setting PERSON User; }

# Notes about you (S-351): the board `people`, private to its owner; the assistant reads it and may propose one action there, which waits for a yes
graph_notes() {
  graph_api add "$(jq -cn --arg name "$(person_name)" '($name | ascii_downcase | gsub("[^a-z0-9]+"; "-") | gsub("^-|-$"; "")) as $key
    | {board: "people", nodes: [{type: "Person", key: (if $key == "" then "user" else $key end), name: $name}]}')" >/dev/null &&
    graph_api access '{"board":"people","principal":"assistant","level":"read"}' >/dev/null &&
    graph_api allow '{"board":"people","action":"note about them","ask":"agents","propose":"read"}' >/dev/null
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

# Cognee's API key (S-250), made once: log in to Cognee at URL as its default user, ask for a key, keep it in .env.
# The password, the token and the key go through pipes, never on a command line.
cognee_key() {
  _token=$(env_value COGNEE_PASSWORD | curl -sSf --data-urlencode username=default_user@example.com \
    --data-urlencode password@- "$1/api/v1/auth/login" | jq -er .access_token) || return 1
  printf 'header = "Authorization: Bearer %s"\n' "$_token" |
    curl -sSf -K - --json '{"name":"substrate"}' "$1/api/v1/auth/api-keys" | jq -er .key | env_put COGNEE_API_KEY
}
