#!/usr/bin/env bash
# One dated, encrypted file with what cannot be made again: Cognee's data, the assistant's ledgers, the graph, .env
# (S-330, S-341) and your agents (agents/*.md). Models, images, repositories and the gateway's call log are not in it. Stop the stack first: nothing is
# copied while it is being written. The graph is in it if its volume is there: its database alone is started for a
# pg_dump, and stopped again.
#
#   scripts/backup.sh FOLDER           # writes FOLDER/substrate-DATE.tar.zst.gpg; gpg asks for a passphrase
#   scripts/backup.sh --restore FILE   # puts it back, only where there is nothing yet
#
# Keep FOLDER on another disk or machine, and the passphrase apart from both: without it the file cannot be read.
# The way back, on a machine where the graph's volume is there already (`scripts/down.sh` first; this deletes that graph):
#   podman volume rm substrate_graph-data; then --restore as above, which fills a new one with pg_restore.
# BACKUP_PASSPHRASE_FILE names a file that holds the passphrase, for when no one is there to type it.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
umask 077
die() { echo "$0: $*" >&2; exit 1; }
locked() {
  local given=()
  [ -z "${BACKUP_PASSPHRASE_FILE:-}" ] || given=(--batch --pinentry-mode loopback --passphrase-file "$BACKUP_PASSPHRASE_FILE")
  gpg --quiet "${given[@]}" "$@"
}
homes() {   # as scripts/up.sh has them
  COGNEE_HOME=$(realpath -m "$(setting COGNEE_HOME "$HOME/.local/share/substrate/cognee")")
  ASSISTANT_HOME=$(realpath -m "$(setting ASSISTANT_HOME "$(dirname "$COGNEE_HOME")/assistant")")
}

# the graph: its database, started alone, is asked and filled through its container, never by its files
volume=${PROJECT}_graph-data
db() { compose --profile graph "$@"; }
db_in() { db exec -T graph-db "$@"; }
db_started=
db_start() { graph_images; db_started=1; db up -d --wait graph-db >&2; }
db_stop() { [ -z "$db_started" ] || db rm -sf graph-db >/dev/null 2>&1 || true; db_started=; }

[ -n "${1:-}" ] || { sed -n 's/^#   //p' "$0" >&2; exit 2; }
running=$("$ENGINE" ps --filter label=com.docker.compose.project="$PROJECT" --format '{{.Names}}')
if [ -n "$running" ] || systemctl --user is-active -q "$UNIT" 2>/dev/null; then die "the stack is running; scripts/down.sh first"; fi
mkdir -p "$ROOT/.state"
tmp=$(mktemp -d "$ROOT/.state/backup.XXXXXX"); out=; made=
trap 'db_stop; [ -z "$made" ] || "$ENGINE" volume rm "$volume" >/dev/null 2>&1 || true; rm -rf "$tmp"; [ -z "$out" ] || rm -f "$out.part"' EXIT

if [ "$1" = --restore ]; then
  file=${2:?the file to restore}
  locked --decrypt "$file" | tar --zstd -x -C "$tmp"
  for f in cognee/system cognee/data assistant env cognee-home; do [ -e "$tmp/$f" ] || die "$file has no $f"; done
  mine=$ENV_FILE
  [ -e "$mine" ] || ENV_FILE="$tmp/env"
  homes
  for at in "$COGNEE_HOME/system" "$COGNEE_HOME/data" "$ASSISTANT_HOME"; do
    [ ! -e "$at" ] || [ -z "$(ls -A "$at")" ] || die "$at is not empty; move it away first. Nothing was changed"
  done
  was=$(cat "$tmp/cognee-home")   # Cognee keeps the whole path of each file it was given
  [ "$was" = "$COGNEE_HOME" ] || die "this data belongs in $was; set COGNEE_HOME to that. Nothing was changed"
  if [ -e "$tmp/graph.dump" ]; then
    ! "$ENGINE" volume inspect "$volume" >/dev/null 2>&1 ||
      die "the volume $volume is there; remove it first ($ENGINE volume rm $volume). Nothing was changed"
    # first, since it is what can fail; a volume that was not filled is removed again
    made=1; db_start
    # its roles, which a dump of one database does not hold; the one for postgres is there already, and says so
    db_in psql -q -U postgres -d postgres < "$tmp/graph-roles.sql" >/dev/null 2>&1
    # --create makes the database anew with its own settings, which a restore into the empty one would leave out
    { db_in pg_restore -U postgres -d template1 --clean --create --exit-on-error < "$tmp/graph.dump" &&
      db_in psql -q -U postgres -d postgres -v ON_ERROR_STOP=1 < "$ROOT/deploy/graph/restore.sql" >/dev/null; } ||
      die "the graph did not restore. Nothing was changed"
    db_stop; made=
  fi
  mkdir -p "$COGNEE_HOME" "$ASSISTANT_HOME"
  cp -a "$tmp/cognee/." "$COGNEE_HOME/"
  cp -a "$tmp/assistant/." "$ASSISTANT_HOME/"
  # an agent that is here stays as it is
  for f in "$tmp"/agents/*.md; do
    [ -e "$f" ] && [ ! -e "$ROOT/agents/${f##*/}" ] || continue
    mkdir -p "$ROOT/agents"; cp "$f" "$ROOT/agents/"
  done
  if [ ! -e "$mine" ]; then install -m 600 "$tmp/env" "$mine"
  elif ! cmp -s "$tmp/env" "$mine"; then
    echo "your .env was kept and is not the backup's: this data needs the COGNEE_PASSWORD and COGNEE_API_KEY it was made with" >&2
  fi
  echo "restored; scripts/up.sh starts it"
  exit
fi

[ -d "$1" ] || die "no folder $1"
homes
for at in "$COGNEE_HOME/system" "$COGNEE_HOME/data" "$ASSISTANT_HOME" "$ENV_FILE"; do [ -e "$at" ] || die "nothing to back up: no $at"; done
mkdir "$tmp/cognee"
cp -a "$COGNEE_HOME/system" "$COGNEE_HOME/data" "$tmp/cognee/"
cp -a "$ASSISTANT_HOME" "$tmp/assistant"
cp "$ENV_FILE" "$tmp/env"
echo "$COGNEE_HOME" > "$tmp/cognee-home"
mkdir "$tmp/agents"
for f in "$ROOT"/agents/*.md; do
  [ ! -e "$f" ] || [ "${f##*/}" = README.md ] || cp "$f" "$tmp/agents/"
done
graph=()
if "$ENGINE" volume inspect "$volume" >/dev/null 2>&1; then
  db_start
  db_in pg_dumpall -U postgres --roles-only --no-role-passwords > "$tmp/graph-roles.sql"
  db_in pg_dump -U postgres -Fc postgres > "$tmp/graph.dump"
  db_stop
  graph=(graph-roles.sql graph.dump)
fi
out="$(realpath "$1")/substrate-$(date +%Y-%m-%d-%H%M%S).tar.zst.gpg"
tar --zstd -c -C "$tmp" cognee assistant env cognee-home agents "${graph[@]}" | locked --symmetric --cipher-algo AES256 --output "$out.part"
# read back and compared with what went in, before it gets its name
locked --decrypt "$out.part" | tar --zstd -d -C "$tmp" || die "the copy does not read back as it was written"
mv "$out.part" "$out"
echo "wrote $out ($(du -h "$out" | cut -f1)), and read it back"
