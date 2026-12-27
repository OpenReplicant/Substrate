#!/bin/sh
# The graphics card, when the chat model leaves it while nobody uses it (LOCAL_LLM_IDLE_MIN, S-393).
#
#   scripts/gpu.sh          # who has it
#   scripts/gpu.sh free     # the model stops now; the next question starts it again
#   scripts/gpu.sh take     # it stops and stays off, until
#   scripts/gpu.sh give     # you give the card back
set -eu
. "$(dirname "$0")/lib.sh"
door() { compose exec -T morphogen wget -q -O - "$@" 2>/dev/null; }
at=http://127.0.0.1:4320/resources
case ${1:-} in
  "") ;;
  free) door --post-data '{}' "$at/gpu/release" >/dev/null || no=1 ;;
  take) door --post-data '{"by": "you"}' "$at/gpu/mine" >/dev/null || no=1 ;;
  give) door --post-data '{"by": "you"}' "$at/gpu/open" >/dev/null || no=1 ;;
  *) sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
[ -z "${no:-}" ] && all=$(door "$at") && [ -n "$all" ] && [ "$all" != '{}' ] || {
  echo "$0: nobody shares the card out: LOCAL_LLM_IDLE_MIN is empty, or Morphogen does not run (docs/using.md, \"The graphics card\")" >&2; exit 1; }
printf '%s\n' "$all" | jq -r '.gpu
  | if .held != [] then "you have the card, since \(.held[0].since); no model starts until scripts/gpu.sh give"
    else ([.services[] | select(.status != "off")] as $on
      | if $on == [] then "the card is free; the next question starts a model" else $on[] | "\(.name) has the card" + (if .status != "up" then " (\(.status))" elif .users > 0 then " and is answering" else "" end) end),
      (.services[] | select(.status == "off" and .error) | "\(.name), the last time: \(.error)") end'
