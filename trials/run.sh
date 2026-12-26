#!/bin/sh
# Where a trial runs, for `morphogen maintain` (`trials:` in morphogen.local.yaml): one that asks no language model runs here, any other on Kaggle.
#
#   trials/run.sh run|status|get QUESTION       # as trials/kaggle/push.sh says
#
# Here means without a sandbox, which is safe as long as a trial only reads numbers from the change it is given: so HERE names each such script, and
# its part may change settings only (catalog/). MORPHOGEN: the commit of Morphogen that runs it.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd) HERE="questions/trials/recall.sh"
kept=${TRIALS_KEPT:-$HOME/.local/share/substrate/trials}
[ $# -ge 2 ] || { sed -n 2,7p "$0" >&2; exit 2; }
name=$2
case $name in ''|*[!a-z0-9-]*) echo "$0: not a question's name: $name" >&2; exit 2 ;; esac
# each command that its trial has must be that script, with a word or a patch
runs=$(grep -oE '(^|[ {,])sh [^ ]+' "$here/questions/$name.yaml" | sed 's/.*sh //' | sort -u)
[ "$runs" = "$HERE" ] || exec sh "$here/trials/kaggle/push.sh" "$@"
case $1 in
  status) if [ -d "$kept/$name" ]; then echo done; else echo none; fi ;;
  run)
    cd "$here"
    uv tool run -q --python '>=3.11' --from "git+https://github.com/OpenReplicant/Morphogen@${MORPHOGEN:?a commit of Morphogen}" morphogen questions run . "$name" </dev/null >&2
    mkdir -p "$kept"; rm -rf "$kept/$name.new"; cp -r "questions/runs/$name" "$kept/$name.new"; mv "$kept/$name.new" "$kept/$name" ;;
  get) mkdir -p "$here/questions/runs"; cp -r "$kept/$name" "$here/questions/runs/" ;;
  *) echo "$0: run, status or get, not $1" >&2; exit 2 ;;
esac
