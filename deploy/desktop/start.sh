#!/bin/sh
# What Viewspace's Caddyfile is given (its README, "What a composition gives it"), made at each start from compose's
# settings; then Caddy. One person signs in: `owner`, with DESKTOP_PASSWORD. No secret is an argument or in a file.
set -eu
[ -n "${DESKTOP_PASSWORD:-}" ] || { echo "DESKTOP_PASSWORD is not set" >&2; exit 1; }
at=http://127.0.0.1
export VIEWSPACE_GEN=/tmp/gen HOME=/tmp XDG_DATA_HOME=/tmp XDG_CONFIG_HOME=/tmp
mkdir -p "$VIEWSPACE_GEN"
cp /srv/apps.caddy "$VIEWSPACE_GEN/"
: > "$VIEWSPACE_GEN/servers.caddy"
echo '[]' > "$VIEWSPACE_GEN/servers.json"
# the windows in order, and the two that a first visit opens with: the assistant beside what holds its memory
if [ "${ASSISTANT_MEMORY:-}" = graph ]; then
  order='"chat", "lab", "graph", "memory"' beside=graph
  graph_about="What the assistant remembers, and the projects, as a graph that changes while you look."
  memory_title=Cognee memory_about="What Cognee holds, kept beside the graph."
else
  order='"chat", "lab", "memory", "graph"' beside=memory
  graph_about="The graph of the projects, as it changes. It runs once scripts/up.sh graph has started it."
  memory_title=Memory memory_about="What Cognee remembers, as a graph, with its search and its datasets."
fi
# Cognee's window only when Cognee runs
if [ "${COGNEE_ON:-}" = on ]; then
  memory_app=",
 {\"name\": \"memory\", \"title\": \"$memory_title\", \"window\": \"Memory graph\", \"url\": \"$at:$COGNEE_UI_PORT/knowledge-graph\",
  \"about\": \"$memory_about\"}"
  memory_frame="$at:$COGNEE_UI_PORT"
else
  memory_app= memory_frame= order='"chat", "lab", "graph"'
fi
cat > "$VIEWSPACE_GEN/config.json" <<JSON
{"title": "Substrate", "lede": "Your assistant and what it knows.", "sandboxOrigin": "$at:$VIEWSPACE_SANDBOX_PORT",
 "startHint": "Run scripts/up.sh.", "order": [$order],
 "open": [{"app": "chat", "width": 1}, {"app": "$beside", "width": 2}]}
JSON
cat > "$VIEWSPACE_GEN/apps.json" <<JSON
[{"name": "chat", "title": "Assistant", "window": "Assistant", "url": "$at:$DESKTOP_CHAT_PORT/",
  "about": "Write to the assistant, watch each step it takes, and say how it did."},
 {"name": "lab", "title": "Lab", "window": "Lab", "url": "$at:$DESKTOP_LAB_PORT/",
  "about": "What Morphogen is trying, what waits for your yes, and the system's map and settings."},
 {"name": "graph", "title": "Graph", "window": "Graph", "url": "$at:$DESKTOP_GRAPH_PORT/",
  "about": "$graph_about"}$memory_app]
JSON
export VIEWSPACE_FRAME_SRC="$at:$DESKTOP_CHAT_PORT $at:$DESKTOP_LAB_PORT $at:$DESKTOP_GRAPH_PORT $memory_frame"

key=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')   # new at each start: the browser gets it with the page
VIEWSPACE_ACCOUNTS="owner $(printf %s "$DESKTOP_PASSWORD" | caddy hash-password --algorithm bcrypt --bcrypt-cost 12)"
VIEWSPACE_KEYS="owner $key"
basic="Basic $(printf %s "owner:$DESKTOP_PASSWORD" | base64 | tr -d '\n')"
VIEWSPACE_LOGINS="$key/chat \"$basic\"
$key/lab \"$basic\""
[ -z "${COGNEE_API_KEY:-}" ] || VIEWSPACE_LOGINS="$VIEWSPACE_LOGINS
$key/memory \"Bearer $COGNEE_API_KEY\""
[ -z "${GRAPH_OWNER_KEY:-}" ] || VIEWSPACE_LOGINS="$VIEWSPACE_LOGINS
$key/graph \"Bearer $GRAPH_OWNER_KEY\""
export VIEWSPACE_ACCOUNTS VIEWSPACE_KEYS VIEWSPACE_LOGINS
unset DESKTOP_PASSWORD COGNEE_API_KEY GRAPH_OWNER_KEY key basic
rm -f /tmp/memory.sock
exec caddy run --config /etc/caddy/Caddyfile
