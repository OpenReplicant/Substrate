#!/bin/sh
# The scripts' own logic, offline: .env kept right, secrets made once, and the client against a stand-in for curl.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for n in $(grep -oE '^[A-Z][A-Z0-9_]*' "$here/../.env.example") SUBSTRATE_ENV_FILE COMPOSE_PROJECT_NAME; do unset "$n"; done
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
same "a token's form" 24 "$(lib 'env_value DESKTOP_PASSWORD' | grep -E '^[A-Za-z0-9_-]{24}$' | tr -d '\n' | wc -c)"
same "what you provide is not made" "" "$(lib 'env_value NVIDIA_API_KEY; env_value COGNEE_API_KEY')"
! grep -qF -e "$(lib 'env_value DESKTOP_PASSWORD')" "$tmp/said" || { echo "FAIL settings.sh printed a secret" >&2; exit 1; }
cp "$tmp/.env" "$tmp/before"; sh "$here/settings.sh" > /dev/null
cmp "$tmp/before" "$tmp/.env" || { echo "FAIL a second run changed .env" >&2; exit 1; }
printf '%s' 'a\n&"$b' | lib 'env_put MINE'
same "a value is kept as it is, in its place" 'MINE=a\n&"$b' "$(sed -n 3p "$tmp/.env")"
! MORPHOGEN_ON=moon lib : 2>/dev/null || { echo "FAIL MORPHOGEN_ON=moon was taken" >&2; exit 1; }

# a changed default follows only where the value was still the old one
d="$tmp/def"; mkdir -p "$d/root/scripts" "$d/root/deploy"
cp "$here/lib.sh" "$here/settings.sh" "$d/root/scripts/"; : > "$d/root/deploy/secrets.txt"
filled() { SUBSTRATE_ENV_FILE="$d/.env" sh "$d/root/scripts/settings.sh" | sed '/^added /d'; }
printf '%s\n' A=1 'B="old b"' C=c GONE=g API_KEY=k1 E= F=f > "$d/root/.env.example"
printf '%s\n' '# mine' A=1 'B="my # b"' C=c GONE=g API_KEY=k1 E= 'MINE=kept' > "$d/.env"   # no F yet
cp "$d/.env" "$d/before"
printf '%s\n' A=2 'B="new b"' C=c GONE=g API_KEY=k2 E= F=f > "$d/root/.env.example"
said=$(filled)
same "the first run only lists" "$(printf '%s\n' 'A differs from the default, left as it is (default: 2)' \
  'B differs from the default, left as it is (default: "new b")' 'API_KEY differs from the default, left as it is')" "$said"
same "and changes nothing but what is new" "$(cat "$d/before"; echo F=f)" "$(cat "$d/.env")"
same "a second run says nothing new of the same" "" "$(filled)"
printf '%s\n' '# mine' A=2 'B="my # b"' C=c GONE=g API_KEY=k2 E= MINE=kept F=f > "$d/.env"; chmod 644 "$d/.env"
printf '%s\n' A="x y 'z' \"q\" #h \\n &" 'B="newer b"' C= API_KEY=k3 E=on F=f > "$d/root/.env.example"
said=$(filled)
same "what is told" "$(printf '%s\n' "A follows the new default (default: x y 'z' \"q\" #h \\n &)" \
  'B: the default changed, yours is kept (default: "newer b")' 'C follows the new default (default: empty)' \
  'API_KEY: the default changed, yours is kept' 'E: the default changed, yours is kept (default: on)' \
  "GONE is no longer a setting, left in $d/.env")" "$said"
same "untouched values follow; chosen and empty ones, secrets, comments and order stay" \
  "$(printf '%s\n' '# mine' "A=x y 'z' \"q\" #h \\n &" 'B="my # b"' C= GONE=g API_KEY=k2 E= MINE=kept F=f)" "$(cat "$d/.env")"
same "still for you only" 600 "$(stat -c %a "$d/.env")"
cp "$d/.env" "$d/before"
same "told once" "" "$(filled)"
cmp "$d/before" "$d/.env" || { echo "FAIL a second run changed .env" >&2; exit 1; }
printf 'A=1' > "$d/.env"; filled > /dev/null
same "a last line without its newline stays whole" A=1 "$(head -1 "$d/.env")"

