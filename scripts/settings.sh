#!/bin/sh
# .env from .env.example (settings added there since are appended, and a changed default follows where yours was still the
# old one), and each secret of deploy/secrets.txt that is missing made once. scripts/up.sh runs it; safe to run again.
set -eu
. "$(dirname "$0")/lib.sh"
umask 077
first=
[ -f "$ENV_FILE" ] || { install -m 600 "$ROOT/.env.example" "$ENV_FILE"; echo "created $ENV_FILE"; first=1; }
chmod 600 "$ENV_FILE"

# A default that changed reaches .env only where the value there is still the old default. To tell that, the .env.example
# that .env was last filled from is kept in .state/ beside it; without that copy nothing is changed, only listed.
example=$ROOT/.env.example
last=$(dirname "$ENV_FILE")/.state/$(basename "$ENV_FILE").defaults
names() { sed -n 's/^\([A-Z][A-Z0-9_]*\)=.*/\1/p' "$1"; }
value() { sed -n "s/^$1=//p" "$2" | tail -1; }   # NAME FILE: as written, quotes and all
has() { grep -q "^$1=" "$2"; }
secret() { case $1 in *KEY*|*TOKEN*|*PASSWORD*|*SECRET*) ;; *) return 1 ;; esac; }
# not echo: sh's takes a backslash in a value for its own
tell() { printf '%s\n' "$*"; }
# only the default is ever shown, never what is in .env
default() { secret "$1" || printf ' (default: %s)' "${2:-empty}"; }

# until S-366 the assistant's ledger was beside Cognee's data, where that was, and Cognee could be its memory
if was=$(env_value COGNEE_HOME) && [ -n "$was" ] && [ -z "$(env_value ASSISTANT_HOME)" ]; then
  printf %s "$(dirname "$(realpath -m "$was")")/assistant" | env_put ASSISTANT_HOME
  tell "ASSISTANT_HOME says where the assistant's ledger is, which COGNEE_HOME did"
fi
if [ -n "$(env_value COGNEE_API_KEY)" ] && [ "$(env_value ASSISTANT_MEMORY)" != graph ]; then
  tell "the memory is the graph now, and Cognee is gone: once this runs, \`scripts/graph-load.sh log\` puts there what was said until now. Cognee's data stays on your disk"
fi

for n in $(names "$example"); do
  has "$n" "$ENV_FILE" || continue
  new=$(value "$n" "$example"); mine=$(value "$n" "$ENV_FILE")
  [ "$mine" != "$new" ] || continue
  if [ ! -f "$last" ]; then
    # a secret with no default is one that was made or given: there is nothing to say of it
    { secret "$n" && [ -z "$new" ]; } || tell "$n differs from the default, left as it is$(default "$n" "$new")"
    continue
  fi
  has "$n" "$last" || continue
  old=$(value "$n" "$last")
  [ "$old" != "$new" ] || continue
  # one that is empty stays so: that is how most things here are off, and none is turned on by itself
  if [ "$mine" = "$old" ] && [ -n "$mine" ] && ! secret "$n"; then
    printf %s "$new" | env_put "$n" empty
    tell "$n follows the new default$(default "$n" "$new")"
  else
    tell "$n: the default changed, yours is kept$(default "$n" "$new")"
  fi
done
if [ -f "$last" ]; then
  for n in $(names "$last"); do
    has "$n" "$example" || ! has "$n" "$ENV_FILE" || tell "$n is no longer a setting, left in $ENV_FILE"
  done
fi

# a last line without its newline would take the first appended setting into its value
[ -z "$(tail -c 1 "$ENV_FILE")" ] || echo >> "$ENV_FILE"
grep -E '^[A-Z][A-Z0-9_]*=' "$ROOT/.env.example" | while IFS= read -r line; do
  grep -q "^${line%%=*}=" "$ENV_FILE" && continue
  printf '%s\n' "$line" >> "$ENV_FILE"; echo "added ${line%%=*}"
done
( umask 022; mkdir -p "$(dirname "$last")" )
cp "$example" "$last.new" && mv "$last.new" "$last"
# where there is Docker and no Podman, the first .env says so (S-373)
if [ -n "$first" ] && [ -z "${CONTAINER_ENGINE:-}" ] && ! command -v podman >/dev/null && command -v docker >/dev/null; then
  printf docker | env_put CONTAINER_ENGINE
  echo "CONTAINER_ENGINE=docker, since there is Docker here and no Podman"
fi

grep -E '^[A-Z]' "$ROOT/deploy/secrets.txt" | while read -r name kind _; do
  [ -z "$(env_value "$name")" ] || continue
  size=${kind##*:}
  case $kind in
    token:*) head -c "$size" /dev/urandom | base64 | tr -d '=\n' | tr '+/' '-_' | env_put "$name" ;;
    key:*) _p=${kind#key:}; { printf %s "${_p%:*}"; head -c "$size" /dev/urandom | od -An -tx1 | tr -d ' \n'; } | env_put "$name" ;;
    *) continue ;;   # provided by you, or made by another script
  esac
  echo "made $name"
done
