#!/bin/sh
# What would stop working if a part of the stack stopped, as the graph expects it from the map and from what it saw come of earlier stops.
# Nothing is stopped, and nothing is written.
#
#   scripts/what-stops.sh graph-db       # a part by its name on the map (the lab's page Map)
set -eu
. "$(dirname "$0")/lib.sh"
[ $# = 1 ] || { sed -n 's/^#   //p' "$0" >&2; exit 2; }
ask=$(jq -cn --arg n "$1" '{board: "stack", thing: ["Component", $n], property: "works", value: "no"}')
got=$(graph_api expect "$ask") || { echo "$0: the graph has no part called $1, or does not answer; scripts/up.sh puts the map there" >&2; exit 1; }
printf %s "$got" | jq -r --arg n "$1" 'map(select(.distance > 0)) | if length == 0 then "nothing needs \($n)" else .[] | "\(.name // .key)\t\(.p * 100 | round) % likely\twithin \(.within) s" end'