# who the assistant works for, and agents of your own
same "no name" User "$(SUBSTRATE_ENV_FILE="$tmp/none" lib person_name)"
same "a name, with its space" "Ada Byron" "$(PERSON='Ada Byron' lib person_name)"
mkdir -p "$tmp/own/agents"
agents() { lib "ROOT='$tmp/own'; agent_files"; }
echo how > "$tmp/own/agents/README.md"
same "no agent, and the how-to is none" "" "$(agents)"
printf 'one\n' > "$tmp/own/agents/a.md"; printf 'two\n' > "$tmp/own/agents/b.md"
same "each agent with its name, so that a change is seen" "$(printf '%s\n' a.md one b.md two)" "$(agents)"
# the files of words: no name of anybody, and only placeholders that assistant.exs fills. reader.md has a name until the trial that reads it ends
words=$(cd "$here/.." && ls deploy/assistant/prompt.md deploy/assistant/notes.md deploy/assistant/office.md deploy/assistant/settings.json deploy/coder/prompt.md)
for f in $words; do
  ! grep -qw Pete "$here/../$f" || { echo "FAIL $f names Pete: write {person}" >&2; exit 1; }
  for mark in $(grep -oE '\{[A-Za-z]+\}' "$here/../$f" | sort -u); do
    case $mark in '{person}' | '{Person}' | '{built}') ;;
      *) echo "FAIL $f: $mark is not filled" >&2; exit 1 ;; esac
  done
done

# the folder that open look-ups read: never one that holds or is in what is private
folder() { lib "public_folder '$1' '$tmp/kept'" 2>/dev/null; }
mkdir -p "$tmp/public/repo" "$tmp/kept/inside" "$tmp/home/.hidden" "$tmp/home/code"
same "a public folder" "$(realpath "$tmp/public")" "$(folder "$tmp/public")"
same "one in your home" "$(realpath "$tmp/home/code")" "$(HOME="$tmp/home" folder "$tmp/home/code")"
ln -s "$tmp/kept" "$tmp/public/link"
for d in "" "$tmp/none" / "$tmp" "$tmp/kept" "$tmp/kept/inside" "$tmp/public/link" "$tmp/home" "$tmp/home/.hidden"; do
  ! HOME="$tmp/home" folder "$d" >/dev/null || { echo "FAIL public_folder took '$d'" >&2; exit 1; }
done

# the client: what it sends, and what it shows
mkdir "$tmp/bin"
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
for a; do url=$a; done
echo "$*" >> "$STUB/args"; { echo "${url##*/}"; cat; } >> "$STUB/sent"
case $url in
  */say) printf '{"id":3,"state":"answered","reply":"hello","why":null,"took":{"model":"x/y","ms":2400}}\n200' ;;
  */rate) printf '{"message":"no such answer"}\n404' ;;
  */principals) printf '{"id":"1","key":"gk-1"}' ;;
  *) printf '{}\n200' ;;
esac
STUB
chmod +x "$tmp/bin/curl"
export STUB="$tmp" PATH="$tmp/bin:$PATH" ASSISTANT_HOME="$tmp"
same "one message, one answer" hello "$("$here/assistant.sh" 'what "now"?' 2>"$tmp/err")"
same "what it took" "[x/y; 2 s]" "$(cat "$tmp/err")"
same "the message as JSON" '{"text":"what \"now\"?","wait":true}' "$(sed -n 2p "$tmp/sent")"
: > "$tmp/sent"
printf '%s\n' /good first '/good well done' /new /bad /nonsense /quit | "$here/assistant.sh" > "$tmp/out" 2>&1
same "a result" '{"id":3,"good":true,"note":"well done"}' "$(sed -n '/^rate/{n;p}' "$tmp/sent")"
same "/new forgets" "new {}" "$(tail -2 "$tmp/sent" | tr '\n' ' ' | sed 's/ $//')"
same "nothing to rate before an answer, nor after /new" 2 "$(grep -c '^there is no answer yet$' "$tmp/out")"
grep -q '^no such answer$' "$tmp/out" && grep -q '^/good, /bad, /new or /quit$' "$tmp/out" || { echo "FAIL the client's words:"; cat "$tmp/out"; exit 1; }
! grep -qF -e "$(lib 'env_value DESKTOP_PASSWORD')" "$tmp/args" || { echo "FAIL the password was an argument of curl" >&2; exit 1; }

# the assistant in the graph: a key of its own, for one board; the owner's is never an argument
: > "$tmp/sent"; lib graph_assistant
same "the assistant's key is kept" gk-1 "$(lib 'env_value GRAPH_ASSISTANT_KEY')"
same "it may write what was said, and so may what gives it vectors" 2 "$(grep -c '"board":"conversations".*"level":"write".*/access$' "$tmp/args")"
grep -qF -e "$(lib 'env_value GRAPH_OWNER_KEY')" "$tmp/sent" || { echo "FAIL the graph was asked without its owner's key" >&2; exit 1; }
! grep -qF -e "$(lib 'env_value GRAPH_OWNER_KEY')" "$tmp/args" || { echo "FAIL the graph's key was an argument of curl" >&2; exit 1; }

