#!/bin/sh
# How fast the model server reads a new prompt a minute after other programs wanted memory. It prints
# {"cases": {"1": tokens a second, ...}}. The assistant waits while it runs, some two minutes a case.
#
#   questions/trials/first-answer.sh now|kept|service      # with deploy/local-llm/keep.sh beside it: as it is, or as the service
#
# FIRST_LEFT: a program takes memory until so many GB of it are still to be had (12), and gives it back: the same want each time, whatever lies in swap
# by then. FIRST_WAIT: seconds from then to the prompt (60). FIRST_TIMES: how many cases (5). FIRST_FILE: the model's first file. The prompts are
# this repository's own DECISIONS.md, from another place each time.
set -eu
cd "$(dirname "$0")/../.."
. scripts/lib.sh
name=substrate-local-llm-1
file=${FIRST_FILE:-$("$ENGINE" inspect "$name" --format '{{range .Mounts}}{{if eq .Destination "/models"}}{{.Source}}{{end}}{{end}}')/$(env_value LOCAL_LLM_MODEL)}
[ -r "$file" ] || { echo "no model at $file" >&2; exit 1; }
ask() {
  jq -Rsn --arg p "$(date +%s%N) $(tail -c +$(($(date +%s) % 400000 + 1000)) DECISIONS.md | head -c 3000)" '{prompt: $p, n_predict: 4, cache_prompt: true}' |
    "$ENGINE" exec -i "$name" curl -s -m 290 -H 'content-type: application/json' --data-binary @- http://127.0.0.1:8080/completion |
    jq -c --arg n "$n" '{($n): (.timings.prompt_per_second * 10 | round / 10)}'
}
there() { echo "$n: $1 $(($(fincore -bnr -o RES "$file") / 1000000)) MB of the model in memory" >&2; }
keeper=; trap '[ -z "$keeper" ] || kill "$keeper" 2>/dev/null || "$ENGINE" rm -f -t 3 "$keeper" >/dev/null 2>&1 || true' EXIT
case ${1:-} in
  now) ;;
  kept) sh deploy/local-llm/keep.sh "$file" >&2 & keeper=$! ;;
  service)
    "$ENGINE" build -q -t localhost/substrate-local-llm:trial deploy/local-llm >/dev/null 2>&1
    keeper=$("$ENGINE" run -d --network "container:$name" --cap-drop ALL --read-only -v "$file:/model:ro" -e KEEP_WHILE=http://127.0.0.1:8080/health \
      localhost/substrate-local-llm:trial sh /keep.sh /model 2>/dev/null) ;;
  *) echo "usage: $0 now|kept|service" >&2; exit 2 ;;
esac
n=0; while [ "$n" -lt "${FIRST_TIMES:-5}" ]; do
  n=$((n + 1))
  cat "$file" > /dev/null; ask > /dev/null        # each begins with the model and the server's own memory where they are in use
  there before:
  take=$(($(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo) - ${FIRST_LEFT:-12} * 1024))
  # tail keeps what it is given until the end, in memory of its own
  [ "$take" -le 0 ] || head -c "${take}M" /dev/zero | tail -c "${take}M" | tail -c 1 > /dev/null
  there "after $take MB were wanted:"
  sleep "${FIRST_WAIT:-60}"
  there "at the prompt:"
  ask
done | jq -sc '{cases: add}'
