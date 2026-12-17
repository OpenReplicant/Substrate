#!/bin/sh
# Start blank, from a conversation (S-224): the stack (scripts/up.sh, when something in it does not answer), then
# the manager (S-270: graphboard's agent launch with Substrate's opening text, deploy/manager/about.md, and a plain
# working folder, ROOT/work) over a fresh root, in its own container (compose's agent; S-266, S-267), with the dual-process
# harness (cascode MCP server and its Cascode plugin) and Morphogen's plugin, its judge in a container of its own
# (compose's judge), at the commits repos.yaml pins. The agent decides what to do from what you say: map, grow skills, improve them.
#
#   scripts/start.sh [ROOT]      # ROOT: the agent's folder (default ~/substrate-agent); created when missing
#   AGENT_CONTAINER=0 scripts/start.sh [ROOT] # the agent on the host instead, its judge a child of its own
#   SUBSTRATE_DRY=1 scripts/start.sh [ROOT]   # prepare everything, start no container or agent, print what would run
# It also brings up the judge and the desktop for ROOT (S-269; http://127.0.0.1:8100). The agent runs in a tmux session
# in its container that this terminal and the desktop's Agent window both attach to (S-271): one conversation. Detach
# here with Ctrl-b d and it keeps running; /exit ends it. scripts/desktop.sh is this without the agent, scripts/down.sh stops it all.
set -eu
. "$(dirname "$0")/lib.sh"
root=$(realpath -m "${1:-$HOME/substrate-agent}")
[ $# -gt 0 ] && shift
skills=$(skills_dir "$root"); mkdir -p "$skills"

# pinned NAME (scripts/lib.sh) exports a part from the commit repos.yaml pins and prints its folder.
morphogen=$(pinned morphogen)
graphboard=$(pinned graphboard)
harness=$(pinned cascode)
viewspace=$(pinned viewspace)   # the desktop (S-274)
# the harness needs its own environment (the MCP server and the skills reader), built once per pin
harness_venv "$harness"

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

# the stack (scripts/up.sh): the gateway, the decider, Cognee and its models, the learner's services. Run when the gateway
# or Cognee does not answer (compose leaves what runs alone); the agent's boards are kept in Cognee (S-253) and it stops at
# its first read without it
_cg=$(env_value COGNEE_URL || true); _cg=${_cg:-http://127.0.0.1:8096}
_gp=$(env_value GATEWAY_PORT || true)
if [ -z "${SUBSTRATE_DRY:-}" ] && { ! curl -sf -o /dev/null -m3 "http://127.0.0.1:${_gp:-8090}/health" ||
   ! curl -sf -o /dev/null -m3 "$_cg/health"; }; then
  sh "$ROOT/scripts/up.sh"
fi
# the agent's own Cognee user (S-310), and read and write on every board the person holds, at every start (lib.sh)
[ -n "${SUBSTRATE_DRY:-}" ] || cognee_agent "$_cg" || { echo "start.sh: the agent's Cognee user was not made or given the boards" >&2; exit 1; }

# Morphogen judges what the agent grows, so the skills folder is Morphogen's project (MORPHOGEN_PROJECT below): a git repo with a first
# commit on main, since the judge reads its rules from main and never from a working tree. The operator's held-out answers go in the
# uncommitted morphogen.local.yaml there (git-ignored). Made once; the agent drafts cells on branches, the operator merges (S-234).
skills_repo "$skills"
# the operator's file, empty until the operator writes held-out answers in it: Morphogen refuses a MORPHOGEN_LOCAL that names no file
_op=$(operator_dir "$root"); [ -f "$_op/morphogen.local.yaml" ] || { : > "$_op/morphogen.local.yaml"; chmod 600 "$_op/morphogen.local.yaml"; }
# Each candidate runs in a container of its own, never beside the judge and the held-out answers (S-297; lib.sh)
judge_sandbox "$root"

# The agent and its tools run in a container (compose's agent; S-266, S-267) that sees its root and the pinned parts
# read-only, nothing else of the host; the judge (Morphogen's server) in another (compose's judge), reached over loopback.
# AGENT_CONTAINER=0: the agent on the host, the judge its child (stdio).
container=$(env_value AGENT_CONTAINER || true); container=${container:-1}; judge_url=""
_jp=$(env_value AGENT_JUDGE_PORT || true); judge_port=${_jp:-8095}   # the judge runs either way: the desktop's Morphogen
[ "$container" = 1 ] && judge_url="http://127.0.0.1:$judge_port/mcp"
# Cascode's server: in the container, the agent uses the desktop's (compose's desktop-cascode, the same skills and state),
# so the harness's gateway key is in no file or process the agent can read (S-299). AGENT_CONTAINER=0: a child, with the key.
_dcp=$(env_value DESKTOP_CASCODE_PORT || true); cascode_url=""
[ "$container" = 1 ] && cascode_url="http://127.0.0.1:${_dcp:-8801}/mcp"

# the agent's extra servers and plugins (graphboard's agent-servers.json); on the host it holds the gateway key: mode 600, never shown
umask 077
KEY=$([ -n "$cascode_url" ] || env_value CASCODE_GATEWAY_KEY) CASCODE_URL="$cascode_url" MODEL=$(env_value DECIDER_MODEL) PORT=$(env_value GATEWAY_PORT) \
S2=$(env_value SYSTEM2_MODEL || true) S2OLD=$(env_value CASCODE_S2_MODEL || true) JUDGE_URL="$judge_url" JT="$JUDGE_TOOLS" H="$harness" R="$root" SK="$skills" OP="$(operator_dir "$root")" M="$morphogen" D="$ROOT/deploy/dogfood-plugin" A="$ROOT/deploy/manager/about.md" G="$gskills" python3 - "$root/agent-servers.json" <<'PY'
import json, os, sys
e = os.environ
cfg = {"mcpServers": {"cascode": {"type": "http", "url": e["CASCODE_URL"]} if e.get("CASCODE_URL") else {
          "command": f"{e['H']}/.venv/bin/cascode",
          "args": ["mcp", "--skills", e["SK"], "--state", f"{e['R']}/memory/.cascode"],
          "env": {"CASCODE_GATEWAY_URL": f"http://127.0.0.1:{e.get('PORT') or 8090}",
                  "CASCODE_GATEWAY_KEY": e["KEY"], "CASCODE_DECIDER_MODEL": f"local/{e['MODEL']}",
                  **({"CASCODE_S2_MODEL": e.get("S2") or e["S2OLD"]} if (e.get("S2") or e.get("S2OLD")) else {})}},
                      # a plugin's own MCP server is not started under --strict-mcp-config (checked 2026-12-07): name it
                      "morphogen": {"type": "http", "url": e["JUDGE_URL"]} if e.get("JUDGE_URL") else
                                   {"command": "uv", "args": ["run", "--quiet", "--project", e["M"], "morphogen-mcp", "--tools", e["JT"]],
                                    "env": {"MORPHOGEN_PROJECT": e["SK"],
                                            # the operator's file outside the agent's folders (S-243): a forged one in the
                                            # skills folder is never read (Morphogen #142); the scorer finds the harness
                                            "MORPHOGEN_LOCAL": f"{e['OP']}/morphogen.local.yaml", "CASCODE_HOME": e["H"]}}},
       "allow": {"cascode": ["skills", "skill", "decide", "recent_decisions"],
                 # read-only; probe (practice answers) stays manual
                 "morphogen": ["status", "structure_check", "structure_render", "evidence_query", "optimizers_list"]},
       # a verdict is a person's call (scripts/judge.sh), never the agent's (S-300): denied, not asked about, even with
       # --auto, in case a judge serves them (lib.sh's JUDGE_TOOLS keeps them off the agent's; read by graphboard #19 on)
       "deny": {"morphogen": ["judge", "judge_change", "measure", "tune", "improve", "evidence_note"]},
       "plugins": [f"{e['H']}/plugin", e["M"], e["D"], e["G"]],
       # the skills folder is the agent's to change: it drafts a candidate on a branch and commits it for the judge (S-241);
       # merging to main stays the operator's. Read by graphboard's agent.py (dirs, tools) from its commit 2026-12-12 on.
       "dirs": [e["SK"]],
       # the manager (S-270): its own opening text in place of graphboard's "You are graphboard", and a plain working
       # folder in place of a checkout of graphboard's code (read by graphboard's agent.py launch() from #18 on)
       "about": e["A"], "workspace": f"{e['R']}/work",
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
# AGENT_MODEL and AGENT_SMALL_MODEL in .env name the models (as the gateway names them: nim/<id>); delete the root's graphboard.yaml
# model: to use your login. Written whenever the file names no model and a key is set, so a first start without NVIDIA_API_KEY
# (which leaves the file without one) is mended by the next start with it.
_model=""; _small=""; _port=""
if [ -n "$(env_value NVIDIA_API_KEY || true)" ]; then
  _port=$(env_value GATEWAY_PORT); _model=$(env_value AGENT_MODEL); _small=$(env_value AGENT_SMALL_MODEL)
  _model=${_model:-nim/nvidia/nemotron-3.5-super-vl-120b-a12b}
fi
# The boards are kept in Cognee (S-253; scripts/memory.sh serves it): COGNEE_URL, when set, is graphboard.yaml's top-level
# cognee (graphboard's default is 127.0.0.1:8096). The S-247 form, recall: {cognee: URL}, is moved there: graphboard refuses it.
# The learner's two services (memory.sh serves them; S-258, S-259) are its `learner:`, written when the file names none:
# a learner the person set stays.
_cognee=$(env_value COGNEE_URL || true)
_adopt=$(env_value LEARNER_ADOPT_PORT || true); _match=$(env_value LEARNER_MATCH_PORT || true)
[ -f "$root/graphboard.yaml" ] || : > "$root/graphboard.yaml"
if [ -f "$root/graphboard.yaml" ]; then
  python3 - "$root/graphboard.yaml" "$_cognee" "${_adopt:-8098}" "${_match:-8099}" "$_model" "$_small" "${_port:-8090}" <<'PY'
import sys, yaml
path, url, adopt, match, name, small, port = sys.argv[1:8]
said = yaml.safe_load(open(path)) or {}
learner = None
model = None
if name and not said.get("model"):
    model = said["model"] = {"gateway": f"http://127.0.0.1:{port}/anthropic", "name": name, **({"small": small} if small else {}),
                             "token_env": "GRAPHBOARD_GATEWAY_KEY", "max_output": 4096}
if "learner" not in said:
    learner = said["learner"] = {"adopt-term": f"http://127.0.0.1:{adopt}", "match-terms": f"http://127.0.0.1:{match}"}
recall = said.get("recall")
old = recall.pop("cognee", None) if isinstance(recall, dict) else None
if isinstance(recall, dict) and not recall:
    del said["recall"]
url = url or said.get("cognee") or old
if url:
    said["cognee"] = url
if model or learner or old is not None or (url and url != (yaml.safe_load(open(path)) or {}).get("cognee")):
    open(path, "w").write(yaml.safe_dump(said, sort_keys=False))
PY
fi
# The manager's harness (S-275): OpenCode by default, AGENT_HARNESS=claude for graphboard's Claude Code launch,
# AGENT_HARNESS=little-coder for pi tuned for small local models (S-295). OpenCode's
# settings are written from the same servers and rules as agent-servers.json, in the operator's folder: the agent's
# container mounts it read-only at /etc/opencode, OpenCode's managed settings, which outrank every other. The model is
# graphboard.yaml's (the gateway's names), reached on the gateway's OpenAI-compatible /v1.
agent_harness=$(env_value AGENT_HARNESS || true); export AGENT_HARNESS="${agent_harness:-opencode}"
AGENT_WEBSEARCH=$(env_value AGENT_WEBSEARCH || true); export AGENT_WEBSEARCH
mkdir -p "$(operator_dir "$root")/opencode"
PORT=$(env_value GATEWAY_PORT) R="$root" G="$graphboard" GS="$gskills" H="$harness" M="$morphogen" SK="$skills" \
D="$ROOT/deploy" C="$container" python3 - "$root/agent-servers.json" "$(operator_dir "$root")/opencode/opencode.json" <<'PY'
import glob, json, os, sys, yaml
e = os.environ
servers = json.load(open(sys.argv[1]))
model = (yaml.safe_load(open(f"{e['R']}/graphboard.yaml")) or {}).get("model") or {}
name, small = model.get("name"), model.get("small")
if not name and e.get("AGENT_HARNESS") == "opencode" and e.get("C") == "1":
    sys.exit(f"start.sh: OpenCode needs a model and {e['R']}/graphboard.yaml names none: set NVIDIA_API_KEY "
             "(start.sh then adds one), or set AGENT_HARNESS=claude")
mcp = {"memory": {"type": "local", "command": ["uv", "run", "--offline", "--quiet", "--script", f"{e['G']}/mcp_server.py",
                                               f"{e['R']}/memory"]}}
for n, s in servers["mcpServers"].items():
    mcp[n] = ({"type": "remote", "url": s["url"]} if s.get("type") == "http" else
              {"type": "local", "command": [s["command"], *s.get("args", [])], "environment": s.get("env", {})})
sk, root, home = e["SK"], e["R"], "/home/agent"
# Claude Code's rules (agent-servers.json's tools) in OpenCode's words: the last matching rule wins, so denials go last
bash = {"*": "ask", **{r[5:-1]: "allow" for r in servers["tools"] if r.startswith("Bash(")}}
guarded = [f"{root}/memory/**", f"{root}/catalog/**", f"{e['G']}/**", f"{root}/graphboard.yaml", f"{root}/same-lines.yaml",
           f"{root}/agent-servers.json", f"{root}/work/.opencode/**", f"{home}/.config/opencode/**", f"{home}/.opencode/**"]
allow = [f"{n}_{t}" for n, tools in servers["allow"].items() for t in tools]
deny = [f"{n}_{t}" for n, tools in servers.get("deny", {}).items() for t in tools]
# The manager is an agent of its own (S-311): its prompt is Substrate's text, which replaces OpenCode's coding prompt
# (an agent's prompt takes the place of the model's default one), and it is the only primary agent, so Tab cannot
# switch to OpenCode's build or plan, which would answer with the coding prompt. Its steps are capped, so a long task
# ends in a reply that says what is left (and a handoff) instead of a long silence.
agents = {"manager": {"mode": "primary", "prompt": open(f"{e['D']}/manager/about.md").read().strip(), "steps": 25,
                      "description": "Substrate's manager: talks with you, tracks work, does short tasks, hands off the rest"},
          "build": {"disable": True}, "plan": {"disable": True},
          # OpenCode's own subagents, capped like Morphogen's below
          "general": {"steps": 40}, "explore": {"steps": 40}}
# Morphogen's agents (worker, reviewer: Claude Code's format) as OpenCode subagents on the manager's model; one whose
# tools have no Edit or Write edits nothing. A subagent's steps are capped: at the cap it must stop and report (S-311)
for f in sorted(glob.glob(f"{e['M']}/agents/*.md")):
    _, head, body = open(f).read().split("---", 2)
    meta = yaml.safe_load(head) or {}
    agents[meta.get("name") or os.path.basename(f)[:-3]] = {
        "mode": "subagent", "description": meta.get("description", ""), "prompt": body.strip(), "steps": 40,
        **({} if {"Edit", "Write"} & set(meta.get("tools") or ["Edit"]) else {"permission": {"edit": "deny"}})}
cfg = {"$schema": "https://opencode.ai/config.json", "autoupdate": False, "share": "disabled",
       "enabled_providers": ["gateway"],
       "provider": {"gateway": {"npm": "@ai-sdk/openai-compatible", "name": "Substrate's gateway",
                                "options": {"baseURL": f"http://127.0.0.1:{e.get('PORT') or 8090}/v1",
                                            "apiKey": "{env:GRAPHBOARD_GATEWAY_KEY}"},
                                "models": {m: {"name": m} for m in filter(None, [name, small])}}},
       **({"model": f"gateway/{name}"} if name else {}), **({"small_model": f"gateway/{small}"} if small else {}),
       "default_agent": "manager", "instructions": [f"{e['D']}/dogfood-plugin/instructions.md"],
       "plugin": [f"{e['D']}/manager/opencode/substrate.js"],
       "skills": {"paths": [p for p in (f"{e['H']}/plugin/skills", f"{e['M']}/skills", f"{e['GS']}/skills") if os.path.isdir(p)]},
       "mcp": mcp, "agent": agents,
       "permission": {"*": "ask", "read": "allow", "glob": "allow", "grep": "allow", "list": "allow", "skill": "allow",
                      "todowrite": "allow", "todoread": "allow", "question": "allow", "task": "allow",
                      "memory_*": "allow", **{t: "allow" for t in allow}, **{t: "deny" for t in deny},
                      **({"websearch": "allow"} if e.get("AGENT_WEBSEARCH") else {}),
                      "external_directory": {"*": "ask", f"{sk}/**": "allow", f"{e['G']}/**": "allow"},
                      "edit": {"*": "ask", f"{sk}/**": "allow", **{g: "deny" for g in guarded}},
                      "bash": bash}}
with open(sys.argv[2], "w") as f:
    json.dump(cfg, f, indent=1)
PY
# AGENT_HARNESS=little-coder (S-295): pi tuned for small local models, on graphboard.yaml's model through the gateway, as
# its "llamacpp" provider (the one its small-model tuning reads); the window is the local model's -c. No MCP servers.
mkdir -p "$(operator_dir "$root")/little-coder"
PORT=$(env_value GATEWAY_PORT) R="$root" CTX="$(env_value LOCAL_LLM_ARGS || true)" \
python3 - "$(operator_dir "$root")/little-coder/models.json" <<'PY'
import json, os, re, sys, yaml
e = os.environ
name = ((yaml.safe_load(open(f"{e['R']}/graphboard.yaml")) or {}).get("model") or {}).get("name")
ctx = re.search(r"(?:^|\s)(?:-c|--ctx-size)\s+(\d+)", e.get("CTX") or "")
window = int(ctx.group(1)) if ctx and (name or "").startswith("local-llm/") else 32768
models = {"providers": {"llamacpp": {
    "api": "openai-completions", "baseUrl": f"http://127.0.0.1:{e.get('PORT') or 8090}/v1",
    "apiKey": "$GRAPHBOARD_GATEWAY_KEY",   # pi reads the variable at run time ($NAME); the key is never written here
    "models": [{"id": name, "name": name, "reasoning": True, "input": ["text"], "contextWindow": window,
                "maxTokens": 4096, "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0}}] if name else []}}}
if name:
    models["default"] = f"llamacpp/{name}"
with open(sys.argv[1], "w") as f:
    json.dump(models, f, indent=1)
PY
# Cognee's access control is on (S-250): the agent's graphboard sends the agent's own key (COGNEE_AGENT_KEY, S-310), the
# desktop's graphboard window, the person's view, the person's (COGNEE_API_KEY); up.sh makes both
COGNEE_API_KEY=$(env_value COGNEE_API_KEY || true); [ -z "$COGNEE_API_KEY" ] || export COGNEE_API_KEY
COGNEE_AGENT_KEY=$(env_value COGNEE_AGENT_KEY || true)
[ -n "$COGNEE_AGENT_KEY" ] || [ -n "${SUBSTRATE_DRY:-}" ] || { echo "start.sh: no COGNEE_AGENT_KEY (lib.sh cognee_agent makes it)" >&2; exit 1; }
GRAPHBOARD_GATEWAY_KEY=$(python3 "$ROOT/scripts/gateway.py" key dogfood:claude-code) && export GRAPHBOARD_GATEWAY_KEY
export CASCODE_SKILLS="$skills" CASCODE_STATE="$root/memory/.cascode"   # for the harness's prompt hook
export CASCODE_BIN="$harness/.venv/bin/cascode"   # the hook runs the pinned harness, never another cascode on PATH
# graphboard imports the pure-Python calibration maths of the pinned harness (cascode.calibration.fit: no other dependency)
export PYTHONPATH="$harness${PYTHONPATH:+:$PYTHONPATH}"
if [ -n "${SUBSTRATE_DRY:-}" ]; then
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("servers:", *d["mcpServers"]); print("plugins:", *d["plugins"], sep="\n  ")' "$root/agent-servers.json"
  [ "$container" = 1 ] && where=" (compose's agent; its judge on 127.0.0.1:$judge_port)" || where=" (on the host)"
  case "$AGENT_HARNESS/$container" in
    opencode/1) run="opencode $* in $root/work, its settings $(operator_dir "$root")/opencode/opencode.json" ;;
    little-coder/1) run="little-coder $* in $root/work, its models $(operator_dir "$root")/little-coder/models.json" ;;
    *) run="$graphboard/graphboard.py agent $root $*" ;;
  esac
  echo "would run: $run$where"; exit 0
fi
[ -x "$morphogen/.venv/bin/morphogen-mcp" ] || uv sync -q --project "$morphogen" >&2
mkdir -p "$skills/.git/morphogen" "$skills/.git/refs/heads/agent"   # the agent's branches, agent/* (S-302)
[ -f "$skills/.git/refs/heads/main" ] ||
  { echo "start.sh: main is packed in $skills/.git (git pack-refs); the agent's container could move it. Unpack it first" >&2; exit 1; }
# the agent's own home (uv's cache, its temp folder; graphboard keeps Claude Code's settings in ROOT/.claude-home), beside its root
mkdir -p "$root.home/.tmp"; chmod 700 "$root.home"
# the agent's terminal (S-301): ttyd on a socket in ROOT.terminal (only you may open it), its credential kept in the
# operator's folder, made once (a new one would recreate the agent's container and end its session); the desktop's
# Caddy adds it for a signed-in user. Your terminal attaches with compose exec and needs none.
mkdir -p "$root.terminal"; chmod 700 "$root.terminal"
AGENT_TERMINAL_CREDENTIAL=""
if [ "$container" = 1 ]; then
  _tc="$(operator_dir "$root")/agent-terminal"
  [ -s "$_tc" ] || python3 -I -c 'import secrets; print("agent:" + secrets.token_urlsafe(24))' > "$_tc"; chmod 600 "$_tc"
  AGENT_TERMINAL_CREDENTIAL=$(cat "$_tc")
fi
export AGENT_ROOT="$root" AGENT_SKILLS="$skills" AGENT_OPERATOR="$(operator_dir "$root")" AGENT_JUDGE_PORT="$judge_port" AGENT_JUDGE_TOOLS="$JUDGE_TOOLS" \
  SUBSTRATE_HARNESS="$harness" SUBSTRATE_GRAPHBOARD="$graphboard" SUBSTRATE_MORPHOGEN="$morphogen" SUBSTRATE_DEPLOY="$ROOT/deploy" \
  UV_PYTHON_DIR="$(uv_python_dir)" JUDGE_DIR JUDGE_PODMAN_DIR JUDGE_CONTAINER_HOST
# its secrets go by name (compose's environment lists them), never as values on a command line
export GRAPHBOARD_GATEWAY_KEY COGNEE_API_KEY COGNEE_AGENT_KEY CASCODE_SKILLS CASCODE_STATE CASCODE_BIN PYTHONPATH AGENT_TERMINAL_CREDENTIAL

# The judge and the desktop for this root (S-269): the products' MCP servers (their views), the web UIs it opens as
# windows (S-271: the agent's terminal, Cognee's UI), DESKTOP_FIXTURE=1 its test server. `compose up` recreates only what
# changed (another root).
gen="$ROOT/.state/desktop"; mkdir -p "$gen"
_p() { _v=$(env_value "$1" || true); echo "${_v:-$2}"; }
export DESKTOP_CASCODE_PORT="$(_p DESKTOP_CASCODE_PORT 8801)" DESKTOP_GRAPHBOARD_PORT="$(_p DESKTOP_GRAPHBOARD_PORT 8802)" \
  DESKTOP_FIXTURE_PORT="$(_p DESKTOP_FIXTURE_PORT 8804)" SUBSTRATE_VIEWSPACE="$viewspace" \
  DESKTOP_MEMORY="$(python3 "$graphboard/graphboard.py" memory "$root")" \
  AGENT_TERMINAL_PORT="$(_p AGENT_TERMINAL_PORT 8806)" COGNEE_UI_PORT="$(_p COGNEE_UI_PORT 8807)" COGNEE_URL="$_cg" \
  GATEWAY_UI_PORT="$(_p GATEWAY_UI_PORT 8809)" GATEWAY_PORT="$(_p GATEWAY_PORT 8090)" \
  COGNEE_UI_SERVER_PORT="$(_p COGNEE_UI_SERVER_PORT 8817)" COGNEE_UI_API_PORT="$(_p COGNEE_UI_API_PORT 8808)"
harness_env
# Signing in to the desktop (S-279, Viewspace's "Signing in"): each of DESKTOP_USERS (owner) signs in before the desktop
# shows anything (the browser's prompt), with DESKTOP_PASSWORD_<NAME> (checked against a bcrypt hash made here), and is given a key made here, at
# each start, known only to the desktop's Caddy, with each page; a request to a web UI it serves (apps.caddy) carrying a key gets that
# user's credential for it: for the gateway's UI, a session of its admin, signed in here; for Cognee's UI and the Cognee
# it calls (S-286), a token of default_user's, signed in here (it lasts 7 days, memory.sh). Passwords go to the hash and
# the sign-ins by stdin or environment, never as arguments.
DESKTOP_ACCOUNTS=""; DESKTOP_KEYS=""; DESKTOP_LOGINS=""
_gwt=$(GATEWAY_ADMIN_PASSWORD="$(env_value GATEWAY_ADMIN_PASSWORD || true)" python3 -I -c '
import json, os, sys, urllib.request
body = json.dumps({"username": "admin", "password": os.environ["GATEWAY_ADMIN_PASSWORD"]}).encode()
r = urllib.request.urlopen(urllib.request.Request(sys.argv[1] + "/api/session/login", body, {"Content-Type": "application/json"}), timeout=10)
print(next(c.split(";")[0][len("token="):] for c in r.headers.get_all("Set-Cookie") or [] if c.startswith("token=")))' \
  "http://127.0.0.1:$GATEWAY_PORT" 2>/dev/null) || { _gwt=""; echo "start.sh: no session from the gateway: its window shows its own sign-in" >&2; }
_cgt=$(COGNEE_PASSWORD="$(env_value COGNEE_PASSWORD || true)" python3 -I -c '
import json, os, sys, urllib.parse, urllib.request
form = urllib.parse.urlencode({"username": "default_user@example.com", "password": os.environ["COGNEE_PASSWORD"]}).encode()
print(json.load(urllib.request.urlopen(urllib.request.Request(sys.argv[1] + "/api/v1/auth/login", form), timeout=10))["access_token"])' \
  "$_cg" 2>/dev/null) || { _cgt=""; echo "start.sh: no token from Cognee: its window shows its own sign-in" >&2; }
_users=$(env_value DESKTOP_USERS || true)
for _u in ${_users:-owner}; do
  case "$_u" in *[!a-z0-9_-]*) echo "start.sh: DESKTOP_USERS: '$_u' is not a name of a-z, 0-9, _ and -" >&2; continue ;; esac
  _var="DESKTOP_PASSWORD_$(printf '%s' "$_u" | tr 'a-z-' 'A-Z_')"; _pw=$(env_value "$_var" || true)
  [ -n "$_pw" ] || { echo "start.sh: $_u cannot sign in to the desktop: $_var is empty (scripts/settings.sh makes the owner's)" >&2; continue; }
  _h=$(printf '%s\n' "$_pw" | "$ENGINE" run --rm -i "${DESKTOP_IMAGE:-docker.io/library/caddy:2.11.7-alpine}" caddy hash-password) || continue
  _k=$(python3 -I -c 'import secrets; print(secrets.token_urlsafe(32))')
  DESKTOP_ACCOUNTS="$DESKTOP_ACCOUNTS$_u $_h
"; DESKTOP_KEYS="$DESKTOP_KEYS$_u $_k
"; [ "$container" != 1 ] || DESKTOP_LOGINS="$DESKTOP_LOGINS$_k/agent \"Basic $(printf '%s' "$AGENT_TERMINAL_CREDENTIAL" | base64 | tr -d '\n')\"
"; [ -z "$_gwt" ] || DESKTOP_LOGINS="$DESKTOP_LOGINS$_k/gateway \"Bearer $_gwt\"
"; [ -z "$_cgt" ] || DESKTOP_LOGINS="$DESKTOP_LOGINS$_k/cognee \"Bearer $_cgt\"
$_k/cognee-api \"Bearer $_cgt\"
"
done
unset _pw _gwt _cgt _k _h
export DESKTOP_ACCOUNTS DESKTOP_KEYS DESKTOP_LOGINS
services="judge desktop-cascode desktop-graphboard cognee-ui desktop"; servers="cascode graphboard morphogen"
profiles="--profile agent --profile desktop"
# the windows: each a web UI on its own loopback origin; the page may frame only these (DESKTOP_FRAME_SRC, Viewspace's CSP)
apps="cognee=http://127.0.0.1:$COGNEE_UI_PORT gateway=http://127.0.0.1:$GATEWAY_UI_PORT"
[ "$container" != 1 ] || apps="agent=http://127.0.0.1:$AGENT_TERMINAL_PORT $apps"
# the agent's terminal is one of them, served from ttyd's socket (S-301)
_agent_app=""; [ "$container" != 1 ] || _agent_app="agent $AGENT_TERMINAL_PORT unix//run/agent-terminal/ttyd.sock,"
DESKTOP_FRAME_SRC=$(for a in $apps; do printf '%s ' "${a#*=}"; done); export DESKTOP_FRAME_SRC="${DESKTOP_FRAME_SRC% }"
if [ -n "${DESKTOP_FIXTURE:-}" ]; then
  # Viewspace's test server, in Go: built once per pin (needs Go on the host only for this)
  [ -x "$viewspace/bin/viewspace-fixture" ] || {
    command -v go >/dev/null || { echo "start.sh: DESKTOP_FIXTURE=1 needs Go, to build Viewspace's cmd/viewspace-fixture" >&2; exit 1; }
    (cd "$viewspace" && CGO_ENABLED=0 go build -trimpath -o bin/viewspace-fixture ./cmd/viewspace-fixture) >&2; }
  services="$services desktop-fixture"; servers="$servers fixture"; profiles="$profiles --profile desktop-fixture"
fi
ports="cascode=$DESKTOP_CASCODE_PORT graphboard=$DESKTOP_GRAPHBOARD_PORT morphogen=$judge_port fixture=$DESKTOP_FIXTURE_PORT"
# Viewspace knows no product (S-274): what each part is, in words, goes in its JSON files; servers.caddy routes
# /mcp/NAME/ to each server
python3 - "$gen" "$(_p DESKTOP_SANDBOX_PORT 8101)" "$servers" "$root" "$apps" "$ports" \
  "${_agent_app}gateway $GATEWAY_UI_PORT 127.0.0.1:$GATEWAY_PORT,cognee $COGNEE_UI_PORT 127.0.0.1:$COGNEE_UI_SERVER_PORT,cognee-api $COGNEE_UI_API_PORT ${_cg#http://}" <<'PY'
import json, sys
gen, box, servers, root, apps, ports = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4], sys.argv[5].split(), dict(p.split("=") for p in sys.argv[6].split())
SERVERS = {
    "cascode": {"title": "Cascode", "about": "Fast decisions that learn: System 1 skills, and when they escalate to System 2 or to you.",
                "viewTitles": {"ui://cascode/skills": "Skills"}},
    "graphboard": {"title": "graphboard", "about": "Memory and knowledge as a graph: what the agent remembers, with its sources.",
                   "viewTitles": {"ui://graphboard/board": "Memory graph"}},
    "morphogen": {"title": "Morphogen", "about": "Measures and judges changes, so the agent never grades its own work."},
    "fixture": {"title": "Fixture", "about": "A test server with one view (Viewspace's cmd/viewspace-fixture)."},
}
APPS = {
    "agent": {"title": "Agent", "window": "Terminal",
              "about": "The agent you talk to, in its terminal: the same session as the terminal scripts/start.sh opened, so both are one conversation. Shown once start.sh has started it."},
    "cognee": {"title": "Cognee", "window": "Cognee",
               "about": "The memory engine's own UI: its datasets, graph and search, signed in as default_user@example.com."},
    "gateway": {"title": "Gateway", "window": "Bifrost",
                "about": "The model gateway's own UI (Bifrost): every model call, its providers, models, keys and logs."},
}
json.dump({"sandboxOrigin": f"http://127.0.0.1:{box}", "agentRoot": root, "title": "Substrate",
           "lede": "Your agent's workspace: talk to it, see what it has learned to decide, what it remembers, and how changes to it are judged.",
           "startHint": "Start it with scripts/desktop.sh, which starts all three products and this page.",
           "order": ["agent", "gateway", "cascode", "graphboard", "cognee", "morphogen"]}, open(f"{gen}/config.json", "w"))
json.dump([{"name": n, **SERVERS.get(n, {}), "url": f"/mcp/{n}/mcp"} for n in servers], open(f"{gen}/servers.json", "w"))
json.dump([{"name": n, **APPS.get(n, {}), "url": u + "/"} for n, u in (a.split("=", 1) for a in apps)], open(f"{gen}/apps.json", "w"))
open(f"{gen}/servers.caddy", "w").write("".join(f"import mcp {n} 127.0.0.1:{ports[n]}\n" for n in servers))
# the web UIs the desktop's Caddy serves itself, so that it may frame them and sign them in (S-279): the gateway's, and
# Cognee's UI with the Cognee it calls (S-286)
open(f"{gen}/apps.caddy", "w").write("".join(f"import app {a}\n" for a in sys.argv[7].split(",")))
PY
# what a desktop of another root (or with other options) ran and this one does not
# (never `rm` with no names: that removes every service)
_old=$(for s in desktop-fixture; do case " $services " in *" $s "*) ;; *) echo "$s";; esac; done)
[ -z "$_old" ] || compose $profiles rm -sf $_old >/dev/null 2>&1 || true
# --remove-orphans: a service this compose file no longer has (desktop-agent, before S-271)
compose $profiles up -d --wait --remove-orphans $services >&2 || { echo "start.sh: the judge or the desktop did not start (scripts/logs.sh SERVICE)" >&2; exit 1; }
echo "The desktop: http://127.0.0.1:$(_p DESKTOP_PORT 8100)/   (the agent's folder $root; scripts/down.sh stops it)"
[ -z "$DESKTOP_ACCOUNTS" ] || echo "Sign in when the browser asks: ${_users:-owner}, with DESKTOP_PASSWORD_<NAME> from .env"
[ -z "${DESKTOP_ONLY:-}" ] || exit 0

[ "$container" = 1 ] || { echo "Starting the agent in $root (skills in skills/). Say what you want; it starts blank."
                          COGNEE_API_KEY=$COGNEE_AGENT_KEY exec "$graphboard/graphboard.py" agent "$root" "$@"; }
# The agent's container keeps running between starts (compose recreates it for another root or other arguments); this
# terminal attaches to its session, as the desktop's Agent window does
export AGENT_ARGS="$*"
compose --profile agent up -d --wait agent >&2 || { echo "start.sh: the agent did not start (scripts/logs.sh agent)" >&2; exit 1; }
echo "The agent in $root (skills in skills/), also in the desktop's Agent window. Ctrl-b d leaves it running; /exit ends it."
compose --profile agent exec agent sh "$SUBSTRATE_DEPLOY/runtime/agent.sh" session