# notes about the person: the assistant only reads that board, and what it proposes waits
: > "$tmp/args"; : > "$tmp/sent"; lib graph_notes
same "the assistant only reads the board of notes" 1 "$(grep -c '"board":"people","principal":"assistant","level":"read"' "$tmp/args")"
same "a note waits for a yes" 1 "$(grep -c '"action":"note about them","ask":"agents","propose":"read".*/allow$' "$tmp/args")"

# the office in the graph: only what reads the folder may write there, the assistant proposes, and the key is made once
: > "$tmp/args"; : > "$tmp/sent"; lib graph_office
same "the office's key is kept" gk-1 "$(lib 'env_value GRAPH_OFFICE_KEY')"
same "the assistant only reads the office" 1 "$(grep -c '"board":"office","principal":"assistant","level":"read"' "$tmp/args")"
same "both actions wait for a yes, and whoever reads may propose" 2 "$(grep -c '"ask":"agents","propose":"read".*/allow$' "$tmp/args")"
same "what is expected is said" "$(jq length "$here/../deploy/assistant/expectations.json")" "$(grep -c '"board":"office","expectation":.*/expectations$' "$tmp/args")"
lib graph_office; same "a second time makes no second key" 1 "$(grep -c '/principals$' "$tmp/args")"
echo '{}' > "$tmp/no-list"
! OFFICE_EXPECTS="$tmp/no-list" lib graph_office 2>/dev/null || { echo "FAIL a file that is no list was taken" >&2; exit 1; }
"$here/example-office.sh" "$tmp/office" >/dev/null
! "$here/example-office.sh" "$tmp/office" 2>/dev/null || { echo "FAIL the example was written over a folder" >&2; exit 1; }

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
cp "$here/lib.sh" "$here/backup.sh" "$b/root/scripts/"; cp "$here/../repos.yaml" "$b/root/"; mkdir -p "$b/root/deploy/graph"; cp "$here/../deploy/graph/restore.sql" "$b/root/deploy/graph/"; echo secret-word > "$b/pass"
echo graph > "$b/home/cognee/system/db"; echo text > "$b/home/cognee/data/t"; echo row > "$b/home/assistant/assistant.jsonl"; echo no > "$b/home/cognee/.env"
printf 'COGNEE_HOME=%s\nCOGNEE_PASSWORD=pw-in-env\n' "$b/home/cognee" > "$b/root/.env"
mkdir "$b/root/agents"; echo one > "$b/root/agents/mine.md"; echo how > "$b/root/agents/README.md"
# a stand-in for podman: $b/volume is the graph's volume and what is in it, $b/db says its database runs
cat > "$b/bin/podman" <<STUB
#!/bin/sh
case "\$*" in
  ps\ *) [ ! -e "$b/up" ] || echo substrate-cognee-1 ;;
  volume\ inspect\ substrate_graph-data) [ -e "$b/volume" ] ;;
  volume\ rm\ substrate_graph-data) mv "$b/volume" "$b/removed" ;;
  *\ up\ *\ graph-db) touch "$b/volume" "$b/db" ;;
  *\ rm\ -sf\ graph-db) rm -f "$b/db" ;;
  *\ pg_dumpall\ *) echo 'CREATE ROLE theirs;' ;;
  *\ pg_dump\ *) [ -e "$b/db" ] && cat "$b/volume" ;;
  *\ psql\ *ON_ERROR_STOP*) cat > "$b/reindexed" ;;
  *\ psql\ *) cat > "$b/roles" ;;
  *\ pg_restore\ *) [ ! -e "$b/broken" ] && [ -e "$b/db" ] && cat > "$b/volume" ;;
  *) echo "podman stand-in: \$*" >&2; exit 1 ;;
