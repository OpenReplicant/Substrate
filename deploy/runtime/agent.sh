#!/bin/sh
# The agent's container (compose's agent; S-271): the agent runs in one tmux session, `agent`, and every place you talk
# to it attaches to that session, so they are one conversation: the desktop's Agent window (ttyd, a terminal in a web
# page) and your terminal (scripts/start.sh). Closing either leaves the agent running; /exit in it ends the session, and
# the next attach starts a new one.
#
#   agent.sh serve      # the container's process: prepare graphboard's scripts, start the session, serve it with ttyd
#   agent.sh session    # attach to the session (start it when there is none): what start.sh runs in your terminal
# From the environment (compose's agent): SUBSTRATE_GRAPHBOARD, AGENT_ROOT, AGENT_HARNESS, AGENT_WEBSEARCH, AGENT_ARGS (more words for the
# harness, split on spaces), AGENT_TERMINAL_CREDENTIAL (ttyd's user:password; S-301).
set -eu
gb=$SUBSTRATE_GRAPHBOARD
case "${1:-}" in
  run) shift
    # the manager's harness (S-275): OpenCode, with the settings start.sh wrote (mounted at /etc/opencode, OpenCode's
    # managed settings), in the plain working folder; AGENT_HARNESS=claude: graphboard's Claude Code launch.
    # OpenCode reads no project settings (the agent could write them) and fetches nothing: no model list, no plugins,
    # no language servers, no updates.
    if [ "${AGENT_HARNESS:-opencode}" = opencode ]; then
      mkdir -p "$AGENT_ROOT/work" && cd "$AGENT_ROOT/work"
      # web search (S-278), off unless AGENT_WEBSEARCH names a service: the queries go to Exa's or Parallel's hosted one
      case "${AGENT_WEBSEARCH:-}" in exa) export OPENCODE_ENABLE_EXA=1 ;; parallel) export OPENCODE_ENABLE_PARALLEL=1 ;; esac
      OPENCODE_DISABLE_PROJECT_CONFIG=1 OPENCODE_DISABLE_CLAUDE_CODE=1 OPENCODE_DISABLE_MODELS_FETCH=1 \
      OPENCODE_DISABLE_DEFAULT_PLUGINS=1 OPENCODE_DISABLE_LSP_DOWNLOAD=1 OPENCODE_DISABLE_AUTOUPDATE=1 \
        exec opencode ${AGENT_ARGS:-}
    fi
    # AGENT_HARNESS=little-coder (S-295): its models from start.sh (mounted at /etc/little-coder), the model's thinking
    # "high" (Qwen4's template refuses pi's default "medium"), in the plain working folder; its own permission gate
    if [ "${AGENT_HARNESS:-}" = little-coder ]; then
      mkdir -p "$AGENT_ROOT/work" && cd "$AGENT_ROOT/work"
      model=$(python3 -c 'import json; print(json.load(open("/etc/little-coder/models.json")).get("default", ""))')
      [ -n "$model" ] || { echo "agent.sh: little-coder needs a model: graphboard.yaml names none" >&2; exit 1; }
      LITTLE_CODER_MODELS_FILE=/etc/little-coder/models.json exec little-coder --model "$model:high" ${AGENT_ARGS:-}
    fi
    exec "$gb/graphboard.py" agent "$AGENT_ROOT" ${AGENT_ARGS:-} ;;
  session) exec tmux new-session -A -s agent sh "$0" run ;;
  serve)
    uv sync --quiet --script "$gb/graphboard.py"
    uv sync --quiet --script "$gb/mcp_server.py"
    cred=${AGENT_TERMINAL_CREDENTIAL:?start.sh gives the terminal a credential}; unset AGENT_TERMINAL_CREDENTIAL
    tmux new-session -d -s agent -x 160 -y 48 sh "$0" run
    tmux set-option -g mouse on          # the wheel scrolls the agent's output in the web terminal
    tmux set-option -g history-limit 20000
    # ttyd (S-301): on a Unix socket in a folder only you can open (no TCP port: no other user, no web page rebound to
    # 127.0.0.1), behind the desktop's Caddy, which serves it on AGENT_TERMINAL_PORT and adds the credential for a
    # signed-in user only (-c: anyone else gets a sign-in prompt); writable (-W), and only from its own page (-O)
    rm -f /run/agent-terminal/ttyd.sock
    exec ttyd -i /run/agent-terminal/ttyd.sock -c "$cred" -W -O -t titleFixed=Agent -t disableLeaveAlert=true \
      sh "$0" session ;;
  *) echo "usage: agent.sh serve|session|run" >&2; exit 2 ;;
esac
