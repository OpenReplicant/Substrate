#!/usr/bin/env bash
# Write to the assistant (S-321), from a terminal. scripts/up.sh starts it. It is the same conversation as on its page.
#
#   scripts/assistant.sh                 the conversation
#   scripts/assistant.sh "a question"    one message, one answer
#
# In the conversation, Ctrl-C stops the answer, and a line that starts with / is a command:
#
#   /good, /bad     how the last answer came out, with a note after it if you like
#   /new            forget the conversation, start another (the ledger keeps everything)
#   /quit
set -uo pipefail
shopt -s lastpipe   # so that `post`, at the end of a pipe, can leave its answer
. "$(dirname "$0")/lib.sh"
case "${1:-}" in -h|--help) sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "$0"; exit ;; esac

url="http://127.0.0.1:$(setting ASSISTANT_PORT 8092)/api"
login=$(printf 'owner:%s' "$(env_value DESKTOP_PASSWORD)" | base64 -w0)
[ "$login" != "$(printf owner: | base64)" ] || { echo "DESKTOP_PASSWORD is empty; run scripts/settings.sh" >&2; exit 1; }
cognee=$(setting COGNEE_HOME "$HOME/.local/share/substrate/cognee")
ledger=$(setting ASSISTANT_HOME "$(dirname "$cognee")/assistant")/assistant.jsonl

# PATH, the JSON on stdin; the answer is left in $answer. Messages and the sign-in go through pipes, never as arguments.
# No time limit: the recipe's own caps end a message.
post() {
  local status
  answer=$(curl -s -w '\n%{http_code}' -H 'content-type: application/json' --data-binary @- \
    -K <(printf 'header = "authorization: Basic %s"\n' "$login") "$url$1")
  status=${answer##*$'\n'} answer=${answer%$'\n'*}
  case $status in
    200) return 0 ;;
    ''|000) [ -n "${stopped:-}" ] || echo "the assistant does not answer at $url; scripts/up.sh starts it" >&2 ;;
    *) jq -er .message <<<"$answer" >&2 2>/dev/null || echo "HTTP $status" >&2 ;;
  esac
  return 1
}

ask() { printf %s "$1" | jq -Rsc '{text: ., wait: true}' | post /say; }

took() {   # what an answer took, in one line
  jq -r '"[\(.took.model // "no model"); \((.took.ms // 0) / 1000 | round) s]"' <<<"$answer"
}

if [ $# -gt 0 ]; then
  ask "$*" || exit 1
  took >&2
  jq -er '.reply // empty' <<<"$answer" || { jq -r '"(no answer: \(.why // .state))"' <<<"$answer"; exit 1; }
  exit 0
fi

# the assistant's steps as its ledger gets them, which is only read
steps='fromjson? | .entry | select(.step == "tool") |
  "  \(.tool): \([.arguments // {} | .[] | tostring] | join(", ") | gsub("\n"; " ") | .[:100])\(if .ok then "" else "  (failed)" end)"'

last=""
echo "Write to the assistant. /good, /bad, /new, /quit; --help says more."
[ ! -t 0 ] || bind 'set enable-bracketed-paste off' 2>/dev/null   # so a pasted message comes as its lines, below
while echo && IFS= read -rep '> ' text; do
  while [ -t 0 ] && IFS= read -rt 0.05 more; do text+=$'\n'$more; done   # what was pasted with the line
  [ -n "${text//[[:space:]]/}" ] || continue
  history -s -- "$text"
  word=${text%%[[:space:]]*} rest=${text#"$word"} rest=${rest# }
  case $word in
    /quit|/exit) exit ;;
    /new) printf '{}' | post /new && { last=""; echo "a new conversation"; }; continue ;;
    /good|/bad)
      if [ -z "$last" ]; then echo "there is no answer yet"
      elif { printf %s "$rest" | jq -Rs .; printf %s "$last"; } | jq -cs --arg w "$word" \
          '{id: .[1], good: ($w == "/good"), note: .[0]}' | post /rate; then echo "noted"; fi
      continue ;;
    /*) if [[ $word != /*/* ]]; then echo "/good, /bad, /new or /quit"; continue; fi ;;
  esac

  trap 'stopped=1' INT; stopped=""
  tail -n0 -s0.2 -F "$ledger" 2>/dev/null > >(exec jq -rR --unbuffered "$steps") & watcher=$!
  ask "$text"; ok=$?
  sleep 0.3; kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
  trap - INT
  if [ -n "$stopped" ]; then
    echo; printf '{}' | post /interrupt && echo "stopped"; continue
  fi
  [ "$ok" = 0 ] || continue
  last=$(jq -c .id <<<"$answer")
  jq -r '"\n\(.reply // "no answer: \(.why // .state)")"' <<<"$answer"
  took
done
echo
