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
# the windows in order, each with its project's name (S-377); a first visit opens with two: the assistant beside what holds its memory
cat > "$VIEWSPACE_GEN/config.json" <<JSON
{"title": "Substrate", "lede": "Your assistant and what it knows.", "sandboxOrigin": "$at:$VIEWSPACE_SANDBOX_PORT",
 "startHint": "Run scripts/up.sh.", "order": ["chat", "lab", "graph", "gateway"],
 "open": [{"app": "chat", "width": 1}, {"app": "graph", "width": 2}]}
JSON
cat > "$VIEWSPACE_GEN/apps.json" <<JSON
[{"name": "chat", "title": "Cascode", "window": "Cascode", "url": "$at:$DESKTOP_CHAT_PORT/",
  "about": "What waits for you today; write to the assistant, watch each step it takes, and say how it did."},
 {"name": "lab", "title": "Morphogen", "window": "Morphogen", "url": "$at:$DESKTOP_LAB_PORT/",
  "about": "The lab: what is being tried, what waits for your yes, and the system's map and settings."},
 {"name": "graph", "title": "Graphboard", "window": "Graphboard", "url": "$at:$DESKTOP_GRAPH_PORT/",
  "about": "What the assistant remembers, and the projects, as a graph that changes while you look."},
 {"name": "gateway", "title": "Bifrost", "window": "Bifrost", "url": "$at:$DESKTOP_GATEWAY_PORT/",
  "about": "The model gateway: which models there are, every call and what it cost. What you change here lasts until it starts again."}]
JSON
export VIEWSPACE_FRAME_SRC="$at:$DESKTOP_CHAT_PORT $at:$DESKTOP_LAB_PORT $at:$DESKTOP_GRAPH_PORT $at:$DESKTOP_GATEWAY_PORT"

key=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')   # new at each start: the browser gets it with the page
VIEWSPACE_ACCOUNTS="owner $(printf %s "$DESKTOP_PASSWORD" | caddy hash-password --algorithm bcrypt --bcrypt-cost 12)"
VIEWSPACE_KEYS="owner $key"
basic="Basic $(printf %s "owner:$DESKTOP_PASSWORD" | base64 | tr -d '\n')"
VIEWSPACE_LOGINS="$key/chat \"$basic\"
$key/lab \"$basic\""
[ -z "${GRAPH_OWNER_KEY:-}" ] || VIEWSPACE_LOGINS="$VIEWSPACE_LOGINS
$key/graph \"Bearer $GRAPH_OWNER_KEY\""
[ -z "${GATEWAY_ADMIN_PASSWORD:-}" ] || VIEWSPACE_LOGINS="$VIEWSPACE_LOGINS
$key/gateway \"Basic $(printf %s "admin:$GATEWAY_ADMIN_PASSWORD" | base64 | tr -d '\n')\""
export VIEWSPACE_ACCOUNTS VIEWSPACE_KEYS VIEWSPACE_LOGINS
unset DESKTOP_PASSWORD GRAPH_OWNER_KEY GATEWAY_ADMIN_PASSWORD key basic
exec caddy run --config /etc/caddy/Caddyfile
