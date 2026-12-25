#!/bin/sh
# How long answers take in use, before and since a change that was merged: `morphogen maintain` asks this once a day (`live` in
# morphogen.local.yaml) and says from it whether the change helped. It only reads: the assistant's ledger, and since when it runs as it is
# (.state/started.jsonl, which scripts/up.sh writes).
#
#   scripts/live.sh QUESTION COMMIT DAYS     # COMMIT is the merge; `before` is the DAYS days before it ran here
#
# It prints the logarithm (base 2) of the seconds of each whole answer, from the message to the final word, as the trials do
# (questions/trials/look-up.sh), and nothing of what was asked. Which answers depends on the part that was changed: for the reader those that it
# worked on; for the hand-over also those that nobody else worked on, since a change there may hand over what needs nobody. That one has to be
# faster in the mean of all, whatever share of them were look-ups, so it takes longer to be sure. Whether an answer was right is not to be seen here,
# but by what the person said of it: for the prompt it prints instead, of each answer that was called Good or Bad, 1 or 0, the last word counting.
set -eu
. "$(dirname "$0")/lib.sh"
name=${1:?usage: scripts/live.sh QUESTION COMMIT DAYS} commit=${2:?} days=${3:?}
jq -Rn --arg n "$name" '$n | test("^[a-z0-9._-]+$")' | grep -q true || { echo "$0: not a question's name: $name" >&2; exit 2; }
# only what the trials measure can be measured here
of=$(sed -n 's/^  of: *//p' "$ROOT/questions/$name.yaml" 2>/dev/null || true)
case "$of" in
  '' | *assistant-reader | *look-up) all=false which='for which the reader was asked' ;;
  *assistant-handover) all=true which='that needed the reader or nobody' ;;
  *assistant-prompt) all=said which= ;;
  *) echo "$0: nothing is measured in use for $of" >&2; exit 1 ;;
esac

since=
while IFS=$(printf '\t') read -r at ran clean; do
  # the first start with this commit in it, from which on it is what runs
  if [ "$clean" = true ] && git -C "$ROOT" merge-base --is-ancestor "$commit" "$ran" 2>/dev/null; then since=${since:-$at}; else since=; fi
done <<EOF
$(jq -r '[.at, .commit, .as_committed] | @tsv' "$ROOT/.state/started.jsonl" 2>/dev/null)
EOF
[ -n "$since" ] || { echo '{"live": false}'; exit 0; }

data=$(realpath -m "$(setting ASSISTANT_HOME "$HOME/.local/share/substrate/assistant")")
[ -f "$data/assistant.jsonl" ] || { echo "$0: no ledger in $data" >&2; exit 1; }
if [ "$all" = said ]; then
  # as old as the answer is, not the word on it
  exec jq -cn --arg since "$since" --argjson days "$days" '($since | fromdate) as $s
    | reduce (inputs | {seq, at, e: .entry}) as $x ({at: {}, before: {cases: {}}, after: {cases: {}}};
        if $x.e.kind == "decision" then .at["\($x.seq)"] = $x.at
        elif $x.e.kind == "outcome" and (.at["\($x.e.decision)"] != null) and ($x.e.outcome.result | . == "good" or . == "bad") then
          (.at["\($x.e.decision)"] | sub("\\.[0-9]+Z$"; "Z") | fromdate) as $t | (if $x.e.outcome.result == "good" then 1 else 0 end) as $v
          | if $t >= $s then .after.cases["\($x.e.decision)"] = $v elif $t >= $s - $days * 86400 then .before.cases["\($x.e.decision)"] = $v else . end
        else . end)
    | {since: $since, measure: "share of the answers called Good, of those that were called Good or Bad, from the ledger", better: "higher", before, after}' "$data/assistant.jsonl"
fi
# one that was stopped, or broke off, says nothing about how long an answer takes; nor does one of the coder's or the researcher's, which take minutes
jq -cn --arg since "$since" --argjson days "$days" --argjson all "$all" --arg which "$which" '($since | fromdate) as $s
  | reduce (inputs | {seq, at, e: .entry}) as $x ({runs: {}, before: {cases: {}}, after: {cases: {}}};
      if $x.e.kind == "run" and $x.e.class == "assistant" then .runs["\($x.seq)"] = {at: $x.at, agents: []}
      elif $x.e.kind == "run" and .runs["\($x.e.parent)"] then .runs["\($x.e.parent)"].agents += [$x.e.agent]
      elif $x.e.kind == "run_end" and .runs["\($x.e.run)"] then .runs["\($x.e.run)"] as $r | del(.runs["\($x.e.run)"])
        | if $x.e.reason == "done" and $x.e.ms > 0 and ($r.agents | all(. == "reader")) and ($all or $r.agents != []) then
            ($r.at | sub("\\.[0-9]+Z$"; "Z") | fromdate) as $t | ($x.e.ms / 1000 | log2) as $v
            | if $t >= $s then .after.cases["\($x.e.run)"] = $v elif $t >= $s - $days * 86400 then .before.cases["\($x.e.run)"] = $v else . end
          else . end
      else . end)
  | {since: $since, measure: "logarithm (base 2) of the seconds of a whole answer \($which), from the ledger", better: "lower", before, after}' "$data/assistant.jsonl"
