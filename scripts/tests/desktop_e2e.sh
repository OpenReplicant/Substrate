#!/bin/sh
# The desktop's browser end-to-end check (D6). NOT part of scripts/test.sh: it starts containers (Caddy, a browser).
#
#   scripts/tests/desktop_e2e.sh                  # the desktop over a scratch ROOT, with the fixture server and the agent's stub
#   E2E_SHOTS=shots scripts/tests/desktop_e2e.sh  # also save screenshots (home, one view, two views, 1000px wide) into shots/
#
# Runs scripts/desktop.sh over a scratch ROOT (it returns once the page answers), runs desktop_e2e.py in the Playwright image on the host's
# network (no pull: an image must already be local, E2E_IMAGE), prints one line per check, stops everything it started.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../lib.sh"
# Playwright's Python library and its browsers: the first local image that has both (nothing is pulled)
image=${E2E_IMAGE:-localhost/substrate-trial-browser:1.64.1}
"$ENGINE" image exists "$image" || { echo "desktop_e2e: image $image is not local (E2E_IMAGE names another that has Playwright's Python library and browsers); not pulling" >&2; exit 2; }
scratch=${E2E_ROOT:-}   # a scratch folder (default: a new temporary one, removed at the end)
[ -n "$scratch" ] || { scratch=$(mktemp -d "${TMPDIR:-/tmp}/substrate-desktop-e2e.XXXXXX"); rmscratch=1; }
out="$scratch/desktop.out"; mkdir -p "$scratch"
DESKTOP_FIXTURE=1 DESKTOP_AGENT=${DESKTOP_AGENT-stub} sh "$ROOT/scripts/desktop.sh" "$scratch/root" >"$out" 2>&1 ||
  { echo "desktop_e2e: desktop.sh failed:" >&2; cat "$out" >&2; exit 1; }
# the desktop's services stay for the next start.sh; the scratch root goes
stop() { trap - EXIT INT TERM; compose --profile desktop-fixture rm -sf desktop-fixture >/dev/null 2>&1 || true; [ -z "${rmscratch:-}" ] || rm -rf "$scratch"; }
trap stop EXIT INT TERM
url=$(sed -n 's/^The desktop: \(http:[^ ]*\)\/ .*/\1/p' "$out")
echo "desktop at $url"
if [ -n "${E2E_SHOTS:-}" ]; then   # a folder for screenshots of the home screen, one view, two views and a 1000px-wide window
  mkdir -p "$E2E_SHOTS"
  "$ENGINE" run --rm --network host --ipc host --entrypoint python3 -v "$here/desktop_e2e.py:/e2e.py:ro" -v "$(cd "$E2E_SHOTS" && pwd):/shots" "$image" /e2e.py "$url" /shots
else
  "$ENGINE" run --rm --network host --ipc host --entrypoint python3 -v "$here/desktop_e2e.py:/e2e.py:ro" "$image" /e2e.py "$url"
fi
