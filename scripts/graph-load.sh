#!/bin/sh
# Reads sources into the running graph, over its API: the merged pull requests of this repository
# and of those in repos/, DECISIONS.md, and the assistant's ledger, which is private and goes to a board of its own
# (conversations; the rest to projects), and what the lab has read in papers, with what came of trying it (board research, S-394). Read again as often as you like: only what is new changes anything. A clone in
# repos/ is read as it is: `git -C repos/NAME pull` first for what was merged since.
#
#   scripts/graph-load.sh                          # all four
#   scripts/graph-load.sh repos|decisions|log|research...   # some of them
#
# It runs Graphboard's own loader in a container of its own, with what it reads mounted read-only: of each repository only
# its .git, so that no .env is in reach.
set -eu
. "$(dirname "$0")/lib.sh"
die() { echo "$0: $*" >&2; exit 1; }
[ $# -gt 0 ] || set -- repos decisions log research
for what; do case $what in repos|decisions|log|research) ;; *) die "repos, decisions, log or research, not '$what'" ;; esac; done
graph_images
[ -n "$(compose ps -q --status running graph)" ] || die "the graph is not running; scripts/up.sh"

url=http://graph:8120
calls= mounts= boards=
# one -v for each, kept a line apart: a path may hold a space
mount() { mounts="$mounts$1:$2:ro
"; }
call() { calls="$calls Graphboard.Load.main(~w($url $*));"; }
for what; do
  case $what in
    repos)
      for n in substrate graphboard cascode morphogen viewspace; do
        if [ "$n" = substrate ]; then dir=$ROOT repo=https://github.com/OpenReplicant/Substrate name=Substrate
        else
          clone "$n"; dir=$ROOT/repos/$n repo=$(part_field "$n" url)
          name=${repo##*/}
        fi
        mount "$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir)" "/src/$n"
        call git "/src/$n" "$name" "$repo"
      done
      boards="$boards projects" ;;
    decisions)
      mount "$ROOT/DECISIONS.md" /src/DECISIONS.md
      call decisions /src/DECISIONS.md substrate https://github.com/OpenReplicant/Substrate/blob/main/DECISIONS.md
      boards="$boards projects" ;;
    log)
      ledger=$(realpath -m "$(setting ASSISTANT_HOME "$HOME/.local/share/substrate/assistant")")/assistant.jsonl
      if [ -f "$ledger" ]; then
        mount "$ledger" /src/assistant.jsonl
        PERSON_NAME=$(person_name); export PERSON_NAME
        # the name goes by the environment, as it may hold a space
        calls="$calls Graphboard.Load.main(~w($url ledger /src/assistant.jsonl assistant) ++ [System.get_env(~s(PERSON_NAME))]);"
        boards="$boards conversations"
      else echo "no log yet: $ledger" >&2; fi ;;
    research)
      # `maintain` writes it with `research:` on (docs/using.md)
      list=$ROOT/.state/maintain/research/research/hopper.json
      if [ -f "$list" ]; then
        mount "$list" /src/hopper.json
        call research /src/hopper.json substrate
        boards="$boards research"
      else echo "no papers read yet: $list" >&2; fi ;;
  esac
done
[ -n "$calls" ] || exit 0

image=localhost/substrate-graph-load:${GRAPH_IMAGE##*:}
built=$("$ENGINE" build -q -t "$image" --build-arg GRAPH_IMAGE="$GRAPH_IMAGE" -f "$ROOT/deploy/graph/Containerfile" "$ROOT/deploy/graph" 2>&1) ||
  die "$built"

# as you, so that it may read your files
if [ "$ENGINE" = podman ]; then as=--userns=keep-id:uid=1000,gid=1000; else as=--user=$(id -u):$(id -g); fi
set -- "$as"
while IFS= read -r m; do [ -z "$m" ] || set -- "$@" -v "$m"; done <<MOUNTS
$mounts
MOUNTS
GRAPHBOARD_KEY=$(env_value GRAPH_OWNER_KEY); export GRAPHBOARD_KEY   # by name: the key is on no command line
[ -n "$GRAPHBOARD_KEY" ] || die "no GRAPH_OWNER_KEY in $ENV_FILE"
"$ENGINE" run --rm --network "${PROJECT}_default" --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges \
  -e HOME=/tmp -e GRAPHBOARD_KEY -e PERSON_NAME "$@" "$image" /app/bin/graphboard eval "$calls"
for b in $(printf '%s\n' $boards | sort -u); do graph_embed "$b"; done
