#!/bin/sh
# A trial of the assistant's answers that need a look-up (cases/lookup/run.sh): asks a copy of it the practice questions once, and prints for each the
# logarithm (base 2) of its seconds, and whether it was right. The whole answer counts, from the question to the final word: handing over, the reader's
# calls, its report, and the assistant's own words. For Morphogen's `questions run`. The model server is the stack's, so the assistant is slow meanwhile.
#
#   questions/trials/look-up.sh now|PATCH        # PATCH: a change to deploy/, such as questions/changes/QUESTION/ANSWER.patch
#   questions/trials/look-up.sh short-report     # one that was registered before a change was a patch
#
# On another machine (LOOKUP_METRICS) the seconds are those it would take on this one, from the tokens: what 881 calls took there from 2026-12-21 to
# 2026-12-23. A call 0.39 s, and a second for each 205 tokens read and each 29 written (LOOKUP_SPEED="0.39 205 29").
#
# LOOKUP_FOR=right: the other way round, whether each was right first, and its seconds as what is kept.
#
# LOOKUP_HOME: where the questions, their key and the frozen files are, outside the repository. LOOKUP_ONLY: so many of the questions, to try this script.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
data=${LOOKUP_HOME:-$HOME/.local/share/substrate-judge/assistant-lookup}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT; trap 'exit 130' INT TERM
cp -r "$here/deploy" "$tmp/deploy"
reader=$tmp/deploy/assistant/reader.md

case ${1:-} in
  now) ;;
  short-report) old='in a few lines: the answer, and the file or memory it is from, without copying the file out.'
    [ "$(grep -cF "$old" "$reader")" = 1 ] || { echo "$0: reader.md has changed" >&2; exit 1; }
    sed -i "s/$old/in one or two short sentences: the answer, and the file or memory it is from, and nothing else. The assistant words it for {person}./" "$reader" ;;
  *.patch) patch=$(realpath "$1"); ( cd "$tmp" && GIT_CEILING_DIRECTORIES=$(dirname "$tmp") git apply "$patch" ) ;;
  *) echo "usage: $0 now|PATCH|short-report" >&2; exit 2 ;;
esac

jq --argjson n "${LOOKUP_ONLY:-1000}" '.[:$n]' "$data/practice/cases.json" > "$tmp/cases.json"
sh "$here/cases/lookup/run.sh" "$tmp" "$data/corpus" "$tmp/cases.json" "$tmp/answers.jsonl" >&2
[ -z "${LOOKUP_KEEP:-}" ] || { mkdir -p "$LOOKUP_KEEP"; cp "$tmp/answers.jsonl" "$LOOKUP_KEEP/$(date +%Y%m%dT%H%M%S)-$(basename "$1" .patch).jsonl"; }
sh "$here/cases/lookup/score.sh" "$tmp/cases.json" "$tmp/answers.jsonl" > "$tmp/score.json"   # a file, since a pipe would hide that it failed
jq -c --arg for "${LOOKUP_FOR:-seconds}" --slurpfile got "$tmp/answers.jsonl" --arg speed "${LOOKUP_SPEED:-0.39 205 29}" '($speed | split(" ") | map(tonumber)) as [$call, $read, $write]
    | ($got | map({(.id): (if .read then ([.steps[] | select(.kind == "model")] | length) * $call + .read / $read + .written / $write else .ms / 1000 end)})
        | add) as $s
    | {cases: (.per_case | with_entries(.value = ([$s[.key] // 300, 300] | min | log2))), keeps: (.per_case | map_values(.right))}
    | if $for == "right" then {cases: .keeps, keeps: .cases} else . end' "$tmp/score.json"
