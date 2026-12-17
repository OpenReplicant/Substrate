# Shared by the scripts: where things are, which runtime and engine, and compose over deploy/compose.yaml.
# shellcheck shell=sh

ROOT=$(cd "$(dirname "$0")/.." && pwd)
case "$ROOT" in */scripts) ROOT=$(dirname "$ROOT") ;; esac   # sourced from scripts/runtime/
ENV_FILE="${SUBSTRATE_ENV_FILE:-$ROOT/.env}"   # a contract run points the env backend at a throwaway file

# a value as written in .env (empty if unset)
env_file_value() {
  [ -f "$ENV_FILE" ] || return 0   # no .env yet (before bootstrap or up.sh): every setting is empty
  # the quotes around the value go (one pair, double or single); quotes inside it stay
  sed -n "s/^$1=//p" "$ENV_FILE" | tail -1 | sed -e 's/^"\(.*\)"$/\1/' -e t -e "s/^'\(.*\)'\$/\1/"
}

# is NAME one of the secrets (deploy/secrets.txt)?
is_secret() { grep -q "^$1[[:space:]]" "$ROOT/deploy/secrets.txt"; }
secret_names() { sed -n 's/^\([A-Z][A-Z0-9_]*\)[[:space:]].*/\1/p' "$ROOT/deploy/secrets.txt"; }

# a setting's value (empty if unset): the environment wins; a secret comes from the secrets slot
env_value() {
  eval "current=\${$1:-}"
  if [ -n "$current" ]; then printf '%s' "$current"; return; fi
  if [ "${SECRETS:-env}" != env ] && is_secret "$1"; then sec_get "$1"; return; fi
  env_file_value "$1"
}

# put every secret into this process's environment, for compose's ${...} and the tools container. Only needed
# when secrets are not in .env; values stay in memory.
secrets_export() {
  [ "${SECRETS:-env}" = env ] && return 0
  [ -n "${_SECRETS_EXPORTED:-}" ] && return 0
  for name in $(secret_names); do
    v=$(sec_get "$name") || return 1
    [ -n "$v" ] && export "$name=$v"
  done
  _SECRETS_EXPORTED=1
}

ENGINE=$(env_value CONTAINER_ENGINE)
ENGINE=${ENGINE:-podman}
case "$ENGINE" in
  docker|podman) ;;
  *) echo "CONTAINER_ENGINE must be docker or podman, not '$ENGINE'" >&2; exit 1 ;;
esac

RUNTIME=$(env_value RUNTIME)
RUNTIME=${RUNTIME:-compose}
[ -f "$ROOT/scripts/runtime/$RUNTIME.sh" ] || { echo "RUNTIME '$RUNTIME' has no scripts/runtime/$RUNTIME.sh" >&2; exit 1; }

SECRETS=$(env_file_value SECRETS)
SECRETS=${SECRETS:-env}
[ -f "$ROOT/scripts/secrets/$SECRETS.sh" ] || { echo "SECRETS '$SECRETS' has no scripts/secrets/$SECRETS.sh" >&2; exit 1; }
# The secrets slot's verbs: sec_start, sec_stop, sec_get NAME, sec_put NAME (value on stdin), sec_status.
# env is the one backend (S-41); another is a new file in scripts/secrets/.
. "$ROOT/scripts/secrets/$SECRETS.sh"

compose() {
  secrets_export || return 1
  # one container at a time (S-269): Podman 4.9, creating several keep-id containers at once, gave some a user
  # namespace with only the user's id in it ("no mapping found for uid 0") and once crashed its API service
  export COMPOSE_PARALLEL_LIMIT="${COMPOSE_PARALLEL_LIMIT:-1}"
  "$ENGINE" compose -f "$ROOT/deploy/compose.yaml" --env-file "$ENV_FILE" "$@"
}


say() { printf '\n== %s\n' "$*"; }

