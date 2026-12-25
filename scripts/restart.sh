#!/bin/sh
# Start the stack's containers that crashed and stayed down (S-369). Podman restarts one that ends by itself, but tries once: when the start fails too,
# as on 2026-12-25 after a fault of the chat model's server, it is left. scripts/up.sh runs this once a minute, with Podman; Docker goes on trying.
# One that was stopped stays stopped: it ended with 0, or by a signal that `podman stop` sends (143, or 137 unless memory ran out).
set -eu
. "$(dirname "$0")/lib.sh"
"$ENGINE" ps -a --filter "label=com.docker.compose.project=$PROJECT" --filter status=exited --format '{{.Names}}' | while read -r name; do
  case $("$ENGINE" inspect "$name" --format '{{.State.ExitCode}} {{.State.OOMKilled}} {{.HostConfig.RestartPolicy.Name}}') in
    '0 '* | '143 '* | '137 false '*) ;;
    *' unless-stopped') if "$ENGINE" start "$name" >/dev/null </dev/null; then echo "$name had crashed and runs again"; else echo "$name crashed and does not start" >&2; fi ;;
  esac
done
