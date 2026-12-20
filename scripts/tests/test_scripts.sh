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
same "the conversation goes with the next message" '{"text":"second","earlier":[{"text":"first","reply":"hello","message":"m1"}]}' "$(sed -n 4p "$tmp/sent")"
same "a correction" '{"triage":"t1","class":"coding"}' "$(sed -n '/^corrections/{n;p}' "$tmp/sent")"
same "a result" '{"message":"m1","good":true,"note":"well done"}' "$(sed -n '/^results/{n;p}' "$tmp/sent")"
same "/new forgets" '{"text":"third","earlier":[]}' "$(tail -1 "$tmp/sent")"
grep -q "no class 'nonsense'" "$tmp/out" && grep -q '^no such message$' "$tmp/out" || { echo "FAIL the client's words:"; cat "$tmp/out"; exit 1; }
! grep -qF "$(lib 'env_value ASSISTANT_TOKEN')" "$tmp/args" || { echo "FAIL the token was an argument of curl" >&2; exit 1; }

# the coder's changes: shown, and on a branch of their own after a yes only
root="$tmp/root"; mkdir -p "$root/scripts" "$tmp/home"; cp "$here/lib.sh" "$here/changes.sh" "$root/scripts/"
git() { command git -C "$root" -c user.name=t -c user.email=t@t "$@"; }
git init -q -b main; printf 'one\n' > "$root/a"; git add a; git commit -qm one; base=$(git rev-parse HEAD)
printf 'two\n' > "$root/a"; printf 'new\033[2J\n' > "$root/b"; git add a b
patch="$tmp/patch"; git diff --cached --binary > "$patch"; git reset -q --hard; printf 'mine\n' > "$root/a"
jq -nc --arg b "$base" --rawfile p "$patch" '{seq: 7, at: "now", entry: {step: "changes", changes: [{repository: ".", base: $b, patch: $p}]}}' > "$tmp/home/assistant.jsonl"
jq -nc '{seq: 8, at: "now", entry: {step: "changes", changes: [{repository: "../home", base: "x", patch: ""}]}}' >> "$tmp/home/assistant.jsonl"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t PAGER=cat
changes() { ASSISTANT_HOME="$tmp/home" sh "$root/scripts/changes.sh" "$@"; }
same "the changes, listed" "7 now . a b" "$(changes | head -1 | tr '\t' ' ')"
! echo no | changes 7 > "$tmp/shown" || { echo "FAIL a no was a yes" >&2; exit 1; }
grep -qF 'new^[[2J' "$tmp/shown" || { echo "FAIL a control character was not shown as text" >&2; exit 1; }
same "a no changes nothing" main "$(git branch --format '%(refname:short)')"
echo yes | changes 7 > /dev/null
same "a yes makes a branch from where the coder began" "$base two" "$(git rev-parse coder/7^) $(git show coder/7:a)"
same "and leaves the checkout alone" "mine M a" "$(cat "$root/a") $(git status --short a | tr -s ' ' | sed 's/^ //')"
! echo yes | changes 8 > /dev/null 2>&1 || { echo "FAIL a repository that is not ours was taken" >&2; exit 1; }
# the backup: encrypted, read back, put back only where there is nothing, and refused while the stack runs
b="$tmp/b"; mkdir -p "$b/root/scripts" "$b/out" "$b/home/cognee/system" "$b/home/cognee/data" "$b/home/assistant" "$b/bin"
cp "$here/lib.sh" "$here/backup.sh" "$b/root/scripts/"; echo secret-word > "$b/pass"
echo graph > "$b/home/cognee/system/db"; echo text > "$b/home/cognee/data/t"; echo row > "$b/home/assistant/assistant.jsonl"; echo no > "$b/home/cognee/.env"
printf 'COGNEE_HOME=%s\nCOGNEE_PASSWORD=pw-in-env\n' "$b/home/cognee" > "$b/root/.env"
printf '#!/bin/sh\n[ ! -e "%s/up" ] || echo substrate-cognee-1\n' "$b" > "$b/bin/podman"; printf '#!/bin/sh\nexit 3\n' > "$b/bin/systemctl"; chmod +x "$b/bin/"*
backup() { ( unset ASSISTANT_HOME; SUBSTRATE_ENV_FILE="$b/root/.env" PATH="$b/bin:$PATH" GNUPGHOME="$b/gnupg" BACKUP_PASSPHRASE_FILE="$b/pass" "$b/root/scripts/backup.sh" "$@" ); }
mkdir -m 700 "$b/gnupg"; touch "$b/up"
! backup "$b/out" 2> /dev/null || { echo "FAIL a running stack was backed up" >&2; exit 1; }
rm "$b/up"; backup "$b/out" > /dev/null; file=$(echo "$b"/out/*)
same "one file, for you only" "600 1" "$(stat -c %a "$file") $(find "$b/out" -type f | wc -l)"
! grep -qaF pw-in-env "$file" || { echo "FAIL the backup is not encrypted" >&2; exit 1; }
! backup --restore "$file" 2> /dev/null || { echo "FAIL data was written over" >&2; exit 1; }
mv "$b/home" "$b/was"; mv "$b/root/.env" "$b/env"
backup --restore "$file" > /dev/null
rm "$b/was/cognee/.env"   # not Cognee's data, so it is not in it
diff -r "$b/was" "$b/home" && cmp "$b/env" "$b/root/.env" || { echo "FAIL not restored as it was" >&2; exit 1; }
same "the folder for copies is gone" "" "$(ls -A "$b/root/.state")"
rm -rf "$b/home"; head -c 300 "$file" > "$b/cut"
! backup --restore "$b/cut" 2> /dev/null && [ ! -e "$b/home" ] || { echo "FAIL half a file was restored" >&2; exit 1; }
gpgconf --homedir "$b/gnupg" --kill all 2> /dev/null || true
echo "scripts tested"
