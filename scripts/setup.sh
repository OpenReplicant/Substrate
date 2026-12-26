#!/bin/sh
# Ask which model the assistant is to use, try it, and write it to .env (S-390). Then scripts/up.sh starts everything. Safe to run again: what you
# have is offered first, and nothing is written before the model has answered.
#
#   scripts/setup.sh
set -eu
sh "$(dirname "$0")/settings.sh" > /dev/null
. "$(dirname "$0")/lib.sh"
umask 077
for n in curl jq; do command -v "$n" >/dev/null || { echo "install $n first" >&2; exit 1; }; done
say() { printf '%s\n' "$@"; }
# the question, and what stands when nothing is typed
ask() { printf '%s%s: ' "$1" "${2:+ [$2]}" >&2; IFS= read -r _r || { echo >&2; exit 1; }; printf %s "${_r:-${2:-}}"; }
hidden() {   # a key: neither shown nor an argument of a program
  printf '%s: ' "$1" >&2
  if [ -t 0 ]; then trap 'stty echo; exit 1' INT TERM; stty -echo; fi
  IFS= read -r _r || _r=
  if [ -t 0 ]; then stty echo; trap - INT TERM; echo >&2; fi
  printf %s "$_r"
}
# the server's answer, then a line with its status
call() {   # PATH SECONDS [BODY]
  { [ -z "$key" ] || printf 'header = "Authorization: Bearer %s"\n' "$key"
    [ -z "${3:-}" ] || printf 'header = "Content-Type: application/json"\ndata = %s\n' "$(printf %s "$3" | jq -Rs .)"; } |
    curl -s -m "$2" -K - -w '\n%{http_code}' "$url$1" 2>/dev/null || printf '\n000'
}

name=$(ask "Your name, as the assistant is to call you (may be empty)" "$(env_value PERSON)")

say "" "Where is the model?" "  1  a server on this machine or in my network (Ollama, LM Studio, vLLM)" \
  "  2  a hosted API. Everything the assistant is given goes to that company" "  3  a file (GGUF) that Substrate runs on this machine's NVIDIA GPU"
case $(ask "1, 2 or 3" 1) in
  3)
    dir=$(ask "The folder it is in" "$(env_value LOCAL_LLM_MODELS_DIR)")
    case $dir in "~/"*) dir=$HOME/${dir#"~/"} ;; esac
    [ -d "$dir" ] || { echo "there is no folder $dir. Nothing was changed" >&2; exit 1; }
    say "It has:"; (cd "$dir" && find . -name '*.gguf' ! -name '*-0000[2-9]-of-*' | sed 's#^\./#  #' | sort | head -30)
    file=$(ask "The file (of one in parts, the first)" "$(env_value LOCAL_LLM_MODEL)")
    [ -f "$dir/$file" ] || { echo "there is no $dir/$file. Nothing was changed" >&2; exit 1; }
    printf %s "$dir" | env_put LOCAL_LLM_MODELS_DIR; printf %s "$file" | env_put LOCAL_LLM_MODEL
    for n in URL URL_MODEL URL_KEY URL_TRUST; do printf '' | env_put "LOCAL_LLM_$n" empty; done
    printf %s "$name" | env_put PERSON empty
    say "" "Written to $ENV_FILE. The default options are for Qwen4 35B-A3B; for another model see docs/start.md." "Now: scripts/up.sh"
    exit ;;
  2) url=$(ask "Its address, without /v1, such as https://openrouter.ai/api" "$(env_value LOCAL_LLM_URL)")
    trust=${url#*://}; trust=${trust%%[/:]*} ;;
  1)
    found=$(env_value LOCAL_LLM_URL) key=
    for p in 11434 1234 8000; do
      [ -z "$found" ] || break
      url=http://127.0.0.1:$p; case $(call /v1/models 2 | tail -n 1) in 200 | 401 | 403) found=$url ;; esac
    done
    url=$(ask "Its address" "${found:-http://127.0.0.1:11434}") trust= ;;
  *) echo "1, 2 or 3. Nothing was changed" >&2; exit 1 ;;
esac
url=${url%/}; url=${url%/v1}
at=$(llm_address "$url" "$trust") || { echo "the address $at. Nothing was changed" >&2; exit 1; }
key=
[ "$url" != "$(env_value LOCAL_LLM_URL)" ] || key=$(env_value LOCAL_LLM_URL_KEY)
if [ -z "$key" ]; then key=$(hidden "Its key (not shown; empty if it has none)"); fi
case $key in *\"* | *\\*) echo "a key has no \" or \\ in it. Nothing was changed" >&2; exit 1 ;; esac

got=$(call /v1/models 15); code=$(printf %s "$got" | tail -n 1)
case $code in
  000) echo "nothing answers at $url: start the server, or correct the address. Nothing was changed" >&2; exit 1 ;;
  401 | 403) echo "the server refuses the key. Nothing was changed" >&2; exit 1 ;;
esac
ids=$(printf %s "$got" | sed '$d' | jq -r '.data[]?.id' 2>/dev/null || true)
[ -z "$ids" ] || { say "It has:"; printf '%s\n' "$ids" | sort | sed 's/^/  /' | head -40; }
[ "$(printf '%s\n' "$ids" | wc -l)" -le 40 ] || say "  and more"
was=$(env_value LOCAL_LLM_URL_MODEL)
[ -n "$was" ] || [ "$(printf '%s\n' "$ids" | wc -l)" != 1 ] || was=$ids
model=$(ask "Which model" "$was")
[ -n "$model" ] || { echo "no model was named. Nothing was changed" >&2; exit 1; }

# the assistant does its work by calling tools, so that is what is tried
say "Trying it, up to two minutes…"
body=$(jq -cn --arg m "$model" '{model: $m, reasoning_effort: "low", max_tokens: 2000, messages: [{role: "user", content: "What is the weather in Oslo? Use the tool."}],
  tools: [{type: "function", function: {name: "weather", description: "The weather in a town.", parameters: {type: "object", properties: {town: {type: "string"}}, required: ["town"]}}}]}')
got=$(call /v1/chat/completions 120 "$body"); code=$(printf %s "$got" | tail -n 1); got=$(printf %s "$got" | sed '$d')
if [ "$code" != 200 ]; then
  why=$(printf %s "$got" | jq -r '.error | if type == "object" then .message else . end // empty' 2>/dev/null | head -c 300 || true)
  echo "it did not answer (${why:-status $code}). Nothing was changed" >&2
  case $why in *think* | *reason*) echo "A model that cannot think: see \"take reasoning_effort\" in docs/start.md" >&2 ;; esac
  exit 1
fi
if [ "$(printf %s "$got" | jq -r '.choices[0].message.tool_calls[0].function.name // empty' 2>/dev/null)" = weather ]; then say "It answers, and calls a tool as the assistant needs."
else
  say "It answers, but did not call the tool it was told to use. The assistant works by calling tools, so it would do badly with this model."
  case $(ask "Take it all the same? yes or no" no) in y | yes) ;; *) echo "Nothing was changed" >&2; exit 1 ;; esac
fi

printf %s "$name" | env_put PERSON empty
printf %s "$url" | env_put LOCAL_LLM_URL; printf %s "$model" | env_put LOCAL_LLM_URL_MODEL
printf %s "$key" | env_put LOCAL_LLM_URL_KEY empty; printf %s "$trust" | env_put LOCAL_LLM_URL_TRUST empty
say "" "Written to $ENV_FILE. Web search, the project manager and the rest are off until you switch them on there (docs/using.md)." "Now: scripts/up.sh"
