#!/bin/sh
# A trial of what memory brings back (S-394): asks a throwaway copy of the graph 100 questions about 1,651 remembered exchanges, for which it is known
# which exchanges hold the answer, and prints for each the share of those that would reach the model, whole: the mean of what comes with a message
# (`remind`, cut at remind_chars) and of what the reader's `recall` gives (cut at reader.result_chars). What is kept: the characters that come with a
# message, since some 700 are a second of each answer. No language model is asked; it takes about a minute and leaves the stack's own graph alone.
#
#   questions/trials/recall.sh now|PATCH        # PATCH: a change to deploy/, such as questions/changes/QUESTION/ANSWER.patch
#
# RECALL_HOME: the exchanges with their vectors (graph.dump, roles.sql) and the questions (cases.json; practice.json has 50 others, for trying things),
# from LongMemEval (public, MIT). RECALL_SET=practice asks those. It uses the images of the stack that runs, and its embedder;
# RECALL_GRAPH: another image of the graph, to try a version of Graphboard.
# With `ranking.graded` above 0 it asks the grader of the stack (GRADER_MODEL), or RECALL_GRADER, the URL of another as the graph
# reaches it. `ms` is how long a recall took, the median.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
data=${RECALL_HOME:-$HOME/.local/share/substrate-judge/memory-recall}
engine=${CONTAINER_ENGINE:-podman} project=${COMPOSE_PROJECT_NAME:-substrate}
grader=${RECALL_GRADER:-http://grader:8080/v1}
umask 077
tmp=$(mktemp -d) name=recall-trial-$$
trap '"$engine" rm -f -v "$name" "$name-db" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT; trap 'exit 130' INT TERM
cp -r "$here/deploy" "$tmp/deploy"
case ${1:-} in
  now) ;;
  *.patch) patch=$(realpath "$1"); ( cd "$tmp" && GIT_CEILING_DIRECTORIES=$(dirname "$tmp") git apply "$patch" ) ;;
  *) echo "usage: $0 now|PATCH" >&2; exit 2 ;;
esac
jq -n --slurpfile s "$tmp/deploy/assistant/settings.json" --slurpfile r "$tmp/deploy/recipes.json" \
  '$s[0].memory.graph + {remind_chars: $r[0].classes.assistant.remind_chars, result_chars: $s[0].reader.result_chars}' > "$tmp/set.json"

if [ -z "${RECALL_URL:-}" ]; then
  image() { "$engine" inspect "$project-$1-1" --format '{{.Config.Image}}'; }
  secret() { head -c 24 /dev/urandom | base64 | tr -d '/+='; }
  pass=$(secret) key=$(secret)
  printf 'POSTGRES_PASSWORD=%s\n' "$pass" > "$tmp/db"
  # it waits for a question's vector as long as it takes: without one it would go by words alone, and say nothing of it
  printf 'GRAPHBOARD_%s\n' "DATABASE_URL=postgres://postgres:$pass@$name-db/postgres" "OWNER_KEY=$key" EMBEDDER_URL=http://embedder:8080/v1 \
    EMBEDDER_MODEL=qwen3-embedding EMBEDDER_WAIT=60000 \
    GRADER_URL="$grader" GRADER_WAIT=60000 > "$tmp/graph"
  "$engine" run -d --name "$name-db" --stop-timeout 0 --network "${project}_default" --env-file "$tmp/db" "$(image graph-db)" >/dev/null 2>&1
  db() { "$engine" exec -i "$name-db" "$@"; }
  n=0; until db pg_isready -q -h 127.0.0.1 -U postgres </dev/null; do n=$((n + 1)); [ "$n" -lt 120 ] || { echo "$0: the database does not start" >&2; exit 1; }; sleep 0.5; done
  db psql -q -h 127.0.0.1 -U postgres < "$data/roles.sql" >/dev/null 2>&1 || true      # postgres is there already, and it says so
  db pg_restore -h 127.0.0.1 -U postgres -d template1 --clean --create --exit-on-error < "$data/graph.dump" >&2
  "$engine" run -d --name "$name" --stop-timeout 0 --network "${project}_default" -p 127.0.0.1::8120 --env-file "$tmp/graph" "${RECALL_GRAPH:-$(image graph)}" >/dev/null
  RECALL_URL=http://$("$engine" port "$name" 8120 | head -1)
  printf 'header = "Authorization: Bearer %s"\n' "$key" > "$tmp/key"
  n=0; until curl -sf -o /dev/null "$RECALL_URL/health"; do n=$((n + 1)); [ "$n" -lt 120 ] || { echo "$0: the graph does not start" >&2; exit 1; }; sleep 0.5; done
  [ "$("$engine" exec "$name" wget -q -O /dev/null http://embedder:8080/health && echo up)" = up ] || { echo "$0: the embedder does not answer" >&2; exit 1; }
  # and without a grader the order would stay as it was
  [ "$(jq '.ranking.graded // 0' "$tmp/set.json")" = 0 ] || [ "$("$engine" exec "$name" wget -q -O /dev/null "${grader%/v1}/health" && echo up)" = up ] ||
    { echo "$0: the grader does not answer (GRADER_MODEL)" >&2; exit 1; }
else
  : > "$tmp/key"      # a stand-in, in the tests
fi

jq -c --slurpfile s "$tmp/set.json" '$s[0] as $s | .[] | {query: .q, boards: ["conversations"], limit: ([$s.remind, $s.recall] | max)}
  + ($s | {per_document, ranking} | with_entries(select(.value != null)))' "$data/${RECALL_SET:-cases}.json" > "$tmp/ask"
while IFS= read -r body; do
  curl -sSf -m 90 -K "$tmp/key" -H 'content-type: application/json' --data-raw "$body" -w '\n%{time_total}\n' "$RECALL_URL/api/recall" | jq -cs '{passages: .[0].passages, s: .[1]}'
done < "$tmp/ask" > "$tmp/got"

# as Cascode.System2.Graphboard puts passages into a text: [day, title], the words, and an empty line between two
jq -c --slurpfile s "$tmp/set.json" --slurpfile got "$tmp/got" '
  def reach($k; $most): reduce .[:$k][] as $p ({at: 0, in: []};
      ([($p.said_at // "")[:10], ($p.title // "")] | map(select(. != "")) | join(", ") | if . == "" then 0 else length + 3 end) as $from
      | (.at + $from + ($p.text | length)) as $end | {at: ($end + 2), in: (.in + if $end <= $most then [$p.uri] else [] end)});
  $s[0] as $s | if length != ($got | length) then error("not every question was answered") else . end
  | [., [$got[].passages]] | transpose | map(.[0] as $q | (.[1] | reach($s.remind; $s.remind_chars)) as $with | (.[1] | reach($s.recall; $s.result_chars)) as $asked
      | def share($in): [$q.ev[] | select(IN($in[]))] | length / ($q.ev | length);
        {id: $q.id, case: ((share($with.in) + share($asked.in)) / 2), chars: ([$with.at - 2, $s.remind_chars, 0] | [([.[0], .[1]] | min), 0] | max)})
  | {cases: (map({(.id): .case}) | add), keeps: (map({(.id): .chars}) | add)}
  + ([$got[].s | numbers] | sort | if . == [] then {} else {ms: (.[length / 2 | floor] * 1000 | round)} end)' "$data/${RECALL_SET:-cases}.json"