# The runtime's verbs: rt_up, rt_down, rt_status, rt_logs SERVICE. compose is the one runtime (S-41);
# another is a new file in scripts/runtime/.
. "$ROOT/scripts/runtime/$RUNTIME.sh"

# A part runs from the commit repos.yaml pins (S-226, S-230), never from a sibling folder: its files are exported from
# the clone in repos/NAME (cloned from its url when missing) into .state/NAME-<sha7>, once. Prints that folder.
# a part's field in repos.yaml (FIELD of PART), read only inside that part: a part without it has none, never the next one's
part_field() { awk -v n="$1:" -v f="$2:" '$1==n{m=1;next} m&&/^[a-z]/{exit} m&&$1==f{print $2; exit}' "$ROOT/repos.yaml"; }
pin_of() { part_field "$1" checked; }

pinned() {
  _pin=$(pin_of "$1")
  _url=$(part_field "$1" url)
  [ -n "$_pin" ] || { echo "$0: no pin for $1 in repos.yaml" >&2; exit 1; }
  _dir="$ROOT/.state/$1-$(echo "$_pin" | cut -c1-7)"
  if [ ! -f "$_dir/.exported" ]; then
    [ -d "$ROOT/repos/$1/.git" ] || git clone -q "$_url" "$ROOT/repos/$1" >&2
    git -C "$ROOT/repos/$1" cat-file -e "$_pin^{commit}" 2>/dev/null || git -C "$ROOT/repos/$1" fetch -q origin >&2
    if [ "$1" = graphboard ]; then
      # its agent makes its workspace as a git worktree of the code it runs from (graphboard agent.py), so this one is a
      # checkout of the pin, not an archive; its own git status must be clean
      git -C "$ROOT/repos/$1" worktree prune
      [ ! -d "$_dir" ] || git -C "$ROOT/repos/$1" worktree remove --force "$_dir" 2>/dev/null || rm -rf "$_dir"
      git -C "$ROOT/repos/$1" worktree add -q --detach "$_dir" "$_pin" >&2
      _ex=$(git -C "$_dir" rev-parse --path-format=absolute --git-path info/exclude)
      mkdir -p "$(dirname "$_ex")"; echo .exported >> "$_ex"; : > "$_dir/.exported"
    else
      rm -rf "$_dir"; mkdir -p "$_dir"
      git -C "$ROOT/repos/$1" archive "$_pin" | tar -x -C "$_dir" && : > "$_dir/.exported"
    fi
  fi
  echo "$_dir"
}

# The judge's tools the agent may call (S-298): reading the map and the evidence, and probe (practice cases, never the
# held-out answers). The judge's server serves these and no others (Morphogen's --tools), because the agent can reach
# its port: judge, judge_change, measure (a score on the held-out answers at any commit), tune, improve and evidence_note
# are the operator's, through scripts/judge.sh.
JUDGE_TOOLS=status,structure_check,structure_scope,structure_render,probe,evidence_query,evidence_verify,optimizers_list

