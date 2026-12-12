#!/bin/sh
# The desktop (D4/D6; desktop/README.md): the three products' MCP servers over Streamable HTTP on loopback ports, started the way
# start.sh configures them for the agent (the same ROOT's skills, memory/.cascode, MORPHOGEN_PROJECT), then Caddy
# (deploy/caddy/Caddyfile) serving desktop/web on one origin with /mcp/<product>/ proxied to them, and the sandbox origin.
# Ctrl-C stops the servers and Caddy.
#
#   scripts/desktop.sh [ROOT]          # ROOT: as start.sh (default ~/substrate-agent); products run from the commits repos.yaml pins
#   DESKTOP_DEV=1 scripts/desktop.sh   # each product from its sibling folder (../Dual-Process Harness, ../graphboard, ../Morphogen),
#                                      # (work on a product before its pin moves)
#   DESKTOP_FIXTURE=1 ...              # also desktop/dev/fixture_server.py, a server with one ui:// view
#   DESKTOP_NO_CADDY=1 ...             # servers only (a test driving them some other way)
#   DESKTOP_AGENT=stub ...             # the agent's environments (chat with the main agent, watch its sub-agents) from a labelled
#                                      # local stub instead of the agent; DESKTOP_AGENT=off leaves them out (docs/environment-views.md)
# Ports (.env or the environment): DESKTOP_PORT 8100, DESKTOP_SANDBOX_PORT 8101, DESKTOP_{CASCODE,GRAPHBOARD,MORPHOGEN,FIXTURE,AGENT}_PORT 8801-8805.
# The gateway and the decider are not started here: views that call `decide` need them (scripts/start.sh starts them).
set -eu
. "$(dirname "$0")/lib.sh"
root=$(realpath -m "${1:-$HOME/substrate-agent}")
mkdir -p "$root/memory"
skills=$(skills_dir "$root"); skills_repo "$skills"

port() { _v=$(env_value "$1" || true); echo "${_v:-$2}"; }
P_WEB=$(port DESKTOP_PORT 8100);               P_BOX=$(port DESKTOP_SANDBOX_PORT 8101)
P_CAS=$(port DESKTOP_CASCODE_PORT 8801);       P_GB=$(port DESKTOP_GRAPHBOARD_PORT 8802)
P_MOR=$(port DESKTOP_MORPHOGEN_PORT 8803);     P_FIX=$(port DESKTOP_FIXTURE_PORT 8804)
P_AGT=$(port DESKTOP_AGENT_PORT 8805)

if [ -n "${DESKTOP_DEV:-}" ]; then
  _sib=$(dirname "$ROOT")
  harness="$_sib/Dual-Process Harness"; graphboard="$_sib/graphboard"; morphogen="$_sib/Morphogen"
  mogsrc="$morphogen/morphogen/mcp_server.py"
else
  morphogen=$(pinned morphogen); graphboard=$(pinned graphboard); harness=$(pinned cascode)
  mogsrc="$morphogen/morphogen/mcp_server.py"
  [ -x "$harness/.venv/bin/cascode" ] || { uv venv -q --python 3.12 "$harness/.venv" &&
    uv pip install -q --python "$harness/.venv/bin/python" "$harness[mcp,claude]"; } >&2
fi
for f in "$harness/cascode/mcp_server.py" "$graphboard/mcp_server.py" "$mogsrc"; do
  [ -f "$f" ] || { echo "desktop.sh: $f is missing" >&2; exit 1; }
  grep -q -- '--http' "$f" || { echo "desktop.sh: $f has no --http: the pin in repos.yaml predates it. DESKTOP_DEV=1 runs the sibling folders instead." >&2; exit 1; }
done

gen="$ROOT/.state/desktop"; mkdir -p "$gen"
pids=""
cleanup() {
  trap - INT TERM EXIT
  [ -z "$pids" ] || kill $pids 2>/dev/null || true
  [ -n "${DESKTOP_NO_CADDY:-}" ] || compose --profile desktop stop desktop >/dev/null 2>&1 || true
  [ -n "${DESKTOP_NO_CADDY:-}" ] || compose --profile desktop rm -f desktop >/dev/null 2>&1 || true
}
trap cleanup INT TERM EXIT
logs="$gen/logs"; mkdir -p "$logs"
start() {   # start NAME PORT COMMAND... : in the background, its output in .state/desktop/logs/NAME.log
  _n=$1; shift; shift
  "$@" >"$logs/$_n.log" 2>&1 &
  pids="$pids $!"
}

