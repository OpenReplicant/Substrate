#!/bin/sh
# Stop the stack, wherever Morphogen runs. Data stays; `scripts/down.sh --volumes` deletes the gateway's call log and the
# graph (asks first).
set -eu
. "$(dirname "$0")/lib.sh"
if [ "${1:-}" = --volumes ]; then
  printf '%s' "Delete the gateway's call log and the graph? Type yes: "
  read -r answer
  [ "$answer" = yes ] || { echo "Kept."; exit 1; }
fi
systemctl --user stop "$RESTART_UNIT.timer" 2>/dev/null || true
systemctl --user stop "$UNIT" 2>/dev/null || true
systemctl --user stop "$MAINTAIN_UNIT" 2>/dev/null || true
MORPHOGEN_ON=host   # its file names every service
compose --profile '*' down --remove-orphans "$@"
