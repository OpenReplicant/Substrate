#!/bin/sh
# .env from .env.example (settings added there since are appended), and each secret of deploy/secrets.txt that is missing
# made once. scripts/up.sh runs it; safe to run again.
set -eu
. "$(dirname "$0")/lib.sh"
umask 077
[ -f "$ENV_FILE" ] || { install -m 600 "$ROOT/.env.example" "$ENV_FILE"; echo "created $ENV_FILE"; }
chmod 600 "$ENV_FILE"

grep -E '^[A-Z][A-Z0-9_]*=' "$ROOT/.env.example" | while IFS= read -r line; do
  grep -q "^${line%%=*}=" "$ENV_FILE" || { printf '%s\n' "$line" >> "$ENV_FILE"; echo "added ${line%%=*}"; }
done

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
