#!/bin/sh
# A service's recent log: scripts/logs.sh morphogen (or maintain, gateway, local-llm, cognee, extractor, embedder, collector, desktop, ...)
set -eu
. "$(dirname "$0")/lib.sh"
name=${1:?usage: scripts/logs.sh SERVICE}
if [ "$name" = morphogen ] && [ "$MORPHOGEN_ON" = host ]; then
  exec journalctl --user -u "$UNIT" -n 200 --no-pager -o cat
fi
[ "$name" != maintain ] || exec journalctl --user -u "$MAINTAIN_UNIT" -n 200 --no-pager -o cat
compose --profile '*' logs --tail 200 "$name"
