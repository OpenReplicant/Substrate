#!/usr/bin/env bash
# Write to the assistant (S-321), from a terminal. scripts/up.sh starts it.
#
#   scripts/assistant.sh                 a conversation
#   scripts/assistant.sh "a question"    one message, one answer
#
# In a conversation, a line that starts with / is about the last answer:
#
#   /class NAME     the class of task it should have been (/class alone lists them); the routing learns it
#   /good, /bad     how it came out, with a note after it if you like
#   /new            forget the conversation, start another (the ledgers keep everything)
#   /quit
#
# The conversation lives in this program and its end goes with each message; what the assistant did is in its two ledgers,
# in ASSISTANT_HOME.
set -uo pipefail
shopt -s lastpipe   # so that `post`, at the end of a pipe, can leave its answer
. "$(dirname "$0")/lib.sh"
case "${1:-}" in -h|--help) sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "$0"; exit ;; esac

url="http://127.0.0.1:$(setting ASSISTANT_PORT 8092)"
token=$(env_value ASSISTANT_TOKEN)
[ -n "$token" ] || { echo "ASSISTANT_TOKEN is empty; run scripts/settings.sh" >&2; exit 1; }
cognee=$(setting COGNEE_HOME "$HOME/.local/share/substrate/cognee")
ledger=$(setting ASSISTANT_HOME "$(dirname "$cognee")/assistant")/assistant.jsonl

# PATH, the JSON on stdin; the answer is left in $answer. Messages and the token go through pipes, never as arguments.
# No time limit: the recipe's own caps end a message.
post() {
  local status
  answer=$(curl -s -w '\n%{http_code}' -H 'content-type: application/json' --data-binary @- \
    -K <(printf 'header = "authorization: Bearer %s"\n' "$token") "$url$1")
  status=${answer##*$'\n'} answer=${answer%$'\n'*}
  case $status in
    200) return 0 ;;
    ''|000) echo "the assistant does not answer at $url; scripts/up.sh starts it" >&2 ;;
    *) jq -er .error <<<"$answer" >&2 2>/dev/null || echo "HTTP $status" >&2 ;;
  esac
  return 1
}

ask() {   # TEXT, EARLIER (a JSON list)
  { jq -Rs . < <(printf %s "$1"); printf %s "$2"; } | jq -cs '{text: .[0], earlier: .[1]}' | post /messages
}

took() {   # what a message took, in one line
  jq -r '"[\(.class) by \(if .chosen_by == "default" then "the default" else .chosen_by end); \(.model // "no model"); " +
    "\(.ms / 1000 | round) s; \(if .cost == null then "no price" else "$\(.cost * 10000 | round / 10000)" end)]"' <<<"$answer"
}

if [ $# -gt 0 ]; then
  ask "$*" '[]' || exit 1
  took >&2
  jq -er '.reply // empty' <<<"$answer" || { jq -r '"(no answer: \(.reason))"' <<<"$answer"; exit 1; }
  exit 0
fi

# the assistant's steps as its ledger gets them, which is only read
steps='fromjson? | .entry | select(.step == "tool") |
  "  \(.tool): \([.arguments // {} | .[] | tostring] | join(", ") | gsub("\n"; " ") | .[:100])\(if .ok then "" else "  (failed)" end)"'

last="" earlier='[]'
echo "Write to the assistant. /class, /good, /bad, /new, /quit; --help says more."
[ ! -t 0 ] || bind 'set enable-bracketed-paste off' 2>/dev/null   # so a pasted message comes as its lines, below
while echo && IFS= read -rep '> ' text; do
  while [ -t 0 ] && IFS= read -rt 0.05 more; do text+=$'\n'$more; done   # what was pasted with the line
  [ -n "${text//[[:space:]]/}" ] || continue
  history -s -- "$text"
  word=${text%%[[:space:]]*} rest=${text#"$word"} rest=${rest# }
  case $word in
    /quit|/exit) exit ;;
    /new) last="" earlier='[]'; echo "a new conversation"; continue ;;
    /class)
      if [ -z "$rest" ]; then jq -r '"classes: \(.classes | keys | join(", "))"' "$ROOT/deploy/recipes.json"
      elif [ -z "$last" ]; then echo "there is no answer yet"
      elif ! jq -e --arg c "$rest" '.classes | has($c)' "$ROOT/deploy/recipes.json" >/dev/null; then echo "no class '$rest'; /class lists them"
      elif jq -c --arg c "$rest" '{triage, class: $c}' <<<"$last" | post /corrections; then echo "noted: that was $rest"; fi
      continue ;;
    /good|/bad)
      if [ -z "$last" ]; then echo "there is no answer yet"
      elif { printf %s "$rest" | jq -Rs .; printf %s "$last"; } | jq -cs --arg w "$word" \
          '{message: .[1].message, good: ($w == "/good")} + if .[0] == "" then {} else {note: .[0]} end' | post /results; then echo "noted"; fi
      continue ;;
    /*) if [[ $word != /*/* ]]; then echo "/class NAME, /good, /bad, /new or /quit"; continue; fi ;;
  esac

  trap 'stopped=1' INT; stopped=""
  tail -n0 -s0.2 -F "$ledger" 2>/dev/null > >(exec jq -rR --unbuffered "$steps") & watcher=$!
  ask "$text" "$earlier"; ok=$?
  sleep 0.3; kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
  trap - INT
  if [ -n "$stopped" ]; then
    echo; echo "no longer waiting; the assistant finishes that message by itself, and takes the next one after it"; continue
  fi
  [ "$ok" = 0 ] || continue
  last=$answer
  jq -r '"\n\(.reply // "no answer: \(.reason)")"' <<<"$answer"
  took
  # the last 6 exchanges go with the next message; Morphogen cuts to its own limits
  earlier=$({ printf %s "$text" | jq -Rs .; printf %s "$answer"; printf %s "$earlier"; } |
    jq -cs '.[2] + (if .[1].reply then [{text: .[0], reply: .[1].reply}] else [] end) | .[-6:]')
done
echo
