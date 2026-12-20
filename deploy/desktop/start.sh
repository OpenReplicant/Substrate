#!/bin/sh
# What Viewspace's Caddyfile is given (its README, "What a composition gives it"), made at each start from compose's
# settings; then Caddy. One person signs in: `owner`, with VIEWSPACE_APP_PASSWORD. No secret is an argument or in a file.
set -eu
[ -n "${VIEWSPACE_APP_PASSWORD:-}" ] || { echo "VIEWSPACE_APP_PASSWORD is not set" >&2; exit 1; }
at=http://127.0.0.1
export VIEWSPACE_GEN=/tmp/gen HOME=/tmp XDG_DATA_HOME=/tmp XDG_CONFIG_HOME=/tmp
mkdir -p "$VIEWSPACE_GEN"
cp /srv/apps.caddy "$VIEWSPACE_GEN/"
: > "$VIEWSPACE_GEN/servers.caddy"
echo '[]' > "$VIEWSPACE_GEN/servers.json"
cat > "$VIEWSPACE_GEN/config.json" <<JSON
{"title": "Substrate", "lede": "Your assistant and what it remembers.", "sandboxOrigin": "$at:$VIEWSPACE_SANDBOX_PORT",
 "startHint": "Run scripts/up.sh.", "order": ["chat", "memory"]}
JSON
cat > "$VIEWSPACE_GEN/apps.json" <<JSON
[{"name": "chat", "title": "Assistant", "window": "Chat", "url": "$at:$DESKTOP_CHAT_PORT/",
  "about": "Write to the assistant, watch what it does, and say how it did."},
 {"name": "memory", "title": "Memory", "window": "Memory graph", "url": "$at:$COGNEE_UI_PORT/knowledge-graph",
  "about": "What Cognee remembers, as a graph, with its search and its datasets."}]
JSON
export VIEWSPACE_FRAME_SRC="$at:$DESKTOP_CHAT_PORT $at:$COGNEE_UI_PORT"

key=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')   # new at each start: the browser gets it with the page
VIEWSPACE_ACCOUNTS="owner $(printf %s "$VIEWSPACE_APP_PASSWORD" | caddy hash-password --algorithm bcrypt --bcrypt-cost 12)"
VIEWSPACE_KEYS="owner $key"
VIEWSPACE_LOGINS="$key/chat \"Basic $(printf %s "owner:$VIEWSPACE_APP_PASSWORD" | base64 | tr -d '\n')\""
[ -z "${COGNEE_API_KEY:-}" ] || VIEWSPACE_LOGINS="$VIEWSPACE_LOGINS
$key/memory \"Bearer $COGNEE_API_KEY\""
export VIEWSPACE_ACCOUNTS VIEWSPACE_KEYS VIEWSPACE_LOGINS
unset VIEWSPACE_APP_PASSWORD COGNEE_API_KEY key
rm -f /tmp/memory.sock
exec caddy run --config /etc/caddy/Caddyfile
