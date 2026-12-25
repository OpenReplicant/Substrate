#!/bin/sh
# A stand-in for a model server, for scripts/tests/install.sh: it answers GET /v1/models and POST /v1/chat/completions as
# OpenAI's API does, with one fixed sentence, whole or as a stream. No model. One request on stdin, one answer on stdout
# (socat runs one for each connection). What was asked is added to $STAND_IN_ASKED. Needs jq.
cr=$(printf '\r')
read -r method path _ || exit 0
length=0
while IFS= read -r line; do
  line=${line%"$cr"}
  [ -n "$line" ] || break
  case $line in
    [Cc]ontent-[Ll]ength:*) length=${line#*:}; length=${length# } ;;
    [Ee]xpect:*100-continue*) printf 'HTTP/1.1 100 Continue\r\n\r\n' ;;
  esac
done
body=$([ "$length" = 0 ] || head -c "$length")
say() { printf 'HTTP/1.1 %s\r\nContent-Type: %s\r\nConnection: close\r\n\r\n' "$1" "$2"; }
reply='The stand-in model answers.'
usage='{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}'
case "$method ${path%%\?*}" in
  'GET /v1/models') say '200 OK' application/json; echo '{"object":"list","data":[{"id":"stand-in","object":"model"}]}' ;;
  'POST /v1/chat/completions')
    [ -z "${STAND_IN_ASKED:-}" ] || printf '%s\n' "$body" >> "$STAND_IN_ASKED"
    one() { jq -cn --arg object "$1" "{id: \"stand-in\", object: \$object, created: 0, model: \"stand-in\"} + $2" --arg reply "$reply" --argjson usage "$usage"; }
    if [ "$(printf %s "$body" | jq -r '.stream // false')" = true ]; then
      say '200 OK' text/event-stream
      printf 'data: %s\n\n' "$(one chat.completion.chunk '{choices: [{index: 0, delta: {role: "assistant", content: $reply}, finish_reason: null}]}')"
      printf 'data: %s\n\n' "$(one chat.completion.chunk '{choices: [{index: 0, delta: {}, finish_reason: "stop"}], usage: $usage}')"
      printf 'data: [DONE]\n\n'
    else
      say '200 OK' application/json
      one chat.completion '{choices: [{index: 0, message: {role: "assistant", content: $reply}, finish_reason: "stop"}], usage: $usage}'
    fi ;;
  *) say '404 Not Found' text/plain; echo 'not here' ;;
esac