esac
STUB
printf '#!/bin/sh\nexit 3\n' > "$b/bin/systemctl"; chmod +x "$b/bin/"*
backup() { ( unset ASSISTANT_HOME; SUBSTRATE_ENV_FILE="$b/root/.env" PATH="$b/bin:$PATH" GNUPGHOME="$b/gnupg" BACKUP_PASSPHRASE_FILE="$b/pass" "$b/root/scripts/backup.sh" "$@" ); }
mkdir -m 700 "$b/gnupg"; touch "$b/up"
! backup "$b/out" 2> /dev/null || { echo "FAIL a running stack was backed up" >&2; exit 1; }
rm "$b/up"; backup "$b/out" > /dev/null; file=$(echo "$b"/out/*)
same "one file, for you only" "600 1" "$(stat -c %a "$file") $(find "$b/out" -type f | wc -l)"
! grep -qaF pw-in-env "$file" || { echo "FAIL the backup is not encrypted" >&2; exit 1; }
! backup --restore "$file" 2> /dev/null || { echo "FAIL data was written over" >&2; exit 1; }
mv "$b/home" "$b/was"; mv "$b/root/.env" "$b/env"
mv "$b/root/agents" "$b/agents-was"
backup --restore "$file" > /dev/null
same "your agents are back, and not the how-to" "mine.md one" "$(ls "$b/root/agents") $(cat "$b/root/agents/mine.md")"
echo changed > "$b/root/agents/mine.md"; mv "$b/home" "$b/home-again"
backup --restore "$file" > /dev/null
same "an agent that is there is not written over" changed "$(cat "$b/root/agents/mine.md")"
rm "$b/was/cognee/.env"   # not Cognee's data, so it is not in it
diff -r "$b/was" "$b/home" && cmp "$b/env" "$b/root/.env" || { echo "FAIL not restored as it was" >&2; exit 1; }
same "the folder for copies is gone" "" "$(ls -A "$b/root/.state")"
rm -rf "$b/home"; head -c 300 "$file" > "$b/cut"
! backup --restore "$b/cut" 2> /dev/null && [ ! -e "$b/home" ] || { echo "FAIL half a file was restored" >&2; exit 1; }
# with a graph: its database is dumped through its container and put back into a volume of its own only
backup --restore "$file" > /dev/null; echo graph-rows > "$b/volume"; backup "$b/out" > /dev/null
file2=$(find "$b/out" -type f ! -path "$file")
same "the database is stopped again" no "$([ -e "$b/db" ] && echo yes || echo no)"
mv "$b/home" "$b/home-before-graph"
! backup --restore "$file2" 2> /dev/null && [ ! -e "$b/home" ] || { echo "FAIL a graph was written over" >&2; exit 1; }
mv "$b/volume" "$b/old-volume"; touch "$b/broken"
! backup --restore "$file2" 2> /dev/null && [ ! -e "$b/home" ] && [ ! -e "$b/volume" ] && [ ! -e "$b/db" ] ||
  { echo "FAIL a graph that did not restore left something" >&2; exit 1; }
mv "$b/broken" "$b/mended"; backup --restore "$file2" > /dev/null
same "the graph is back, its roles first, its database stopped" "graph-rows CREATE ROLE theirs; no" \
  "$(cat "$b/volume") $(cat "$b/roles") $([ -e "$b/db" ] && echo yes || echo no)"
cmp "$b/reindexed" "$here/../deploy/graph/restore.sql" || { echo "FAIL pgGraph was not registered again" >&2; exit 1; }
gpgconf --homedir "$b/gnupg" --kill all 2> /dev/null || true
# up.sh against stand-ins: Podman 4.9 makes compose take every running container for changed, so an `up` that neither says
# --no-recreate nor names what changed makes the graph anew at every start
u="$tmp/up"; mkdir -p "$u/root/repos" "$u/bin" "$u/models"
cp -r "$here" "$here/../deploy" "$here/../repos.yaml" "$here/../.env.example" "$u/root/"
for n in graphboard cascode morphogen viewspace; do mkdir -p "$u/root/repos/$n/.git"; done
command git -C "$u/root" init -q; command git -C "$u/root" -c user.name=t -c user.email=t@t commit -q --allow-empty -m one
cat > "$u/bin/podman" <<STUB
#!/bin/sh
echo "\$*" >> "$u/engine"
STUB
printf '#!/bin/sh\nexit 0\n' > "$u/bin/systemctl"; chmod +x "$u/bin/"*
printf '#!/bin/sh\nfor a; do url=$a; done; cat >/dev/null\ncase $url in */principals) echo "{\\"key\\":\\"gk-1\\"}" ;; */login) echo "{\\"access_token\\":\\"t\\"}" ;; */api-keys) echo "{\\"key\\":\\"ck\\"}" ;; *) echo "{}" ;; esac\n' > "$u/bin/curl"
chmod +x "$u/bin/curl"
printf '%s\n' LOCAL_LLM_MODEL=m "MEMORY_MODELS_DIR=$u/models" "COGNEE_HOME=$u/data/cognee" COMPOSE_PROJECT_NAME=mgtest-up \
  ASSISTANT_MEMORY=graph ASSISTANT_NOTES=on > "$u/env"
# XDG_RUNTIME_DIR: no way to your own systemd, should a stand-in be passed over
( unset ASSISTANT_HOME; SUBSTRATE_ENV_FILE="$u/env" PATH="$u/bin:$PATH" XDG_RUNTIME_DIR="$u" sh "$u/root/scripts/up.sh" ) > "$u/said" 2>&1 ||
  { echo "FAIL up.sh against stand-ins:"; cat "$u/said"; exit 1; }
same "Cognee, the graph for its key, and the stack" 3 "$(grep -c ' up -d ' "$u/engine")"
same "no up makes what runs anew" "" "$(grep ' up -d ' "$u/engine" | grep -vE -- ' --no-(recreate|deps)' || true)"
echo "scripts tested"