harness_env
cascode_bin="$harness/.venv/bin/cascode"
[ -x "$cascode_bin" ] || { echo "desktop.sh: $cascode_bin is missing (the harness's environment: uv pip install -e '.[mcp,claude]' there)" >&2; exit 1; }
start cascode "$P_CAS" "$cascode_bin" mcp --skills "$skills" --state "$root/memory/.cascode" --http "127.0.0.1:$P_CAS"
# graphboard's memory board is the agent's (graphboard.py memory ROOT makes it if need be)
gbmem=$(python3 "$graphboard/graphboard.py" memory "$root")
start graphboard "$P_GB" uv run --quiet --script "$graphboard/mcp_server.py" "$gbmem" --http "127.0.0.1:$P_GB"
MORPHOGEN_PROJECT="$skills" MORPHOGEN_LOCAL="$(operator_dir "$root")/morphogen.local.yaml" CASCODE_HOME="$harness" start morphogen "$P_MOR" uv run --quiet --project "$morphogen" morphogen-mcp --http "127.0.0.1:$P_MOR"
servers="cascode:$P_CAS graphboard:$P_GB morphogen:$P_MOR"
# The agent's environments: the main agent, as start.sh launches it (graphboard's agent over ROOT, with the root's
# agent-servers.json and graphboard.yaml that start.sh writes), one headless turn per message from the chat view.
case "${DESKTOP_AGENT:-agent}" in
  off) ;;
  stub) start agent "$P_AGT" "${cascode_bin%/cascode}/python" "$ROOT/desktop/env/agent_server.py" --stub --state "$gen/agent-stub" --port "$P_AGT"
        servers="agent:$P_AGT $servers" ;;
  *) export CASCODE_SKILLS="$skills" CASCODE_STATE="$root/memory/.cascode" CASCODE_BIN="$cascode_bin"   # as start.sh
     export PYTHONPATH="$harness${PYTHONPATH:+:$PYTHONPATH}"
     if grep -q 'gateway:' "$root/graphboard.yaml" 2>/dev/null; then   # the agent runs on the gateway's models (S-231): its key
       GRAPHBOARD_GATEWAY_KEY=$(python3 "$ROOT/scripts/gateway.py" key dogfood:claude-code) && export GRAPHBOARD_GATEWAY_KEY ||
         echo "desktop.sh: no gateway key for the agent; its chat will fail until the gateway runs (scripts/start.sh)" >&2
     fi
     start agent "$P_AGT" "${cascode_bin%/cascode}/python" "$ROOT/desktop/env/agent_server.py" --root "$root" --graphboard "$graphboard" \
       --state "$gen/agent-$(printf %s "$root" | cksum | cut -d' ' -f1)" --port "$P_AGT"
     servers="agent:$P_AGT $servers" ;;
esac
if [ -n "${DESKTOP_FIXTURE:-}" ]; then
  _py="${DESKTOP_PYTHON:-$cascode_bin}"; _py="${_py%/cascode}/python"; [ -x "$_py" ] || _py=python3
  start fixture "$P_FIX" "$_py" "$ROOT/desktop/dev/fixture_server.py" --port "$P_FIX"
  servers="$servers fixture:$P_FIX"
fi

# what Caddy serves besides desktop/web: the sandbox origin and the servers (the entries of desktop/web/servers.json, plus the fixture)
python3 - "$gen" "$P_BOX" "$servers" "$root" <<'PY'
import json, sys
gen, box, servers, root = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4]
json.dump({"sandboxOrigin": f"http://127.0.0.1:{box}", "agentRoot": root}, open(f"{gen}/config.json", "w"))
titles = {"agent": "Agent", "cascode": "Cascode", "graphboard": "graphboard", "morphogen": "Morphogen", "fixture": "Fixture"}
json.dump([{"name": n, "title": titles.get(n, n), "url": f"/mcp/{n}/mcp"} for n in (s.split(":")[0] for s in servers)], open(f"{gen}/servers.json", "w"))
PY

# the servers answer before the page is offered
for s in $servers; do
  _p=${s#*:}; _i=0
  until curl -s -m2 -o /dev/null "http://127.0.0.1:$_p/mcp" 2>/dev/null; do
    _i=$((_i + 1)); [ "$_i" -lt 120 ] || { echo "desktop.sh: ${s%%:*} did not come up on $_p; see $logs/${s%%:*}.log" >&2; exit 1; }
    sleep 0.5
  done
done

if [ -z "${DESKTOP_NO_CADDY:-}" ]; then
  export DESKTOP_PORT=$P_WEB DESKTOP_SANDBOX_PORT=$P_BOX DESKTOP_CASCODE_PORT=$P_CAS DESKTOP_GRAPHBOARD_PORT=$P_GB DESKTOP_MORPHOGEN_PORT=$P_MOR DESKTOP_FIXTURE_PORT=$P_FIX DESKTOP_AGENT_PORT=$P_AGT
  compose --profile desktop up -d --force-recreate desktop >&2
fi
echo "The desktop: http://127.0.0.1:$P_WEB/   (sandbox origin http://127.0.0.1:$P_BOX/; the agent's folder $root; logs $logs). Ctrl-C stops it."
# wait; a server that dies ends the run
while :; do
  for p in $pids; do kill -0 "$p" 2>/dev/null || { echo "desktop.sh: a server stopped; see $logs" >&2; exit 1; }; done
  sleep 2
done
