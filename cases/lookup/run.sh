#!/bin/sh
# Ask an assistant the look-up questions, one conversation each, and keep its answers. It is a copy made for this: the
# deploy/ folder of TREE, a frozen copy of the files it reads, a ledger of its own. Its memory is empty, so nothing is
# taken from the real memory or put in it, and it has no coder. The model server is the stack's, which has to be up and
# answers one request at a time: your assistant waits while this runs.
#
#   cases/lookup/run.sh TREE CORPUS CASES OUT     # CASES: a JSON array with id and question; OUT: JSON lines, added to
#
# A question already in OUT is not asked again, so a run that was stopped goes on. LOOKUP_LIMIT: seconds for one (300).
# LOOKUP_AGAIN: seconds to wait before one that failed is asked once more (60).
#
# LOOKUP_ROOT: where there are no containers (trials/kaggle), a folder with the unpacked image, whose /etc/hosts says where the model server is;
# it runs in there, as root. LOOKUP_METRICS: the model server's /metrics; then each answer also says how many tokens were read and written for it.
#
# LOOKUP_NETWORK: the containers' network that the gateway is on (substrate_default); another one to try this with a stand-in for the gateway.
set -eu
tree=$(realpath "$1") corpus=$(realpath "$2") cases=$(realpath "$3") out=$(realpath -m "$4")
here=$(realpath "$(dirname "$0")")
name="lookup-$$" home=$(mktemp -d)
trap 'stop; rm -rf "$home"' EXIT
trap 'exit 130' INT TERM

in_containers() {
export SUBSTRATE_ENV_FILE="${SUBSTRATE_ENV_FILE:-$here/../../.env}"   # lib.sh looks beside the folder of what runs it
. "$here/../../scripts/lib.sh"
stop() { "$ENGINE" rm -f "$name" >/dev/null 2>&1 || true; }
image=${LOOKUP_IMAGE:-$("$ENGINE" inspect substrate-morphogen-1 --format '{{.ImageName}}')}

# the keys go by name, so no value is on a command line; the password is this run's own
CASCODE_GATEWAY_KEY=$(env_value CASCODE_GATEWAY_KEY) ASSISTANT_PRIVATE_KEY=$(env_value ASSISTANT_PRIVATE_KEY)
PERSON=$(env_value PERSON) PERSON_ABOUT=$(env_value PERSON_ABOUT)
export CASCODE_GATEWAY_KEY ASSISTANT_PRIVATE_KEY DESKTOP_PASSWORD PERSON PERSON_ABOUT
"$ENGINE" run -d --name "$name" --userns=keep-id --read-only --tmpfs /tmp --cap-drop ALL --network "${LOOKUP_NETWORK:-substrate_default}" \
  --add-host graph:127.0.0.1 -p 127.0.0.1::8097 -v "$home:/home/assistant" \
  -v "$tree/deploy:/substrate/deploy:ro" -v "$corpus:/workspace:ro" -v "$here/empty-memory.sh:/empty-memory.sh:ro" \
  -e HOME=/tmp -e MORPHOGEN_CONFIG=/substrate/deploy/assistant/assistant.exs -e ASSISTANT_HOME=/home/assistant \
  -e CASCODE_GATEWAY_KEY -e ASSISTANT_PRIVATE_KEY -e DESKTOP_PASSWORD -e GRAPH_ASSISTANT_KEY=none \
  -e PERSON -e PERSON_ABOUT "$image" >/dev/null
url="http://$("$ENGINE" port "$name" 8097)"
"$ENGINE" exec -d "$name" nc -lk -p 8120 -e sh /empty-memory.sh >/dev/null
logs() { "$ENGINE" logs --tail 20 "$name"; }
}

