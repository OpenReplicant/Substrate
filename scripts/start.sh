#!/bin/sh
# Start blank, from a conversation (S-224): the model gateway and the decision model, then graphboard's agent over a
# fresh root, with the dual-process harness (cascode MCP server and its system1-skills plugin) and Morphogen's plugin
# (the judge, at the commit repos.yaml pins). The agent decides what to do from what you say: map, grow skills, improve them.
#
#   scripts/start.sh [ROOT]      # ROOT: the agent's folder (default ~/substrate-agent); created when missing
#   SUBSTRATE_DRY=1 scripts/start.sh [ROOT]   # prepare everything, start no container or agent, print what would run
set -eu
. "$(dirname "$0")/lib.sh"
root=$(realpath -m "${1:-$HOME/substrate-agent}")
[ $# -gt 0 ] && shift
skills=$(skills_dir "$root"); mkdir -p "$skills"

# pinned NAME (scripts/lib.sh) exports a part from the commit repos.yaml pins and prints its folder.
morphogen=$(pinned morphogen)
graphboard=$(pinned graphboard)
harness=$(pinned cascode)
# the harness needs its own environment (the MCP server and the skills reader), built once per pin
[ -x "$harness/.venv/bin/cascode" ] || { uv venv -q --python 3.12 "$harness/.venv" &&
  uv pip install -q --python "$harness/.venv/bin/python" "$harness[mcp,claude]"; } >&2

# graphboard's skills the agent gets, as a plugin of skills only: graphboard's own plugin would start its memory server and
# hooks a second time (graphboard.py agent already runs them as the host). GRAPHBOARD_SKILLS names them (default: concepts).
gskills="$graphboard.skills"
rm -rf "$gskills"; mkdir -p "$gskills/.claude-plugin" "$gskills/skills"
for s in ${GRAPHBOARD_SKILLS:-concepts}; do
  [ -f "$graphboard/skills/$s/SKILL.md" ] || { echo "start.sh: graphboard at its pin has no skills/$s" >&2; exit 1; }
  cp -R "$graphboard/skills/$s" "$gskills/skills/$s"
done
printf '{"name": "graphboard-skills", "description": "graphboard skills for the dogfood agent (copied from the pinned graphboard by start.sh)", "version": "0.0.0"}\n' \
  > "$gskills/.claude-plugin/plugin.json"

# the agent's memory boards are kept in Cognee (S-253), which scripts/memory.sh serves: without it the agent stops at its first read; checked
# before the gateway and the decider start, so a start that stops here loads no model
_cg=$(env_value COGNEE_URL || true); _cg=${_cg:-http://127.0.0.1:8096}
if [ -z "${SUBSTRATE_DRY:-}" ] && ! curl -sf -o /dev/null -m3 "$_cg/health"; then
  echo "start.sh: Cognee does not answer at $_cg: start scripts/memory.sh first (in another terminal), then this" >&2; exit 1
fi

# the gateway and the decider (the rest of the stack is not needed for this loop). `compose up` recreates them even
# when they run, so only when one does not answer
if [ -z "${SUBSTRATE_DRY:-}" ] && { ! curl -sf -m3 "http://127.0.0.1:$(env_value GATEWAY_PORT || echo 8090)/health" >/dev/null 2>&1 ||
   ! compose exec -T decider curl -sf -m3 http://127.0.0.1:8080/health >/dev/null 2>&1; }; then
  python3 "$ROOT/scripts/gateway.py" render >/dev/null; compose up -d gateway; [ -n "$(env_value DECIDER_MODEL)" ] && compose --profile decider up -d decider || true
fi

# Morphogen judges what the agent grows, so the skills folder is Morphogen's project (MORPHOGEN_PROJECT below): a git repo with a first
# commit on main, since the judge reads its rules from main and never from a working tree. The operator's held-out answers go in the
# uncommitted morphogen.local.yaml there (git-ignored). Made once; the agent drafts cells on branches, the operator merges (S-234).
skills_repo "$skills"
# the operator's file, empty until the operator writes held-out answers in it: Morphogen refuses a MORPHOGEN_LOCAL that names no file
_op=$(operator_dir "$root"); [ -f "$_op/morphogen.local.yaml" ] || { : > "$_op/morphogen.local.yaml"; chmod 600 "$_op/morphogen.local.yaml"; }

# AGENT_CONTAINER=1 (S-266): the agent and its tools run in a container (deploy/agent) that sees its root and the pinned parts
# read-only, nothing else of the host; the judge (Morphogen's server) runs here on the host, reached over loopback.
container=$(env_value AGENT_CONTAINER || true); judge_url=""
if [ "$container" = 1 ]; then
  _jp=$(env_value AGENT_JUDGE_PORT || true); judge_port=${_jp:-8095}; judge_url="http://127.0.0.1:$judge_port/mcp"
fi

# the agent's extra servers and plugins (graphboard's agent-servers.json); it holds the gateway key: mode 600, never shown
umask 077
KEY=$(env_value CASCODE_GATEWAY_KEY) MODEL=$(env_value DECIDER_MODEL) PORT=$(env_value GATEWAY_PORT) \
S2=$(env_value SYSTEM2_MODEL || true) S2OLD=$(env_value CASCODE_S2_MODEL || true) JUDGE_URL="$judge_url" H="$harness" R="$root" SK="$skills" OP="$(operator_dir "$root")" M="$morphogen" D="$ROOT/deploy/dogfood-plugin" G="$gskills" python3 - "$root/agent-servers.json" <<'PY'
import json, os, sys
e = os.environ
cfg = {"mcpServers": {"cascode": {
          "command": f"{e['H']}/.venv/bin/cascode",
          "args": ["mcp", "--skills", e["SK"], "--state", f"{e['R']}/memory/.cascode"],
          "env": {"CASCODE_GATEWAY_URL": f"http://127.0.0.1:{e.get('PORT') or 8090}",
                  "CASCODE_GATEWAY_KEY": e["KEY"], "CASCODE_DECIDER_MODEL": f"local/{e['MODEL']}",
                  **({"CASCODE_S2_MODEL": e.get("S2") or e["S2OLD"]} if (e.get("S2") or e.get("S2OLD")) else {})}},
                      # a plugin's own MCP server is not started under --strict-mcp-config (checked 2026-12-07): name it
                      "morphogen": {"type": "http", "url": e["JUDGE_URL"]} if e.get("JUDGE_URL") else
                                   {"command": "uv", "args": ["run", "--quiet", "--project", e["M"], "morphogen-mcp"],
                                    "env": {"MORPHOGEN_PROJECT": e["SK"],
                                            # the operator's file outside the agent's folders (S-243): a forged one in the
                                            # skills folder is never read (Morphogen #142); the scorer finds the harness
                                            "MORPHOGEN_LOCAL": f"{e['OP']}/morphogen.local.yaml", "CASCODE_HOME": e["H"]}}},
       "allow": {"cascode": ["skills", "skill", "decide", "recent_decisions"],
                 # read-only; judge, judge_change, measure, probe, tune and evidence_note stay manual (a verdict is a person's call)
                 "morphogen": ["status", "structure_check", "structure_render", "evidence_query", "optimizers_list"]},
       "plugins": [f"{e['H']}/plugin", e["M"], e["D"], e["G"]],
       # the skills folder is the agent's to change: it drafts a candidate on a branch and commits it for the judge (S-241);
       # merging to main stays the operator's. Read by graphboard's agent.py (dirs, tools) from its commit 2026-12-12 on.
       "dirs": [e["SK"]],
       "tools": [f"Read(/{e['SK']}/**)", f"Edit(/{e['SK']}/**)",   # Edit covers every file-editing tool (Claude Code 2.1)
                 f"Bash(git -C {e['SK']} status*)", f"Bash(git -C {e['SK']} log*)", f"Bash(git -C {e['SK']} diff*)",
                 f"Bash(git -C {e['SK']} switch*)", f"Bash(git -C {e['SK']} checkout*)", f"Bash(git -C {e['SK']} branch*)",
                 f"Bash(git -C {e['SK']} show*)", f"Bash(git -C {e['SK']} add*)", f"Bash(git -C {e['SK']} commit*)",
                 f"Bash(ls {e['SK']}*)"]}
with open(sys.argv[1], "w") as f:
    json.dump(cfg, f, indent=1)
PY
# The dogfood instructions are a plugin (deploy/dogfood-plugin: a SessionStart hook prints them), because the agent's launch loads no
# CLAUDE.md (checked 2026-12-09). Friction goes in the agent's memory notes (the root folder is write-protected by graphboard; S-235).
# The agent you talk to runs on the gateway's NIM models, not on your Claude login (S-231): graphboard.yaml names the model,
# written once when the root has none; its key is the gateway's caller dogfood:claude-code, handed over here, never stored.
# AGENT_MODEL and AGENT_SMALL_MODEL in .env name the models (as the gateway names them: nim/<id>); delete the root's graphboard.yaml to use your login.
if [ ! -f "$root/graphboard.yaml" ] && [ -n "$(env_value NVIDIA_API_KEY || true)" ]; then
  _port=$(env_value GATEWAY_PORT); _model=$(env_value AGENT_MODEL); _small=$(env_value AGENT_SMALL_MODEL)
  printf 'model:\n  gateway: http://127.0.0.1:%s/anthropic\n  name: %s\n%s  token_env: GRAPHBOARD_GATEWAY_KEY\n  max_output: 4096\n' \
    "${_port:-8090}" "${_model:-nim/nvidia/nemotron-3.5-super-vl-120b-a12b}" "${_small:+  small: $_small
}" > "$root/graphboard.yaml"
fi
# The boards are kept in Cognee (S-253; scripts/memory.sh serves it): COGNEE_URL, when set, is graphboard.yaml's top-level
# cognee (graphboard's default is 127.0.0.1:8096). The S-247 form, recall: {cognee: URL}, is moved there: graphboard refuses it.
# The learner's two services (memory.sh serves them; S-258, S-259) are its `learner:`, written when the file names none:
# a learner the person set stays.
_cognee=$(env_value COGNEE_URL || true)
_adopt=$(env_value LEARNER_ADOPT_PORT || true); _match=$(env_value LEARNER_MATCH_PORT || true)
[ -f "$root/graphboard.yaml" ] || : > "$root/graphboard.yaml"
if [ -f "$root/graphboard.yaml" ]; then
  python3 - "$root/graphboard.yaml" "$_cognee" "${_adopt:-8098}" "${_match:-8099}" <<'PY'
import sys, yaml
path, url, adopt, match = sys.argv[1:5]
said = yaml.safe_load(open(path)) or {}
learner = None
if "learner" not in said:
    learner = said["learner"] = {"adopt-term": f"http://127.0.0.1:{adopt}", "match-terms": f"http://127.0.0.1:{match}"}
recall = said.get("recall")
old = recall.pop("cognee", None) if isinstance(recall, dict) else None
if isinstance(recall, dict) and not recall:
    del said["recall"]
url = url or said.get("cognee") or old
if url:
    said["cognee"] = url
if learner or old is not None or (url and url != (yaml.safe_load(open(path)) or {}).get("cognee")):
    open(path, "w").write(yaml.safe_dump(said, sort_keys=False))
PY
fi
# Cognee's access control is on (S-250): graphboard sends COGNEE_API_KEY (memory.sh makes it on its first start)
COGNEE_API_KEY=$(env_value COGNEE_API_KEY || true); [ -z "$COGNEE_API_KEY" ] || export COGNEE_API_KEY
GRAPHBOARD_GATEWAY_KEY=$(python3 "$ROOT/scripts/gateway.py" key dogfood:claude-code) && export GRAPHBOARD_GATEWAY_KEY
export CASCODE_SKILLS="$skills" CASCODE_STATE="$root/memory/.cascode"   # for the harness's prompt hook
export CASCODE_BIN="$harness/.venv/bin/cascode"   # the hook runs the pinned harness, never another cascode on PATH
echo "Starting the agent in $root (skills in skills/). Say what you want; it starts blank."
# graphboard imports the pure-Python calibration maths of the pinned harness (cascode.calibration.fit: no other dependency)
export PYTHONPATH="$harness${PYTHONPATH:+:$PYTHONPATH}"
if [ -n "${SUBSTRATE_DRY:-}" ]; then
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("servers:", *d["mcpServers"]); print("plugins:", *d["plugins"], sep="\n  ")' "$root/agent-servers.json"
  echo "would run: $graphboard/graphboard.py agent $root $*${container:+ (in the container ${AGENT_IMAGE:-localhost/substrate-agent:dev}; the judge on 127.0.0.1:${judge_port:-})}"; exit 0
fi
[ "$container" = 1 ] || exec "$graphboard/graphboard.py" agent "$root" "$@"

# --- in the container (S-266) ---
image=$(env_value AGENT_IMAGE || true); image=${image:-localhost/substrate-agent:dev}
"$ENGINE" image exists "$image" 2>/dev/null || "$ENGINE" build -q -t "$image" -f "$ROOT/deploy/agent/Containerfile" "$ROOT/deploy/agent" >&2
# the judge on the host, for this session: its verdicts are kept in the skills repo's .git/morphogen, mounted read-only below
mkdir -p "$skills/.git/morphogen"
MORPHOGEN_PROJECT="$skills" MORPHOGEN_LOCAL="$(operator_dir "$root")/morphogen.local.yaml" CASCODE_HOME="$harness" \
  uv run --quiet --project "$morphogen" morphogen-mcp --http "127.0.0.1:$judge_port" >> "$skills/.git/morphogen/server.log" 2>&1 &
judge=$!
trap 'kill "$judge" 2>/dev/null || true' EXIT INT TERM
i=0; until curl -s -o /dev/null -m2 "$judge_url"; do
  i=$((i + 1)); kill -0 "$judge" 2>/dev/null && [ "$i" -lt 60 ] ||
    { echo "start.sh: the judge did not start (log $skills/.git/morphogen/server.log)" >&2; exit 1; }; sleep 1
done
# the agent's own home (uv's cache, its temp folder; graphboard keeps Claude Code's settings in ROOT/.claude-home), beside its root
home="$root.home"; mkdir -p "$home/.tmp"; chmod 700 "$home"
ro() { [ ! -e "$1" ] || printf -- '-v\n%s:%s:ro\n' "$1" "$1"; }
# the harness's python: the image's own /usr/bin/python3.12 (Ubuntu 24.04, as here), or a uv-managed one under $HOME, mounted
py=$(dirname "$(dirname "$(realpath "$harness/.venv/bin/python")")"); case $py in "$HOME"/*) ;; *) py="";; esac
gbgit=$(realpath "$(git -C "$graphboard" rev-parse --git-common-dir)")
# read-only: the parts it runs, the harness's python, the judge's records and main (merging is the operator's, S-234)
mounts=$( { ro "$harness"; ro "$graphboard"; ro "$morphogen"; ro "$gskills"; ro "$ROOT/deploy/dogfood-plugin"
            [ -z "$py" ] || ro "$py"
            ro "$skills/.git/morphogen"; ro "$skills/.git/refs/heads/main"
            # graphboard makes the agent's workspace a worktree of its source (agent.py workspace), so the agent's commits go to that
            # clone's .git: writable, but not its config or hooks, which would run on the host at the next git command there
            printf -- '-v\n%s:%s\n' "$gbgit" "$gbgit"; ro "$gbgit/config"; ro "$gbgit/hooks"; } )
[ -f "$skills/.git/refs/heads/main" ] || echo "start.sh: main is packed in $skills/.git, so the container can move it" >&2
# secrets go by name (-e NAME), never as values on a command line
export GRAPHBOARD_GATEWAY_KEY COGNEE_API_KEY CASCODE_SKILLS CASCODE_STATE CASCODE_BIN PYTHONPATH
old_ifs=$IFS; IFS='
'
# shellcheck disable=SC2086
"$ENGINE" run --rm -it --name "substrate-agent-$$" --network host --userns keep-id \
  -e HOME=/home/agent -e TMPDIR=/home/agent/.tmp -v "$home:/home/agent" -v "$root:$root" $mounts -w "$root" \
  -e GRAPHBOARD_GATEWAY_KEY -e COGNEE_API_KEY -e CASCODE_SKILLS -e CASCODE_STATE -e CASCODE_BIN -e PYTHONPATH -e TERM \
  "$image" sh -c 'uv sync --quiet --script "$1/graphboard.py" && uv sync --quiet --script "$1/mcp_server.py" && shift && exec "$@"' \
  warm "$graphboard" "$graphboard/graphboard.py" agent "$root" "$@" || status=$?
IFS=$old_ifs
exit "${status:-0}"
