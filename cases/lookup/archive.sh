#!/bin/sh
# The versions of the assistant that were tried, and which one to change next. A version is a commit; every one is kept,
# also one that scored worse, since a later one may start from it (the archive of the Darwin Gödel Machine, 2505.22954).
#
#   archive.sh add DIR COMMIT PARENT WHY   # PARENT: a commit in the archive, or - for the first; prints its number
#   archive.sh score DIR N                 # from DIR/runs/N-practice.jsonl and N-selection.jsonl; prints practice only
#   archive.sh parent DIR [SEED]           # draws the version to change next: the better, and the less tried, the likelier
#   archive.sh list DIR
#
# DIR holds the questions (practice/, selection/) and archive.json, outside the repository. Whoever writes the changes sees
# the practice results; that a selection score exists is all this shows of the other. A score names the questions it was made
# with, so when they change it no longer counts, and `score` is run again.
set -eu
here=$(cd "$(dirname "$0")" && pwd) cmd=${1:?} dir=${2:?} file="$2/archive.json"
[ -f "$file" ] || (umask 077; echo '[]' > "$file")
put() { cat > "$file.new" && mv "$file.new" "$file"; }
set_of() { cat "$dir/practice/cases.json" "$dir/selection/cases.json" | sha256sum | cut -c1-12; }
case $cmd in
  add)
    jq -e --arg c "$3" --arg p "$4" 'if any(.[]; .commit == $c) then error("this version is in the archive") else . end
      | if $p != "-" and all(.[]; .commit != $p) then error("the parent is not in the archive") else . end' "$file" > /dev/null
    jq --arg c "$3" --arg p "$4" --arg w "$5" --arg at "$(date -u +%FT%TZ)" \
      '. + [{n: length, commit: $c, parent: (if $p == "-" then null else $p end), why: $w, at: $at, scores: []}]' "$file" | put
    jq '.[-1].n' "$file" ;;
  score)
    n=$3; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
    for s in practice selection; do
      [ "$(jq length "$dir/$s/cases.json")" = "$(jq -s length "$dir/runs/$n-$s.jsonl")" ] ||
        { echo "$0: version $n has not answered every $s question" >&2; exit 1; }
      "$here/score.sh" "$dir/$s/cases.json" "$dir/runs/$n-$s.jsonl" > "$tmp/$s"
    done
    jq --argjson n "$n" --arg set "$(set_of)" --slurpfile p "$tmp/practice" --slurpfile s "$tmp/selection" \
      '(.[] | select(.n == $n) | .scores) |= map(select(.set != $set)) + [{set: $set, practice: ($p[0] | del(.per_case)),
        selection: ($s[0] | del(.per_case))}]' "$file" | put
    jq '{practice: del(.per_case), wrong: [.per_case | to_entries[] | select(.value.right == 0).key]}' "$tmp/practice" ;;
  parent)   # chance: 1 / (1 + e^(-10 (score - 0.5))), over 1 + the children it has; the score is the share right in time
    jq -r --arg set "$(set_of)" '. as $all | .[] | . as $v | (.scores[] | select(.set == $set) | .selection) as $s
      | [$v.n, ($s.right_in_time / $s.cases), ([$all[] | select(.parent == $v.commit)] | length)] | @tsv' "$file" |
      awk -v seed="${3:-$(od -An -N4 -tu4 /dev/urandom)}" 'BEGIN { srand(seed) }
        { w[NR] = 1 / (1 + exp(-10 * ($2 - 0.5))) / (1 + $3); n[NR] = $1; sum += w[NR] }
        END { if (!NR) { print "no version is scored on these questions" > "/dev/stderr"; exit 1 }
          r = rand() * sum; for (i = 1; i < NR; i++) { r -= w[i]; if (r < 0) break } print n[i] }' ;;
  list) jq -r --arg set "$(set_of)" '.[] | (.scores | map(select(.set == $set)) | first) as $s
      | [.n, .commit[:7], (.parent // "-")[:7], (if $s then "\($s.practice.right_in_time)/\($s.practice.cases) in time, \($s.practice.right) right" else "not scored" end), .why] | @tsv' "$file" ;;
  *) echo "usage: $0 add|score|parent|list DIR ..." >&2; exit 2 ;;
esac