# the model server there asks for no key, so what is sent as one is a word
in_a_folder() {
root=$(realpath "$LOOKUP_ROOT") pids=
stop() { for p in $pids; do kill "$p" 2>/dev/null && wait "$p" 2>/dev/null || true; done; rm -rf "$root/substrate" "$root/workspace" "$root/home/assistant"; }
stop; mkdir -p "$root/substrate" "$root/workspace" "$root/home/assistant" "$root/tmp"
cp -r "$tree/deploy" "$root/substrate/"; cp -r "$corpus/." "$root/workspace/"; cp "$here/empty-memory.sh" "$root/"
chroot "$root" /bin/sh -c 'exec nc -lk -p 8120 -e sh /empty-memory.sh' & pids=$!
env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 RELEASE_DISTRIBUTION=none RELEASE_TMP=/tmp HOME=/tmp \
  MORPHOGEN_CONFIG=/substrate/deploy/assistant/assistant.exs ASSISTANT_HOME=/home/assistant CASCODE_GATEWAY_KEY=none ASSISTANT_PRIVATE_KEY=none GRAPH_ASSISTANT_KEY=none \
  DESKTOP_PASSWORD="$DESKTOP_PASSWORD" PERSON="${PERSON:-}" PERSON_ABOUT="${PERSON_ABOUT:-}" chroot "$root" /bin/sh -c 'exec /morphogen/bin/morphogen start' > "$home/log" 2>&1 & pids="$pids $!"
url=http://127.0.0.1:8097
logs() { tail -n 20 "$home/log"; }
}

DESKTOP_PASSWORD=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
stop() { :; }
if [ -n "${LOOKUP_ROOT:-}" ]; then in_a_folder; else in_containers; fi
i=0; until curl -sf -o /dev/null "$url/health"; do
  i=$((i + 1)); [ "$i" -lt 60 ] || { logs >&2; exit 1; }; sleep 1
done
login=$(printf 'owner:%s' "$DESKTOP_PASSWORD" | base64 -w0)
post() { printf 'header = "authorization: Basic %s"\n' "$login" > "$home/.login"
  curl -s -m "${LOOKUP_LIMIT:-300}" -K "$home/.login" -H 'content-type: application/json' --data-binary @- "$url/api$1"; }

# tokens read (not those it still had) and written until now, as "R W"
tokens() { [ -z "${LOOKUP_METRICS:-}" ] || curl -sf "$LOOKUP_METRICS" |
  awk '$1 == "llamacpp:prompt_tokens_total" { r = $2 } $1 == "llamacpp:tokens_predicted_total" { w = $2 } END { printf "%d %d", r, w }'; }

ask() {
  echo '{}' | post /new >/dev/null
  before=$(tokens) began=$(date +%s%3N)
  turn=$(printf %s "$case" | jq -c '{text: .question, wait: true}' | post /say) || turn=
  ms=$(($(date +%s%3N) - began))
}
failed() { printf %s "$turn" | jq -e '.state == "failed"' >/dev/null 2>&1; }

touch "$out"
jq -c '.[] | {id, question}' "$cases" > "$home/.cases"
while IFS= read -r case; do
  id=$(printf %s "$case" | jq -r .id)
  jq -e --arg id "$id" 'select(.id == $id)' "$out" >/dev/null && continue
  ask
  # no answer for want of a model is not a wrong answer: it is asked once more, when the server had time to come back, and then the run ends
  if failed; then
    sleep "${LOOKUP_AGAIN:-60}"; ask
    ! failed || { echo "$0: $id failed twice: does the model server answer?" >&2; exit 1; }
  fi
  [ -n "$turn" ] || { echo '{}' | post /interrupt >/dev/null; turn='{"state":"timeout"}'; }
  printf %s "$turn" | jq -c --arg id "$id" --argjson ms "$ms" --arg tokens "$before $(tokens)" \
    '{id: $id, ms: $ms, state, reply: (.reply // ""), steps: ((.steps // []) | map({kind, name, ms, state}))}
     + ($tokens | [scan("[0-9]+") | tonumber] | if length == 4 then {read: (.[2] - .[0]), written: (.[3] - .[1])} else {} end)' >> "$out"
done < "$home/.cases"
