#!/bin/sh
# What scripts/lib.sh (graph_stack) tells the graph of the map, with a graph that only writes down what it is told; and what scripts/restart.sh starts. Offline.
set -eu
cd "$(dirname "$0")/../.."
# Podman 4.9 refuses a container whose tmpfs names an owner, which Docker takes
! grep -nE 'tmpfs:.*[:,](uid|gid)=' deploy/*.yaml || { echo "FAIL a tmpfs with uid= or gid= does not start with Podman" >&2; exit 1; }
fail() { echo "FAIL $*" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export SUBSTRATE_ENV_FILE="$tmp/env"; echo GRAPH_OWNER_KEY=stand-in >"$tmp/env"
. scripts/lib.sh
ROOT=$tmp; mkdir -p "$tmp/.state/maintain"
answer='{"missing":[]}'
graph_api() { printf '%s %s\n' "$1" "$2" >>"$tmp/told"; echo "$answer"; }
graph_embed() { :; }
# what the graph has: a part that is on the map no longer, a link that is not either, and one that the graph learned itself
curl() {
  cat >/dev/null
  echo '{"nodes":[{"id":"1","type":"Component","key":"graph"},{"id":"2","type":"Component","key":"graph-db"},{"id":"3","type":"Component","key":"gone"}],
    "edges":[{"id":"e1","origin":"map","source":"1","relation":"depends_on","target":"2"},{"id":"e2","origin":"map","source":"2","relation":"depends_on","target":"1"},
      {"id":"e3","origin":"learned","source":"2","relation":"depends_on","target":"1"}]}'
}

graph_stack || fail "without a map the board is to be made all the same"
grep -q '^rules ' "$tmp/told" || fail "the rule is not told"
! grep -q '"nodes"' "$tmp/told" || fail "parts were told without a map"

cat >"$tmp/.state/maintain/map.json" <<'MAP'
{"parts": [{"id": "system:s", "name": "s", "title": "s", "kind": "System", "parent": null},
  {"id": "component:graph", "name": "graph", "title": "graph", "kind": "Component", "about": "a \"graph\"", "type": "service", "parent": "system:s"},
  {"id": "component:graph-db", "name": "graph-db", "title": "graph-db", "kind": "Component", "parent": "component:graph"}],
 "links": [{"from": "component:graph", "to": "component:graph-db", "kind": "needs"}, {"from": "component:graph", "to": "component:graph-db", "kind": "uses"},
  {"from": "component:graph", "to": "resource:gpu", "kind": "needs"}]}
MAP
graph_stack || fail "the map was not taken"
sed -n 's/^forget //p' "$tmp/told" | jq -e '.nodes == [["Component", "gone"]] and .edges == ["e2"]' >/dev/null ||
  fail "what is forgotten is not just what has gone from the map"
sed -n 's/^add //p' "$tmp/told" | tail -n 1 | jq -e '(.nodes | length) == 2 and
  .edges == [{source: ["Component", "graph"], relation: "depends_on", target: ["Component", "graph-db"]},
             {source: ["Component", "graph-db"], relation: "part_of", target: ["Component", "graph"]}]' >/dev/null ||
  fail "the parts or their links are wrong"
answer='{"missing":[["Component","x"]]}'
! graph_stack || fail "a link that the graph could not place went unsaid"

# scripts/restart.sh starts what crashed and nothing that was stopped
mkdir "$tmp/bin"; cat >"$tmp/bin/podman" <<'STUB'
#!/bin/sh
case $1 in
  ps) printf '%s\n' crashed ended stopped killed memory once ;;
  inspect) case $2 in crashed) echo 139 false unless-stopped ;; ended) echo 0 false unless-stopped ;; stopped) echo 143 false unless-stopped ;;
    killed) echo 137 false unless-stopped ;; memory) echo 137 true unless-stopped ;; once) echo 1 false no ;; esac ;;
  start) echo "$2" >>"$STARTED" ;;
esac
STUB
chmod +x "$tmp/bin/podman"; echo CONTAINER_ENGINE=podman >>"$tmp/env"
STARTED="$tmp/started" PATH="$tmp/bin:$PATH" sh scripts/restart.sh >/dev/null
[ "$(paste -sd, "$tmp/started")" = crashed,memory ] || fail "restart.sh started: $(paste -sd, "$tmp/started")"
echo "stack checked"
