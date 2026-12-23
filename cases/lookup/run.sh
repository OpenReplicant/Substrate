#!/bin/sh
# Ask an assistant the look-up questions, one conversation each, and keep its answers. It is a copy made for this: the
# deploy/ folder of TREE, a frozen copy of the files it reads, a ledger of its own. Its memory is empty, so nothing is
# taken from the real memory or put in it, and it has no coder. The model server is the stack's, which has to be up and
# answers one request at a time: Pete's assistant waits while this runs.
#
#   cases/lookup/run.sh TREE CORPUS CASES OUT     # CASES: a JSON array with id and question; OUT: JSON lines, added to
#
# A question already in OUT is not asked again, so a run that was stopped goes on. LOOKUP_LIMIT: seconds for one (300).
set -eu
tree=$(realpath "$1") corpus=$(realpath "$2") cases=$(realpath "$3") out=$(realpath -m "$4")
here=$(realpath "$(dirname "$0")")
export SUBSTRATE_ENV_FILE="${SUBSTRATE_ENV_FILE:-$here/../../.env}"   # lib.sh looks beside the folder of what runs it
. "$here/../../scripts/lib.sh"
name="lookup-$$" home=$(mktemp -d)
trap '"$ENGINE" rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$home"' EXIT
trap 'exit 130' INT TERM
image=${LOOKUP_IMAGE:-$("$ENGINE" inspect substrate-morphogen-1 --format '{{.ImageName}}')}

# the keys go by name, so no value is on a command line; the password is this run's own
CASCODE_GATEWAY_KEY=$(env_value CASCODE_GATEWAY_KEY) ASSISTANT_PRIVATE_KEY=$(env_value ASSISTANT_PRIVATE_KEY)
DESKTOP_PASSWORD=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
export CASCODE_GATEWAY_KEY ASSISTANT_PRIVATE_KEY DESKTOP_PASSWORD
"$ENGINE" run -d --name "$name" --userns=keep-id --read-only --tmpfs /tmp --cap-drop ALL --network substrate_default \
  --add-host cognee:127.0.0.1 -p 127.0.0.1::8097 -v "$home:/home/assistant" \
  -v "$tree/deploy:/substrate/deploy:ro" -v "$corpus:/workspace:ro" -v "$here/empty-memory.sh:/empty-memory.sh:ro" \
  -e HOME=/tmp -e MORPHOGEN_CONFIG=/substrate/deploy/assistant/assistant.exs -e ASSISTANT_HOME=/home/assistant \
  -e CASCODE_GATEWAY_KEY -e ASSISTANT_PRIVATE_KEY -e DESKTOP_PASSWORD "$image" >/dev/null
url="http://$("$ENGINE" port "$name" 8097)"
i=0; until curl -sf -o /dev/null "$url/health"; do
  i=$((i + 1)); [ "$i" -lt 60 ] || { "$ENGINE" logs --tail 20 "$name" >&2; exit 1; }; sleep 1
done
"$ENGINE" exec -d "$name" nc -lk -p 8096 -e sh /empty-memory.sh >/dev/null
login=$(printf 'owner:%s' "$DESKTOP_PASSWORD" | base64 -w0)
post() { printf 'header = "authorization: Basic %s"\n' "$login" > "$home/.login"
  curl -s -m "${LOOKUP_LIMIT:-300}" -K "$home/.login" -H 'content-type: application/json' --data-binary @- "$url/api$1"; }

touch "$out"
jq -c '.[] | {id, question}' "$cases" > "$home/.cases"
while IFS= read -r case; do
  id=$(printf %s "$case" | jq -r .id)
  jq -e --arg id "$id" 'select(.id == $id)' "$out" >/dev/null && continue
  echo '{}' | post /new >/dev/null
  began=$(date +%s%3N)
  turn=$(printf %s "$case" | jq -c '{text: .question, wait: true}' | post /say) || turn=
  ms=$(($(date +%s%3N) - began))
  [ -n "$turn" ] || { echo '{}' | post /interrupt >/dev/null; turn='{"state":"timeout"}'; }
  printf %s "$turn" | jq -c --arg id "$id" --argjson ms "$ms" \
    '{id: $id, ms: $ms, state, reply: (.reply // ""), steps: ((.steps // []) | map({kind, name, ms, state}))}' >> "$out"
done < "$home/.cases"