# Morphogen judges what the agent grows, so the skills folder is Morphogen's project: a git repo with a first commit on
# main, since the judge reads its rules from main and never from a working tree (S-234). Made once. skills_repo DIR
# The skills folder of an agent root: ROOT/skills, beside the memory board and not inside it, since the board's folder is
# write-protected (it changes only through its server) and the agent must branch and commit there (S-241). A root made
# before keeps its skills: memory/skills is moved once. skills_dir ROOT
skills_dir() {
  if [ -d "$1/memory/skills" ] && [ ! -e "$1/skills" ]; then
    mv "$1/memory/skills" "$1/skills" && echo "skills: moved $1/memory/skills to $1/skills (S-241)" >&2
  fi
  echo "$1/skills"
}
# The operator's folder for an agent root: ROOT.operator, beside the root and outside every folder the agent may read or
# write. It holds morphogen.local.yaml (MORPHOGEN_LOCAL) and the held-out answers it names (S-243). operator_dir ROOT
operator_dir() {
  mkdir -p "$1.operator" && chmod 700 "$1.operator"
  echo "$1.operator"
}
# Each candidate runs in a container of its own (Morphogen's podman runner), never as a process beside the judge, which
# can read the held-out answers (S-297; analysis 4.1.3). Compose's judge starts them through the host's Podman service
# (its socket, JUDGE_PODMAN_DIR) and keeps their trees in ROOT.judge, a folder the host can mount and the agent never
# sees. Without a sandbox Morphogen refuses verdicts on held-out answers unless the operator's file says `unhidden_answers: true`.
# A `sandbox:` the operator set is kept; on Docker none is set (the judge's image has no Docker client).
# Sets JUDGE_DIR, JUDGE_PODMAN_DIR and JUDGE_CONTAINER_HOST for compose. judge_sandbox ROOT
judge_sandbox() {
  _jop=$(operator_dir "$1")
  judge_dir="$1.judge"; mkdir -p "$judge_dir/tmp"; chmod 700 "$judge_dir"
  JUDGE_PODMAN_DIR="$judge_dir" JUDGE_CONTAINER_HOST=""
  if [ "$ENGINE" = podman ]; then
    _sock="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock"
    [ -S "$_sock" ] || [ -n "${SUBSTRATE_DRY:-}" ] || systemctl --user start podman.socket >/dev/null 2>&1 || true
    if [ -S "$_sock" ]; then
      JUDGE_PODMAN_DIR=$(dirname "$_sock") JUDGE_CONTAINER_HOST="unix:///run/podman-host/podman.sock"
    elif [ -z "${SUBSTRATE_DRY:-}" ]; then
      echo "start.sh: no Podman service at $_sock (systemctl --user enable --now podman.socket); the judge refuses verdicts on held-out answers until it runs" >&2
    fi
    grep -qE '^[[:space:]]*sandbox:' "$_jop/morphogen.local.yaml" ||
      printf '# scripts/start.sh: candidates run in containers of their own (S-297); the image is the runtime image\nsandbox: podman\nsandbox_image: %s\n' \
        "${RUNTIME_IMAGE:-localhost/substrate-runtime:dev}" >> "$_jop/morphogen.local.yaml"
  fi
  JUDGE_DIR="$judge_dir"
}

skills_repo() {
  mkdir -p "$1"
  if [ ! -d "$1/.git" ]; then
    printf 'morphogen.local.yaml\n' > "$1/.gitignore"
    git -C "$1" init -q -b main
    git -C "$1" add .gitignore
    git -C "$1" -c user.name=substrate -c user.email=substrate@localhost commit -q -m "The skills folder: Morphogen's project (the judge reads its rules from main)"
  fi
}

# The environment the harness's MCP server gets (the gateway, the decider, System 2), exported; the key is never shown.
harness_env() {
  _p=$(env_value GATEWAY_PORT || true); CASCODE_GATEWAY_URL="http://127.0.0.1:${_p:-8090}"
  CASCODE_GATEWAY_KEY=$(env_value CASCODE_GATEWAY_KEY)
  CASCODE_DECIDER_MODEL="local/$(env_value DECIDER_MODEL)"
  _s2=$(env_value SYSTEM2_MODEL || true); [ -n "$_s2" ] || _s2=$(env_value CASCODE_S2_MODEL || true)
  [ -z "$_s2" ] || export CASCODE_S2_MODEL="$_s2"
  export CASCODE_GATEWAY_URL CASCODE_GATEWAY_KEY CASCODE_DECIDER_MODEL
}

