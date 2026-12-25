#!/bin/sh
# Score answers against their key: a case is right when it was answered within LOOKUP_SLOW seconds (60), every `must`
# matches and no `must_not` does. Prints one JSON object: totals, and each case as Morphogen's judge takes it (`per_case`).
#
#   cases/lookup/score.sh KEY ANSWERS
set -eu
# A pattern of the form "X, and nowhere N", written \A(?:(?!N)[\s\S])*?X(?:(?!N)[\s\S])*\z, is asked as those two: as one it goes back and forth
# so often on a long reply that jq gives up ("retry-limit-in-match"), and with it the whole score (S-353).
# For the same reason a bounded gap, [\s\S]{0,100}, is asked as the shortest one, {0,100}?: jq's library gives up on some texts of 445 characters
# with the longest, and whether there is a match is the same with both (S-366).
jq -n --slurpfile key "$1" --slurpfile got "$2" --argjson slow "${LOOKUP_SLOW:-60}" '
  def has($r): . as $reply
    | ($r | gsub("\\[\\\\s\\\\S\\]\\{(?<a>[0-9]+),(?<b>[0-9]+)\\}(?!\\?)"; "[\\s\\S]{\(.a),\(.b)}?")) as $r
    | ($r | capture("^\\\\A\\(\\?:\\(\\?!(?<n>.*)\\)\\[\\\\s\\\\S\\]\\)\\*\\?(?<x>.*)\\(\\?:\\(\\?!(?<m>.*)\\)\\[\\\\s\\\\S\\]\\)\\*\\\\z$") // null) as $p
    | if $p and $p.n == $p.m then ($reply | test($p.x; "i")) and ($reply | test($p.n; "i") | not) else test($r; "i") end;
  ($got | map({(.id): .}) | add // {}) as $got
  | [ $key[0][] | . as $k | ($got[$k.id] // {state: "missing", reply: "", ms: null}) as $a
      | (($a.state == "answered") and all($k.must[]; . as $r | $a.reply | has($r))
          and all($k.must_not[]; . as $r | $a.reply | has($r) | not)) as $right
      | {id: $k.id, group: $k.group, kind: $k.kind, ms: $a.ms, right: $right,
         in_time: (($a.ms // 1e12) <= $slow * 1000)} ] as $all
  | def median: sort | if length == 0 then null else (.[(length - 1) / 2 | floor] + .[length / 2 | floor]) / 2 end;
  { cases: ($all | length), right: ($all | map(select(.right)) | length),
    right_in_time: ($all | map(select(.right and .in_time)) | length),
    median_ms: ($all | map(.ms | values) | median),
    by_kind: ($all | group_by(.kind) | map({(.[0].kind): "\(map(select(.right)) | length)/\(length)"}) | add),
    per_case: ($all | map({(.id): {group, right: (if .right then 1 else 0 end),
      right_in_time: (if .right and .in_time then 1 else 0 end), ms}}) | add) }'
