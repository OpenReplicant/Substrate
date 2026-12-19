#!/bin/sh
# The scripts' own logic, offline: .env kept right, secrets made once, and the client against a stand-in for curl.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for n in $(grep -oE '^[A-Z][A-Z0-9_]*' "$here/../.env.example") SUBSTRATE_ENV_FILE; do unset "$n"; done
export SUBSTRATE_ENV_FILE="$tmp/.env"
same() { [ "$2" = "$3" ] || { printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$1" "$2" "$3" >&2; exit 1; }; }
lib() { sh -c '. "$0"; '"$1" "$here/lib.sh"; }   # a line of shell with lib.sh

# settings
printf 'GATEWAY_PORT=1234\nQ="a b"\nMINE=kept\n' > "$tmp/.env"
sh "$here/settings.sh" > "$tmp/said"
same "mode" 600 "$(stat -c %a "$tmp/.env")"
same "a setting of yours stays" "1234 a b kept" "$(lib 'echo "$(env_value GATEWAY_PORT) $(env_value Q) $(env_value MINE)"')"
same "a new setting is added" container "$(lib 'env_value MORPHOGEN_ON')"
same "the environment wins" 9 "$(GATEWAY_PORT=9 lib 'env_value GATEWAY_PORT')"
same "a key's form" 46 "$(lib 'env_value ASSISTANT_PRIVATE_KEY' | grep -E '^sk-bf-[0-9a-f]{40}$' | tr -d '\n' | wc -c)"
same "a token's form" 43 "$(lib 'env_value ASSISTANT_TOKEN' | grep -E '^[A-Za-z0-9_-]{43}$' | tr -d '\n' | wc -c)"
same "what you provide is not made" "" "$(lib 'env_value NVIDIA_API_KEY; env_value COGNEE_API_KEY')"
! grep -qF "$(lib 'env_value ASSISTANT_TOKEN')" "$tmp/said" || { echo "FAIL settings.sh printed a secret" >&2; exit 1; }
cp "$tmp/.env" "$tmp/before"; sh "$here/settings.sh" > /dev/null
cmp "$tmp/before" "$tmp/.env" || { echo "FAIL a second run changed .env" >&2; exit 1; }
printf '%s' 'a\n&"$b' | lib 'env_put MINE'
same "a value is kept as it is, in its place" 'MINE=a\n&"$b' "$(sed -n 3p "$tmp/.env")"
! MORPHOGEN_ON=moon lib : 2>/dev/null || { echo "FAIL MORPHOGEN_ON=moon was taken" >&2; exit 1; }

# the client: what it sends, and what it shows
mkdir "$tmp/bin"
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
for a; do url=$a; done
echo "$*" >> "$STUB/args"; { echo "${url##*/}"; cat; } >> "$STUB/sent"
case $url in
  */messages) printf '{"message":"m1","triage":"t1","class":"coding","chosen_by":"default","model":"x/y","ms":2400,"cost":null,"reply":"hello"}\n200' ;;
  */results) printf '{"error":"no such message"}\n404' ;;
  *) printf '{}\n200' ;;
esac
STUB
chmod +x "$tmp/bin/curl"
export STUB="$tmp" PATH="$tmp/bin:$PATH" ASSISTANT_HOME="$tmp"
same "one message, one answer" hello "$("$here/assistant.sh" 'what "now"?' 2>"$tmp/err")"
same "what it took" "[coding by the default; x/y; 2 s; no price]" "$(cat "$tmp/err")"
same "the message as JSON" '{"text":"what \"now\"?","earlier":[]}' "$(sed -n 2p "$tmp/sent")"
: > "$tmp/sent"
printf '%s\n' first second '/class coding' '/class nonsense' '/good well done' /new third /quit | "$here/assistant.sh" > "$tmp/out" 2>&1
same "the conversation goes with the next message" '{"text":"second","earlier":[{"text":"first","reply":"hello"}]}' "$(sed -n 4p "$tmp/sent")"
same "a correction" '{"triage":"t1","class":"coding"}' "$(sed -n '/^corrections/{n;p}' "$tmp/sent")"
same "a result" '{"message":"m1","good":true,"note":"well done"}' "$(sed -n '/^results/{n;p}' "$tmp/sent")"
same "/new forgets" '{"text":"third","earlier":[]}' "$(tail -1 "$tmp/sent")"
grep -q "no class 'nonsense'" "$tmp/out" && grep -q '^no such message$' "$tmp/out" || { echo "FAIL the client's words:"; cat "$tmp/out"; exit 1; }
! grep -qF "$(lib 'env_value ASSISTANT_TOKEN')" "$tmp/args" || { echo "FAIL the token was an argument of curl" >&2; exit 1; }
echo "scripts tested"
