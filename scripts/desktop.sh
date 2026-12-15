#!/bin/sh
# The desktop (D4/D6; S-269; Viewspace, S-274): what scripts/start.sh brings up for ROOT, without opening the agent in
# this terminal: the stack when it is not up, ROOT's judge, and compose's desktop services (the products' MCP servers
# over ROOT, Cognee's UI, CloudCLI, Viewspace behind Caddy). Returns once they answer; scripts/down.sh stops them. The Agent window shows the agent's
# session once start.sh has started it (S-271).
#
#   scripts/desktop.sh [ROOT]          # ROOT: as start.sh (default ~/substrate-agent); prints http://127.0.0.1:8100/
#   DESKTOP_FIXTURE=1 ...              # also Viewspace's dev/fixture_server.py, a server with one ui:// view
# Ports (.env or the environment): DESKTOP_PORT 8100, DESKTOP_SANDBOX_PORT 8101, DESKTOP_{CASCODE,GRAPHBOARD,FIXTURE}_PORT
# 8801, 8802, 8804; the Morphogen view is ROOT's judge (AGENT_JUDGE_PORT, 8095); the windows AGENT_TERMINAL_PORT 8806
# (the agent's terminal), COGNEE_UI_PORT 8807 and CLOUDCLI_PORT 8808 (the agent's sessions, S-272).
DESKTOP_ONLY=1 exec sh "$(dirname "$0")/start.sh" "$@"
