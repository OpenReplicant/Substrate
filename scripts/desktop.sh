#!/bin/sh
# The desktop (D4/D6; desktop/README.md; S-269): what scripts/start.sh brings up for ROOT, without opening the agent in
# this terminal: the stack when it is not up, ROOT's judge, and compose's desktop services (the products' MCP servers
# over ROOT, the agent's environments, Caddy). Returns once they answer; scripts/down.sh stops them.
#
#   scripts/desktop.sh [ROOT]          # ROOT: as start.sh (default ~/substrate-agent); prints http://127.0.0.1:8100/
#   DESKTOP_FIXTURE=1 ...              # also desktop/dev/fixture_server.py, a server with one ui:// view
#   DESKTOP_AGENT=stub ...             # the agent's environments (chat with the main agent, watch its sub-agents) from a labelled
#                                      # local stub instead of the agent; DESKTOP_AGENT=off leaves them out (docs/environment-views.md)
# Ports (.env or the environment): DESKTOP_PORT 8100, DESKTOP_SANDBOX_PORT 8101, DESKTOP_{CASCODE,GRAPHBOARD,FIXTURE,AGENT}_PORT
# 8801, 8802, 8804, 8805; the Morphogen view is ROOT's judge (AGENT_JUDGE_PORT, 8095).
DESKTOP_ONLY=1 exec sh "$(dirname "$0")/start.sh" "$@"
