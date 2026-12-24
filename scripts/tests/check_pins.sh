#!/bin/sh
# Offline pin check (S2): each commit repos.yaml pins exists in its clone in repos/ and has what the stack relies on
# there. Gaps are warnings until STRICT_PINS=1, so the suite stays green while a pin waits for you; a missing clone is
# skipped.
set -u
. "$(dirname "$0")/../lib.sh"
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
bad=0
warn() { echo "PINS WARNING: $*" >&2; bad=$((bad + 1)); }

# part|field|path|what must be there|why
while IFS='|' read -r name field path pattern why; do
  sha=$(part_field "$name" "$field"); repo="$ROOT/repos/$name"
  [ -n "$sha" ] || { warn "$name: no $field in repos.yaml"; continue; }
  [ -d "$repo/.git" ] || { echo "pins: $name: no clone in repos/, skipped"; continue; }
  git -C "$repo" cat-file -e "$sha^{commit}" 2>/dev/null || { warn "$name: $field $sha is not in repos/$name"; continue; }
  git -C "$repo" grep -qF -e "$pattern" "$sha" -- "$path" || warn "$name at $sha lacks '$pattern' in $path ($why)"
done <<'TABLE'
morphogen|system|system/lib|MORPHOGEN_CONFIG|deploy/assistant/assistant.exs is given by that name
morphogen|checked|.claude-plugin/plugin.json|morphogen|the plugin .claude/settings.json installs
morphogen|system|system/mix.exs|cascode_web|the assistant's page and scripts/assistant.sh
morphogen|system|Containerfile|(--target system)|deploy/compose.yaml builds that target
morphogen|kit|morphogen/maintain.py|live_days|scripts/up.sh starts `morphogen maintain`, and scripts/live.sh answers it
viewspace|checked|Caddyfile|VIEWSPACE_LOGINS|deploy/desktop signs its windows in with it
graphboard|checked|graphboard_cognee/server.py|"nuextract"|deploy/cognee's command
graphboard|checked|Containerfile|GRAPHBOARD_BIND|deploy/compose.yaml builds the graph's server from it
graphboard|checked|db/Containerfile|shared_preload_libraries=graph|and its database from this
graphboard|checked|lib/graphboard/load.ex|def main(|scripts/graph-load.sh
cognee|checked|cognee/api/client.py|app = FastAPI(|graphboard_cognee.server wraps Cognee's app
TABLE

# the plugin Claude Code installs here is the judge repos.yaml names (both in this repository: a mismatch fails)
plugin=$(jq -r .extraKnownMarketplaces.morphogen.source.ref "$ROOT/.claude/settings.json")
[ "$plugin" = "$(part_field morphogen checked)" ] || { echo "pins: .claude/settings.json installs Morphogen $plugin, not repos.yaml's" >&2; exit 1; }

if [ "$bad" -gt 0 ] && [ "${STRICT_PINS:-0}" = 1 ]; then exit 1; fi
echo "pins checked ($bad warning(s))"
