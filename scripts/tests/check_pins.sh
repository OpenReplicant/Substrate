#!/bin/sh
# Offline pin check (S2). For each pin in repos.yaml: the commit exists in the local clone (repos/NAME, else the sibling
# folder), and what the dogfood instructions rely on is present at that pin. Missing pieces are WARNINGS (printed, exit 0)
# until STRICT_PINS=1, so the suite stays green while the pins wait for the user. A clone that is absent is skipped.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
PARENT=$(dirname "$ROOT")
bad=0
warn() { echo "PINS WARNING: $*" >&2; bad=$((bad + 1)); }

# a local clone of NAME: the one start.sh uses, else the sibling checkout (first argument NAME, then sibling folder names)
clone() {
  for d in "$ROOT/repos/$1" "$PARENT/$2" "$PARENT/$1"; do
    [ -e "$d/.git" ] && { echo "$d"; return 0; }
  done
  return 1
}
pin() { awk -v n="$1:" '$1==n{m=1;next} m&&/^[a-z]/{exit} m&&/checked:/{print $2; exit}' "$ROOT/repos.yaml"; }

# 1. every pin resolves
for name in morphogen graphboard cascode cognee viewspace; do
  case $name in cascode) sib="Dual-Process Harness";; morphogen) sib=Morphogen;; viewspace) sib=Viewspace;; *) sib=$name;; esac
  sha=$(pin $name)
  [ -n "$sha" ] || { warn "$name: no pin in repos.yaml"; continue; }
  repo=$(clone $name "$sib") || { echo "pins: $name: no local clone, skipped"; continue; }
  git -C "$repo" cat-file -e "$sha^{commit}" 2>/dev/null || warn "$name: pin $sha is not in $repo"
done

# the second commit of Morphogen, its system layer's (S-321), and that the assistant's configuration has what it uses there
sha=$(awk '$1=="morphogen:"{m=1;next} m&&/^[a-z]/{exit} m&&$1=="system:"{print $2; exit}' "$ROOT/repos.yaml")
if repo=$(clone morphogen Morphogen); then
  git -C "$repo" grep -qF "MORPHOGEN_CONFIG" "$sha" -- system/lib 2>/dev/null ||
    warn "morphogen's system layer pinned at $sha is missing or reads no MORPHOGEN_CONFIG (deploy/assistant)"
fi

# 2. features the instructions rely on: "repo|path|pattern|what relies on it"
while IFS='|' read -r name sib path pattern why; do
  [ -n "$name" ] || continue
  sha=$(pin "$name"); repo=$(clone "$name" "$sib") || { echo "pins: $name: no local clone, skipped"; continue; }
  git -C "$repo" cat-file -e "$sha^{commit}" 2>/dev/null || continue
  git -C "$repo" grep -qF -e "$pattern" "$sha" -- "$path" ||
    warn "$name pinned at $(echo "$sha" | cut -c1-7) lacks '$pattern' in $path ($why)"
done <<'TABLE'
cascode|Dual-Process Harness|cascode/mcp_server.py|stored once, as x-cascode.instructions|instructions.md rule 4 (new_skill stores the text once, x-cascode.instructions)
graphboard|graphboard|mcp_server.py|def note(words: str, source|deploy/dogfood-plugin/instructions.md rule 3 (friction notes)
graphboard|graphboard|graphboard_cognee/server.py|/graphboard/v1|compose's cognee (Cognee with graphboard's plugins, S-247, S-267)
cognee|cognee|cognee/api/client.py|app = FastAPI(|graphboard_cognee.server wraps Cognee's app
viewspace|Viewspace|Caddyfile|servers.caddy|start.sh writes the desktop's routes as servers.caddy (S-274)
viewspace|Viewspace|web/app.js|config.startHint|start.sh gives the desktop its words (S-274)
TABLE

# 3. the Morphogen plugin a person's Claude Code installs here is the Morphogen the stack runs (both in this repository,
# so they move together: a mismatch fails, not warns)
plugin=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["extraKnownMarketplaces"]["morphogen"]["source"]["ref"])' "$ROOT/.claude/settings.json")
[ "$plugin" = "$(pin morphogen)" ] || { echo "pins: .claude/settings.json installs Morphogen $plugin, repos.yaml pins $(pin morphogen); move them together" >&2; exit 1; }

if [ "$bad" -gt 0 ]; then
  echo "pins: $bad problem(s); move the pins in repos.yaml (the user decides) or set STRICT_PINS=1 to fail on them" >&2
  [ "${STRICT_PINS:-0}" = 1 ] && exit 1
fi
echo "pins checked ($bad warning(s))"
