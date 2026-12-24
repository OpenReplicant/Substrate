#!/bin/sh
# A trial of the assistant's look-ups (cases/lookup/run.sh): asks a copy of it the practice questions once, and prints for each the logarithm (base 2)
# of its seconds, and whether the answer was right. For Morphogen's `questions run`. The model server is the stack's, so the assistant is slow meanwhile.
#
#   questions/trials/look-up.sh now|short-report|no-thinking
#   questions/trials/look-up.sh short-results|step-budget      # of the first question; they stop, since the reader has five calls now (S-353)
#
# On another machine (LOOKUP_METRICS) the seconds are those it would take on Pete's, from the tokens: what 881 calls took there from 2026-12-21 to
# 2026-12-23. A call 0.39 s, and a second for each 205 tokens read and each 29 written (LOOKUP_SPEED="0.39 205 29").
#
# LOOKUP_HOME: where the questions, their key and the frozen files are, outside the repository. LOOKUP_ONLY: so many of the questions, to try this script.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
data=${LOOKUP_HOME:-$HOME/.local/share/substrate-judge/assistant-lookup}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; trap 'exit 130' INT TERM
cp -r "$here/deploy" "$tmp/deploy"
exs=$tmp/deploy/assistant/assistant.exs reader=$tmp/deploy/assistant/reader.md

# the reader's step limit is the one line `steps: 10,`; if that is no longer so, stop rather than measure what runs now twice
once() { [ "$(grep -c '^ *steps: 10,$' "$exs")" = 1 ] || { echo "$0: assistant.exs has changed; see what the reader's steps are now" >&2; exit 1; }; }
case ${1:-} in
  now) ;;
  short-results) once; sed -i 's/^\( *\)steps: 10,$/\1steps: 10,\n\1result_chars: 4000,/' "$exs" ;;      # 8000 when nothing is said
  step-budget) once; sed -i 's/^\( *\)steps: 10,$/\1steps: 6,/' "$exs"
    printf '\nYou have five calls, the search included, and then you report what you have. So make each one count: put all the words you have into the first search, and read only the place that decides it.\n' >> "$reader" ;;
  short-report) old='in a few lines: the answer, and the file or memory it is from, without copying the file out.'
    [ "$(grep -cF "$old" "$reader")" = 1 ] || { echo "$0: reader.md has changed" >&2; exit 1; }
    sed -i "s/$old/in one or two short sentences: the answer, and the file or memory it is from, and nothing else. The assistant words it for Pete./" "$reader" ;;
  no-thinking) [ "$(grep -c '^brief_thinking = %{"reasoning_effort" => "low"}$' "$exs")" = 1 ] || { echo "$0: assistant.exs has changed" >&2; exit 1; }
    sed -i 's/^\(brief_thinking = .*\)"low"}$/\1"none"}/' "$exs" ;;
  *) echo "usage: $0 now|short-report|no-thinking|short-results|step-budget" >&2; exit 2 ;;
esac

jq --argjson n "${LOOKUP_ONLY:-1000}" '.[:$n]' "$data/practice/cases.json" > "$tmp/cases.json"
sh "$here/cases/lookup/run.sh" "$tmp" "$data/corpus" "$tmp/cases.json" "$tmp/answers.jsonl" >&2
[ -z "${LOOKUP_KEEP:-}" ] || { mkdir -p "$LOOKUP_KEEP"; cp "$tmp/answers.jsonl" "$LOOKUP_KEEP/$(date +%Y%m%dT%H%M%S)-$1.jsonl"; }
sh "$here/cases/lookup/score.sh" "$tmp/cases.json" "$tmp/answers.jsonl" > "$tmp/score.json"   # a file, since a pipe would hide that it failed
jq -c --slurpfile got "$tmp/answers.jsonl" --arg speed "${LOOKUP_SPEED:-0.39 205 29}" '($speed | split(" ") | map(tonumber)) as [$call, $read, $write]
    | ($got | map({(.id): (if .read then ([.steps[] | select(.kind == "model")] | length) * $call + .read / $read + .written / $write else .ms / 1000 end)})
        | add) as $s
    | {cases: (.per_case | with_entries(.value = ([$s[.key] // 300, 300] | min | log2))), keeps: (.per_case | map_values(.right))}' "$tmp/score.json"
