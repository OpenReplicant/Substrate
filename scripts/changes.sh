#!/bin/sh
# The changes the assistant's coder has proposed, and your yes to one. A yes puts the patch on a new local branch, from the
# commit the coder started at; your checkout and its files stay as they are, and nothing is pushed.
#
#   scripts/changes.sh          # list them, newest last
#   scripts/changes.sh N        # show the one in ledger entry N, and ask
set -eu
. "$(dirname "$0")/lib.sh"
home=$(realpath -m "$(setting COGNEE_HOME "$HOME/.local/share/substrate/cognee")")
ledger="$(setting ASSISTANT_HOME "$(dirname "$home")/assistant")/assistant.jsonl"
[ -s "$ledger" ] || { echo "$0: no ledger at $ledger" >&2; exit 1; }

if [ $# = 0 ]; then
  jq -r 'select(.entry.step == "changes") | .seq as $n | .at as $t | .entry.changes[]
    | "\($n)\t\($t)\t\(.repository)\t\([.patch | split("\n")[] | capture("^diff --git a/(?<f>.*) b/").f] | join(" "))"' "$ledger"
  exit 0
fi
n=$1
case $n in ''|*[!0-9]*) echo "usage: $0 [N]" >&2; exit 2 ;; esac
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
jq -ec --argjson n "$n" 'select(.seq == $n and .entry.step == "changes") | .entry.changes[]' "$ledger" > "$work/changes" ||
  { echo "$0: ledger entry $n holds no changes" >&2; exit 1; }

# a model wrote the patch: control characters are shown, not obeyed
jq -r '"== \(.repository), from \(.base[:10])\n\(.patch)"' "$work/changes" | cat -v | ${PAGER:-cat}
printf 'Put this on the branch coder/%s? Type yes: ' "$n"
read -r answer
[ "$answer" = yes ] || { echo "Left as it is."; exit 1; }

while IFS= read -r change; do
  name=$(printf '%s' "$change" | jq -r .repository) base=$(printf '%s' "$change" | jq -r .base)
  case $name in .|repos/cascode|repos/graphboard|repos/morphogen|repos/viewspace) ;; *) echo "$0: not a repository here: $name" >&2; exit 1 ;; esac
  printf '%s' "$change" | jq -rj .patch > "$work/patch"
  # in an index of its own, so that neither your checkout nor what you have staged is touched
  g() { GIT_INDEX_FILE="$work/index" git -C "$ROOT/$name" "$@"; }
  rm -f "$work/index"
  g read-tree "$base"
  g apply --cached "$work/patch"
  commit=$(printf 'Changes by the coder (ledger entry %s)\n' "$n" | g commit-tree "$(g write-tree)" -p "$base")
  g branch "coder/$n" "$commit"
  echo "$name: branch coder/$n"
done < "$work/changes"