# Cognee's API key (S-250), once: wait for Cognee at URL, log in as its default user with COGNEE_PASSWORD and make a key,
# kept in the secrets slot as COGNEE_API_KEY. The password goes on stdin, never on a command line.
cognee_key() {
  _i=0; until curl -sf -o /dev/null "$1/health"; do _i=$((_i + 1)); [ "$_i" -lt 300 ] || return 1; sleep 2; done
  env_value COGNEE_PASSWORD | python3 -c '
import json, sys, urllib.parse, urllib.request
url, password = sys.argv[1], sys.stdin.read()
form = urllib.parse.urlencode({"username": "default_user@example.com", "password": password}).encode()
token = json.load(urllib.request.urlopen(url + "/api/v1/auth/login", form))["access_token"]
made = urllib.request.Request(url + "/api/v1/auth/api-keys", json.dumps({"name": "substrate"}).encode(),
                              {"Authorization": "Bearer " + token, "content-type": "application/json"})
sys.stdout.write(json.load(urllib.request.urlopen(made))["key"])' "$1" | sec_put COGNEE_API_KEY &&
    echo "$0: made COGNEE_API_KEY (Cognee's key for this stack)" >&2
}

# The agent's own Cognee user (S-310): an agent of Cognee's default user (Cognee's /api/v1/agents), made once, its key kept
# in the secrets slot as COGNEE_AGENT_KEY. Then, at every start, the person's key gives it read and write, never delete or
# share, on every dataset the person can read, so boards made before it reach it. Later ones reach it without this:
# Cognee shares a dataset the agent makes with the person, and graphboard_cognee shares one the person makes with their
# agents. Keys go on stdin, never on a command line.
cognee_agent() {
  _i=0; until curl -sf -o /dev/null "$1/health"; do _i=$((_i + 1)); [ "$_i" -lt 300 ] || return 1; sleep 2; done
  if [ -z "$(env_value COGNEE_AGENT_KEY || true)" ]; then
    # kept only when Cognee made it: a failed call leaves the slot empty, never an empty key
    _made=$(env_value COGNEE_API_KEY | python3 -I -c '
import json, sys, urllib.request
url, key = sys.argv[1], sys.stdin.read().strip()
made = urllib.request.Request(url + "/api/v1/agents/create?name=agent", b"", {"X-Api-Key": key}, method="POST")
sys.stdout.write(json.load(urllib.request.urlopen(made))["agentApiKey"])' "$1") && [ -n "$_made" ] || return 1
    printf '%s' "$_made" | sec_put COGNEE_AGENT_KEY; _made=""
    echo "$0: made COGNEE_AGENT_KEY (the agent's own Cognee user)" >&2
  fi
  env_value COGNEE_API_KEY | python3 -I -c '
import json, sys, urllib.request
url, key = sys.argv[1], sys.stdin.read().strip()
ask = lambda path, body=None: json.load(urllib.request.urlopen(urllib.request.Request(
    url + path, body and json.dumps(body).encode(), {"X-Api-Key": key, "content-type": "application/json"})))
agent = next(a["agentId"] for a in ask("/api/v1/agents/list") if a["agentEmail"] == "agent@cognee.agent")
datasets = [d["id"] for d in ask("/api/v1/datasets")]
for permission in ("read", "write") if datasets else ():
    ask(f"/api/v1/permissions/datasets/{agent}?permission_name={permission}", datasets)
print(f"{sys.argv[0]}: the agent reads and writes {len(datasets)} dataset(s)", file=sys.stderr)' "$1"
}

# the harness's environment (the MCP server, the skills reader, `cascode serve`), built once per pin, with the system's
# python3.12 so that the runtime image (Ubuntu 24.04, like the host) runs it unchanged (S-267)
harness_venv() {
  [ -x "$1/.venv/bin/cascode" ] || { uv venv -q --python /usr/bin/python3.12 "$1/.venv" &&
    uv pip install -q --python "$1/.venv/bin/python" "$1[mcp,claude]"; } >&2
}
# where uv keeps the Pythons it installed (made when missing): mounted read-only in the runtime image's containers, for
# the environments built on one (Morphogen's)
uv_python_dir() { _d=$(uv python dir); mkdir -p "$_d"; printf '%s' "$_d"; }
