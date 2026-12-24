#!/bin/sh
# How long a look-up takes in use, before and since a change that was merged: `morphogen maintain` asks this once a day (`live` in
# morphogen.local.yaml) and says from it whether the change helped. It only reads: the assistant's ledger, and since when it runs as it is
# (.state/started.jsonl, which scripts/up.sh writes).
#
#   scripts/live.sh QUESTION COMMIT DAYS     # COMMIT is the merge; `before` is the DAYS days before it ran here
#
# It prints the logarithm (base 2) of each look-up's seconds, as the reader's trial does (questions/trials/look-up.sh), and nothing of what was asked.
set -eu
. "$(dirname "$0")/lib.sh"
name=${1:?usage: scripts/live.sh QUESTION COMMIT DAYS} commit=${2:?} days=${3:?}
jq -Rn --arg n "$name" '$n | test("^[a-z0-9._-]+$")' | grep -q true || { echo "$0: not a question's name: $name" >&2; exit 2; }
# only what the reader's trial measures can be measured here
of=$(sed -n 's/^  of: *//p' "$ROOT/questions/$name.yaml" 2>/dev/null || true)
case "$of" in '' | *assistant-reader | *look-up) ;; *) echo "$0: only look-ups are measured in use, not $of" >&2; exit 1 ;; esac

since=
while IFS=$(printf '\t') read -r at ran clean; do
  # the first start with this commit in it, from which on it is what runs
  if [ "$clean" = true ] && git -C "$ROOT" merge-base --is-ancestor "$commit" "$ran" 2>/dev/null; then since=${since:-$at}; else since=; fi
done <<EOF
$(jq -r '[.at, .commit, .as_committed] | @tsv' "$ROOT/.state/started.jsonl" 2>/dev/null)
EOF
[ -n "$since" ] || { echo '{"live": false}'; exit 0; }

data=$(realpath -m "$(setting ASSISTANT_HOME "$(dirname "$(realpath -m "$(setting COGNEE_HOME "$HOME/.local/share/substrate/cognee")")")/assistant")")
[ -f "$data/assistant.jsonl" ] || { echo "$0: no ledger in $data" >&2; exit 1; }
# one that was stopped, or broke off, says nothing about how long a look-up takes
jq -cn --arg since "$since" --argjson days "$days" '($since | fromdate) as $s
  | reduce (inputs | {seq, t: (.at | sub("\\.[0-9]+Z$"; "Z") | fromdate), e: .entry}) as $x ({runs: {}, before: {cases: {}}, after: {cases: {}}};
      if $x.e.kind == "run" and $x.e.agent == "reader" then .runs["\($x.seq)"] = $x.t
      elif $x.e.kind == "run_end" and .runs["\($x.e.run)"] and ($x.e.reason | . == "done" or startswith("out of")) and $x.e.ms > 0 then
        .runs["\($x.e.run)"] as $t | ($x.e.ms / 1000 | log2) as $v
        | if $t >= $s then .after.cases["\($x.e.run)"] = $v elif $t >= $s - $days * 86400 then .before.cases["\($x.e.run)"] = $v else . end
      else . end)
  | {since: $since, before, after}' "$data/assistant.jsonl"
