#!/bin/sh
# What `morphogen maintain` relies on: the settings are where the map says and within its ranges, a trial tries the change it is given, and
# scripts/live.sh counts the answers it should. Offline; stand-ins for the assistant and its ledger.
set -eu
cd "$(dirname "$0")/../.."
fail() { echo "FAIL $*" >&2; exit 1; }
same() { [ "$2" = "$3" ] || { printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3" >&2; exit 1; }; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
settings=deploy/assistant/settings.json

# the map: each setting it lets change is there, within its range or choices; and settings.json holds none that the map does not know
sed -n 's/^ *\(- \|change: \)"\(deploy[^"]*\.json\):\([^" ]*\)\( in \([^"]*\)\)\{0,1\}"$/\2 \3 \5/p' catalog/assistant.yaml > "$tmp/map"
[ -s "$tmp/map" ] || fail "no setting was read from catalog/assistant.yaml"
while read -r file key bounds; do
  jq -e --arg key "$key" --arg bounds "$bounds" 'getpath($key | split(".")) as $v
    | if $bounds == "" then $v | type == "string"
      elif $bounds | startswith("[") then ($bounds | ltrimstr("[") | rtrimstr("]") | split(", ") | index($v)) != null
      else ($bounds | split("..") | map(tonumber)) as [$from, $to] | ($v | type) == "number" and $v == ($v | floor) and $v >= $from and $v <= $to end' \
    "$file" >/dev/null || fail "$file: $key is not there, or not in $bounds (catalog/assistant.yaml)"
done < "$tmp/map"
same "every setting is on the map" "$(jq -r '[paths(scalars) | join(".")] | sort[]' "$settings")" "$(sed -n "s|^$settings \([^ ]*\) .*|\1|p" "$tmp/map" | jq -Rrn '[inputs] | sort[]')"

# a trial: the change reaches the copy that is asked, and nothing else does. The stand-in takes as many seconds as the reader has steps
t="$tmp/tree"; mkdir -p "$t/questions/trials" "$t/cases/lookup" "$tmp/home/practice" "$tmp/home/corpus"
cp -r deploy "$t/"; cp questions/trials/look-up.sh "$t/questions/trials/"; cp cases/lookup/score.sh "$t/cases/lookup/"
cat > "$t/cases/lookup/run.sh" <<'STUB'
jq -c --slurpfile s "$1/deploy/assistant/settings.json" '.[] | {id, ms: ($s[0].reader.steps * 1000), state: "answered", reply: "it is 8", steps: [{kind: "model"}, {kind: "model"}]}
  + (if env.TOKENS then {read: 2050, written: 290} else {} end)' "$3" >> "$4"
STUB
jq -nc '[["a", "8"], ["b", "9"] | {id: .[0], group: .[0], kind: "fact", must: [.[1]], must_not: []}]' > "$tmp/home/practice/cases.json"
steps=$(jq .reader.steps "$settings")
sed "s/\"steps\": $steps/\"steps\": 8/" "$settings" > "$tmp/changed"
diff -u --label "a/$settings" --label "b/$settings" "$settings" "$tmp/changed" > "$tmp/eight.patch" || true
trial() { LOOKUP_HOME="$tmp/home" sh "$t/questions/trials/look-up.sh" "$@"; }
same "as it is now" "$(jq -nc --argjson n "$steps" '{cases: {a: ($n | log2), b: ($n | log2)}, keeps: {a: 1, b: 0}}')" "$(trial now)"
same "with a change to a setting" '{"cases":{"a":3,"b":3},"keeps":{"a":1,"b":0}}' "$(trial "$tmp/eight.patch")"
same "the setting itself stays" "$steps" "$(jq .reader.steps "$t/$settings")"
same "from tokens: two calls of 0.39 s, 10 s read and 10 s written" 20.78 "$(TOKENS=1 trial now | jq '.cases.a | exp2 * 100 | round / 100')"

same "for right answers, the time is what is kept" '{"cases":{"a":1,"b":0},"keeps":{"a":3,"b":3}}' "$(LOOKUP_FOR=right trial "$tmp/eight.patch")"

# what memory brings back: the settings are what the graph is asked with, and an exchange counts when it arrives whole. The stand-in gives long passages,
# two for each question, the second of them the one with the answer
cp questions/trials/recall.sh "$t/questions/trials/"; mkdir -p "$tmp/recall" "$tmp/away"
jq -nc '[{id: "a", q: "one", ev: ["u:2"]}, {id: "b", q: "two", ev: ["u:1", "u:2"]}]' > "$tmp/recall/cases.json"
cat > "$tmp/away/curl" <<'STUB'
#!/bin/sh
for a; do case $a in '{'*) echo "$a" >> "$ASKED" ;; esac; done
jq -nc '{passages: [{uri: "u:1", title: "t", said_at: "2026-01-01T00:00:00Z", text: ("x" * 1000)}, {uri: "u:2", title: "t", said_at: null, text: ("y" * 4000)}]}'
STUB
chmod +x "$tmp/away/curl"
recall() { ASKED="$tmp/asked" PATH="$tmp/away:$PATH" RECALL_URL=http://none RECALL_HOME="$tmp/recall" sh "$t/questions/trials/recall.sh" "$@"; }
same "with a message the second does not fit, by recall it does" '{"cases":{"a":0.5,"b":0.75},"keeps":{"a":4000,"b":4000}}' "$(recall now)"
same "it asks with the settings" "$(jq -c '.memory.graph | [([.remind, .recall] | max), .per_document, .ranking]' "$settings")" \
  "$(head -1 "$tmp/asked" | jq -c '[.limit, .per_document, .ranking]')"
sed 's/"rrf_k": [0-9]*/"rrf_k": 77/; s/"remind": [0-9]*/"remind": 1/' "$settings" > "$tmp/changed"
diff -u --label "a/$settings" --label "b/$settings" "$settings" "$tmp/changed" > "$tmp/rank.patch" || true
same "one passage with a message" '{"cases":{"a":0.5,"b":0.75},"keeps":{"a":1016,"b":1016}}' "$(recall "$tmp/rank.patch")"
same "and the change reaches the graph" 77 "$(tail -1 "$tmp/asked" | jq .ranking.rrf_k)"

# where a trial runs: this one here, any other on Kaggle
mkdir -p "$tmp/where/trials/kaggle" "$tmp/where/questions/runs"; cp trials/run.sh "$tmp/where/trials/"
echo 'echo "kaggle $*"' > "$tmp/where/trials/kaggle/push.sh"
printf 'spec:\n  trial:\n    now: sh questions/trials/recall.sh now\n' > "$tmp/where/questions/near.yaml"
printf 'spec:\n  trial:\n    now: sh questions/trials/look-up.sh now\n' > "$tmp/where/questions/far.yaml"
printf 'spec:\n  trial:\n    now: sh questions/trials/recall.sh now\n    tries: {x: sh other.sh}\n' > "$tmp/where/questions/mixed.yaml"
printf '#!/bin/sh\nmkdir -p questions/runs/near; echo "$*" > questions/runs/near/one.json\n' > "$tmp/away/uv"; chmod +x "$tmp/away/uv"
where() { MORPHOGEN=abc TRIALS_KEPT="$tmp/kept" PATH="$tmp/away:$PATH" sh "$tmp/where/trials/run.sh" "$@"; }
same "far away" "kaggle status far" "$(where status far)"
same "one that also runs something else is not for here" "kaggle status mixed" "$(where status mixed)"
same "not yet" none "$(where status near)"
where run near; rm -r "$tmp/where/questions/runs/near"
same "then done" done "$(where status near)"
where get near; [ -s "$tmp/where/questions/runs/near/one.json" ] || fail "the run is not brought back"

# the notebook of a trial has a name that Kaggle takes, the same one each time it is asked for. The stand-in says the names it is given
mkdir "$tmp/bin"; printf '#!/bin/sh\necho "$3" >> "%s/names"; echo RUNNING\n' "$tmp" > "$tmp/bin/kaggle"; chmod +x "$tmp/bin/kaggle"
long=what-can-the-assistant-be-told-assistant-prompt-so
for q in look-up-in-a-minute "$long" "$long-again" "$long"; do PATH="$tmp/bin:$PATH" KAGGLE_USER=me sh trials/kaggle/push.sh status "$q" > /dev/null; done
same "a short name stays" me/substrate-look-up-in-a-minute "$(sed -n 1p "$tmp/names")"
same "a long one fits, with -2 after it" "" "$(sed 's|^me/||' "$tmp/names" | grep -E '^.{49}' || true)"
same "the second trial has a name of its own, and the first keeps its name" "3 yes" \
  "$(sort -u "$tmp/names" | wc -l | tr -d ' ') $([ "$(sed -n 2p "$tmp/names")" = "$(sed -n 4p "$tmp/names")" ] && echo yes)"

# in use: whole answers, before and since the merge ran here
u="$tmp/use"; mkdir -p "$u/scripts" "$u/questions" "$u/.state" "$u/data"; cp scripts/lib.sh scripts/live.sh "$u/scripts/"
git() { command git -C "$u" -c user.name=t -c user.email=t@t "$@"; }
git init -q; git commit -q --allow-empty -m one; one=$(git rev-parse HEAD); git commit -q --allow-empty -m two; two=$(git rev-parse HEAD)
jq -nc --arg a "$one" --arg b "$two" '{at: "2026-01-02T00:00:00Z", commit: $a, as_committed: true}, {at: "2026-01-09T00:00:00Z", commit: $b, as_committed: true}' > "$u/.state/started.jsonl"
for p in assistant-reader assistant-handover assistant-prompt assistant-watch; do printf 'spec:\n  of: component:default/%s\n' "$p" > "$u/questions/$p.yaml"; done
# N DAY MS REASON AGENT...: an answer, with the runs of who worked on it
answer() { n=$1 at="2026-01-$2T10:00:00.5Z" ms=$3 why=$4; shift 4
  { jq -nc '{kind: "run", class: "assistant"} | {seq: $n, at: $at, entry: .}' --argjson n "$n" --arg at "$at"
    i=$n; for who; do i=$((i + 1))
      jq -nc '{seq: $i, at: $at, entry: {kind: "run", agent: $who, parent: $n}}, {seq: ($i + 50), at: $at, entry: {kind: "run_end", run: $i, reason: "done", ms: 1000}}' \
        --argjson i "$i" --argjson n "$n" --arg who "$who" --arg at "$at"; done
    jq -nc '{seq: ($n + 90), at: $at, entry: {kind: "run_end", run: $n, reason: $why, ms: $ms}}' --argjson n "$n" --argjson ms "$ms" --arg why "$why" --arg at "$at"
  } >> "$u/data/assistant.jsonl"; }
answer 100 01 64000 done reader          # too long ago
answer 200 08 64000 done reader
answer 300 08 2000 done                  # answered by itself
answer 400 08 600000 done reader coder
answer 500 10 32000 done reader reader
answer 600 10 4000 done
answer 700 10 8000 interrupted reader
jq -nc '{seq: 800, at: "2026-01-08T10:00:00Z", entry: {kind: "run", class: "quick answer"}}, {seq: 890, at: "2026-01-08T10:00:00Z", entry: {kind: "run_end", run: 800, reason: "done", ms: 2000}}' \
  >> "$u/data/assistant.jsonl"           # of an assistant from before this one
live() { ( SUBSTRATE_ENV_FILE="$u/none" ASSISTANT_HOME="$u/data" sh "$u/scripts/live.sh" "$1" "$two" 7 ); }
same "the reader's: the whole answer, not the reader's second of it" '[{"200":6},{"500":5}]' "$(live assistant-reader | jq -c '[.before.cases, .after.cases]')"
same "the hand-over's: those too that nobody else worked on" '[{"200":6,"300":1},{"500":5,"600":2}]' "$(live assistant-handover | jq -c '[.before.cases, .after.cases]')"
jq -nc '{seq: 901, at: "2026-01-08T10:00:00.1Z", entry: {kind: "decision"}}, {seq: 902, at: "2026-01-10T10:00:00.1Z", entry: {kind: "decision"}},
  {seq: 903, at: "2026-01-10T10:01:00Z", entry: {kind: "outcome", decision: 901, outcome: {result: "bad"}}}, {seq: 904, at: "2026-01-10T10:01:00Z", entry: {kind: "outcome", decision: 902, outcome: {result: "bad"}}},
  {seq: 905, at: "2026-01-10T10:02:00Z", entry: {kind: "outcome", decision: 902, outcome: {result: "good"}}}, {seq: 906, at: "2026-01-10T10:02:00Z", entry: {kind: "outcome", decision: 902, outcome: {ended: "answered"}}}' >> "$u/data/assistant.jsonl"
same "the prompt's: what the person said last of each answer" '[{"901":0},{"902":1},"higher"]' "$(live assistant-prompt | jq -c '[.before.cases, .after.cases, .better]')"
same "it says what it measured, and which way is better" "lower true" "$(live assistant-reader | jq -r '"\(.better) \(.measure | length > 0)"')"
! live assistant-watch >/dev/null 2>&1 || fail "a part that is not measured in use was"
echo "trials checked"
