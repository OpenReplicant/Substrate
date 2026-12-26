#!/bin/sh
# Bring Substrate up to date, and go back by itself if it does not start (S-389).
#
#   scripts/update.sh              # what is new; a copy of your data; git pull; scripts/up.sh
#   scripts/update.sh SERVICE...   # the same, with the services that you give scripts/up.sh, such as: graph
#   scripts/update.sh --graph COPY # puts the graph of such a copy in the place of the one there is; asks first
#
# The copy is on this disk, of the graph, the assistant's ledgers and .env, in ~/.local/share/substrate/before-update, the newest five. It is for a way back
# and no backup: scripts/backup.sh makes one. Going back puts the files of Substrate and .env back, not the graph.
set -eu
dump() {   # FOLDER NAME: the graph, and the roles that a dump of one database does not hold
  compose exec -T graph-db pg_dumpall -h 127.0.0.1 -U postgres --roles-only --no-role-passwords </dev/null > "$1/$2-roles.sql" &&
    compose exec -T graph-db pg_dump -h 127.0.0.1 -U postgres -Fc postgres </dev/null > "$1/$2.dump"
}
graph_back() {   # COPY
  [ -s "$1/graph.dump" ] && [ -s "$1/graph-roles.sql" ] || die "$1 has no graph. Nothing was changed"
  printf '%s' "This stops everything, and puts the graph of $1 in the place of the one there is. What was added since goes. Type yes: "
  read -r answer; [ "$answer" = yes ] || { echo "Kept."; exit 1; }
  sh scripts/down.sh
  graph_images; compose up -d --wait graph-db
  dump "$1" replaced || die "the graph there is could not be copied first. Nothing was changed"
  compose rm -sf graph-db >/dev/null
  "$ENGINE" volume rm "${PROJECT}_graph-data" >/dev/null
  compose up -d --wait graph-db
  # as scripts/backup.sh --restore does: the role for postgres is there already, and says so
  compose exec -T graph-db psql -q -U postgres -d postgres < "$1/graph-roles.sql" >/dev/null 2>&1 || true
  compose exec -T graph-db pg_restore -U postgres -d template1 --clean --create --exit-on-error < "$1/graph.dump" ||
    die "it did not restore. The graph as it was is in $1/replaced.dump"
  compose rm -sf graph-db >/dev/null
  echo "put back; the one it replaced is $1/replaced.dump. scripts/up.sh starts everything"
}
main() {
  . "$(dirname "$0")/lib.sh"
  umask 077
  die() { echo "$0: $*" >&2; exit 1; }
  cd "$ROOT"
  [ -e "$ENV_FILE" ] || die "there is no $ENV_FILE yet: scripts/up.sh starts it the first time"
  if [ "${1:-}" = --graph ]; then graph_back "$(realpath "${2:?the folder of the copy}")"; return; fi
  old=$(git rev-parse HEAD)
  up=$(git rev-parse --abbrev-ref '@{upstream}' 2>/dev/null) || die "this branch follows none: git switch main"
  git fetch -q || die "the new version could not be fetched. Nothing was changed"
  new=$(git rev-parse '@{upstream}')
  if git merge-base --is-ancestor "$new" "$old"; then echo "nothing is new"; return; fi
  git merge-base --is-ancestor "$old" "$new" || die "you have commits of your own that $up does not have: merge it by hand. Nothing was changed"
  echo "new since $(git log -1 --format=%as "$old"):"
  git log --no-merges --format='- %s' "$old..$new" | sed 20q

  keep="${XDG_DATA_HOME:-$HOME/.local/share}/substrate/before-update"
  copy="$keep/$(date +%Y%m%dT%H%M%S)-$(git rev-parse --short "$old")"
  mkdir -p "$copy"
  cp "$ENV_FILE" "$copy/env"
  ledgers=$(setting ASSISTANT_HOME "$HOME/.local/share/substrate/assistant")
  for f in "$ledgers"/*.jsonl; do [ ! -e "$f" ] || cp "$f" "$copy/"; done
  if [ -n "$(compose ps -q --status running graph-db </dev/null)" ]; then
    dump "$copy" graph || die "the graph could not be copied. Nothing was changed"
  else
    echo "the graph does not run, so it is not in the copy" >&2
  fi
  echo "your data as it is now: $copy"

  git merge -q --ff-only "$new" || die "git could not take it: you changed a file that is new too (see above). Nothing was changed"
  # what a running service does not see changing
  if ! git diff --quiet "$old" "$new" -- deploy/gateway deploy/searxng 'deploy/assistant/*.yaml'; then sh scripts/down.sh || true; fi
  if sh scripts/up.sh "$@"; then
    echo "up to date"
    # only what this script made, by its form of name
    ls -d "$keep"/[0-9]*T[0-9]*-* | sort -r | sed 1,5d | while read -r was; do rm -rf "$was"; done
    return
  fi
  echo "$0: the new version does not start (why is above). Going back to $(git rev-parse --short "$old")" >&2
  git reset -q --keep "$old"
  cat "$copy/env" > "$ENV_FILE"
  sh scripts/down.sh || true
  if sh scripts/up.sh "$@"; then echo "$0: it runs again as before. Please tell us what failed: docs/start.md, Updating" >&2
  else echo "$0: the old version does not start either. If the graph is why: scripts/update.sh --graph $copy" >&2; fi
  exit 1
}
main "$@"   # read to its end before anything runs: the update may change this file
