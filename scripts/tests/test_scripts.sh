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
same "what you provide is not made" "" "$(lib 'env_value NVIDIA_API_KEY')"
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
words=$(cd "$here/.." && ls deploy/assistant/prompt.md deploy/assistant/notes.md deploy/assistant/office.md deploy/assistant/projects.md deploy/assistant/settings.json deploy/coder/prompt.md)
for f in $words; do
  ! grep -qw Pete "$here/../$f" || { echo "FAIL $f names Pete: write {person}" >&2; exit 1; }
  for mark in $(grep -oE '\{[A-Za-z]+\}' "$here/../$f" | sort -u); do
    case $mark in '{person}' | '{Person}' | '{built}' | '{projects}') ;;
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
same "with no embedder, only the assistant gets the board" 1 "$(grep -c '"board":"conversations".*"level":"write".*/access$' "$tmp/args")"
: > "$tmp/args"; MEMORY_MODELS_DIR="$tmp" lib graph_assistant
same "the assistant's key is kept" gk-1 "$(lib 'env_value GRAPH_ASSISTANT_KEY')"
same "it may write what was said, and so may what gives it vectors" 2 "$(grep -c '"board":"conversations".*"level":"write".*/access$' "$tmp/args")"
grep -qF -e "$(lib 'env_value GRAPH_OWNER_KEY')" "$tmp/sent" || { echo "FAIL the graph was asked without its owner's key" >&2; exit 1; }
! grep -qF -e "$(lib 'env_value GRAPH_OWNER_KEY')" "$tmp/args" || { echo "FAIL the graph's key was an argument of curl" >&2; exit 1; }

# notes about the person: the assistant only reads that board, and what it proposes waits
: > "$tmp/args"; : > "$tmp/sent"; lib graph_notes
same "the assistant only reads the board of notes" 1 "$(grep -c '"board":"people","principal":"assistant","level":"read"' "$tmp/args")"
same "a note waits for a yes" 1 "$(grep -c '"action":"note about them","ask":"agents","propose":"read".*/allow$' "$tmp/args")"

# the projects: the assistant only reads them, and each of the four things that it may propose waits
: > "$tmp/args"; : > "$tmp/sent"; lib 'graph_projects "website, Shop"'
same "the projects are named" 1 "$(grep -c '"key":"website","name":"website"},{"type":"Project","key":"shop","name":"Shop"' "$tmp/args")"
lib 'graph_projects "Ann/Web.site"'
same "a repository is known by its name alone" 1 "$(grep -c '"key":"web.site","name":"Web.site"' "$tmp/args")"
: > "$tmp/args"; lib 'graph_projects "website, Shop"'
same "the assistant only reads the projects" 1 "$(grep -c '"board":"projects","principal":"assistant","level":"read"' "$tmp/args")"
same "a to-do waits for a yes" 4 "$(grep -c '"board":"projects","action":.*"ask":"agents","propose":"read".*/allow$' "$tmp/args")"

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
b="$tmp/b"; mkdir -p "$b/root/scripts" "$b/out" "$b/home/assistant" "$b/bin"
cp "$here/lib.sh" "$here/backup.sh" "$b/root/scripts/"; cp "$here/../repos.yaml" "$b/root/"; echo secret-word > "$b/pass"
echo row > "$b/home/assistant/assistant.jsonl"
printf 'ASSISTANT_HOME=%s\nGRAPH_DB_PASSWORD=pw-in-env\n' "$b/home/assistant" > "$b/root/.env"
mkdir "$b/root/agents"; echo one > "$b/root/agents/mine.md"; echo how > "$b/root/agents/README.md"
# a stand-in for podman: $b/volume is the graph's volume and what is in it, $b/db says its database runs
cat > "$b/bin/podman" <<STUB
#!/bin/sh
case "\$*" in
  ps\ *) [ ! -e "$b/up" ] || echo substrate-graph-1 ;;
  volume\ inspect\ substrate_graph-data) [ -e "$b/volume" ] ;;
  volume\ rm\ substrate_graph-data) mv "$b/volume" "$b/removed" ;;
  *\ up\ *\ graph-db) touch "$b/volume" "$b/db" ;;
  *\ rm\ -sf\ graph-db) rm -f "$b/db" ;;
  *\ pg_dumpall\ *) echo 'CREATE ROLE theirs;' ;;
  *\ pg_dump\ *) [ -e "$b/db" ] && cat "$b/volume" ;;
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
gpgconf --homedir "$b/gnupg" --kill all 2> /dev/null || true
# setup.sh: asks, tries the model, and writes only what answered. The key is neither shown nor an argument
q="$tmp/setup"; mkdir -p "$q/scripts" "$q/bin" "$q/deploy" "$q/models"; cp "$here/lib.sh" "$here/setup.sh" "$here/settings.sh" "$q/scripts/"; cp "$here/../.env.example" "$q/"; : > "$q/deploy/secrets.txt"
cat > "$q/bin/curl" <<'STUB'
#!/bin/sh
for a; do url=$a; done
echo "$*" >> "$SETUP/args"; sent=$(cat); printf '%s\n' "$sent" >> "$SETUP/sent"
case $url in
  *:11434/v1/models | https://api.example.com/v1/models) printf '{"data":[{"id":"m-one"},{"id":"m-two"}]}\n200' ;;
  */chat/completions) case $sent in *m-two*) printf '{"choices":[{"message":{"content":"mild"}}]}\n200' ;; *no-such*) printf '{"error":{"message":"no model"}}\n404' ;;
    *) printf '{"choices":[{"message":{"tool_calls":[{"function":{"name":"weather"}}]}}]}\n200' ;; esac ;;
  *) exit 7 ;;
esac
STUB
chmod +x "$q/bin/curl"
setup() { printf '%s\n' "$@" | SETUP="$q" SUBSTRATE_ENV_FILE="$q/env" PATH="$q/bin:$PATH" sh "$q/scripts/setup.sh" > "$q/said" 2>&1; }
in_env() { SUBSTRATE_ENV_FILE="$q/env" sh -c '. "$0"; env_value "$1"' "$q/scripts/lib.sh" "$1"; }
setup Ann 1 "" "" m-one || { cat "$q/said"; exit 1; }
same "the server that runs here is found" http://127.0.0.1:11434 "$(in_env LOCAL_LLM_URL)"
same "the model and the name are kept" "m-one Ann" "$(in_env LOCAL_LLM_URL_MODEL) $(in_env PERSON)"
same ".env is yours alone" 600 "$(stat -c %a "$q/env")"
cp "$q/env" "$q/before"
! setup Ann 1 "" "" no-such || { echo "FAIL a model that does not answer was taken" >&2; exit 1; }
! setup Ann 1 "" "" m-two no || { echo "FAIL a model that calls no tool was taken unasked" >&2; exit 1; }
! setup Ann 2 http://api.example.com k m-one || { echo "FAIL a key would go out without https" >&2; exit 1; }
! setup Ann 3 "$q/models" none.gguf || { echo "FAIL a file that is not there was taken" >&2; exit 1; }
cmp "$q/before" "$q/env" || { echo "FAIL what did not work was written" >&2; exit 1; }
setup Ann 2 https://api.example.com/v1 sk-made-up m-one || { cat "$q/said"; exit 1; }
same "a hosted one, with your word for it" "https://api.example.com sk-made-up api.example.com" "$(in_env LOCAL_LLM_URL) $(in_env LOCAL_LLM_URL_KEY) $(in_env LOCAL_LLM_URL_TRUST)"
grep -q sk-made-up "$q/sent" && ! grep -q sk-made-up "$q/args" "$q/said" || { echo "FAIL the key was shown, or not sent" >&2; exit 1; }
touch "$q/models/a.gguf"; setup "" 3 "$q/models" a.gguf || { cat "$q/said"; exit 1; }
same "a file takes the place of the server, and its key goes" "a.gguf||" "$(in_env LOCAL_LLM_MODEL)|$(in_env LOCAL_LLM_URL)|$(in_env LOCAL_LLM_URL_KEY)"

# update.sh: the new version, a copy of what is yours first, and back again when it does not start
n="$tmp/new"; mkdir -p "$n/from/scripts" "$n/from/deploy/gateway" "$n/bin" "$n/data/assistant"
cp "$here/lib.sh" "$here/update.sh" "$n/from/scripts/"
# up.sh notes the version and changes .env, as a new setting does; one that is broken fails
printf '#!/bin/sh\necho "up $(cat version) $*" >> "%s/ran"\necho NEW=1 >> "$SUBSTRATE_ENV_FILE"\n[ "$(cat version)" != broken ]\n' "$n" > "$n/from/scripts/up.sh"
printf '#!/bin/sh\necho down >> "%s/ran"\n' "$n" > "$n/from/scripts/down.sh"
printf '#!/bin/sh\ncase "$*" in *" ps "*) echo 1 ;; *pg_dumpall*) echo ROLES ;; *pg_dump*) echo DUMP ;; esac\n' > "$n/bin/podman"; chmod +x "$n/bin/podman"
made() { echo "$1" > "$n/from/version"; command git -C "$n/from" add -A; command git -C "$n/from" -c user.name=t -c user.email=t@t commit -qm "version $1"; }
command git -C "$n/from" init -q -b main; made one; command git clone -q "$n/from" "$n/root"
echo l1 > "$n/data/assistant/assistant.jsonl"; printf '%s\n' "ASSISTANT_HOME=$n/data/assistant" CONTAINER_ENGINE=podman > "$n/env"; cp "$n/env" "$n/env-one"
update() { ( unset ASSISTANT_HOME; : > "$n/ran"; SUBSTRATE_ENV_FILE="$n/env" XDG_DATA_HOME="$n/data" PATH="$n/bin:$PATH" sh "$n/root/scripts/update.sh" "$@" ) > "$n/said" 2>&1; }
update; same "nothing new, nothing done" "nothing is new" "$(cat "$n/said" "$n/ran")"
made two; update graph || { cat "$n/said"; exit 1; }
same "the new version is started, with the same services" "up two graph" "$(cat "$n/ran")"
grep -q '^- version two$' "$n/said" || { echo "FAIL what is new is not told" >&2; exit 1; }
copy=$(ls -d "$n"/data/substrate/before-update/*)
same "a copy of the graph, the ledger and .env first" "DUMP l1 " "$(cat "$copy/graph.dump" "$copy/assistant.jsonl" | tr '\n' ' ')"
cmp "$copy/env" "$n/env-one"
same "the copy is yours alone" 700 "$(stat -c %a "$copy")"
cp "$n/env" "$n/env-two"; echo x > "$n/from/deploy/gateway/config.json"; made broken
! update || { echo "FAIL a version that does not start was called up to date" >&2; exit 1; }
same "a version that does not start is taken back" "down up broken  down up two  " "$(tr '\n' ' ' < "$n/ran")"
same "with its files" two "$(cat "$n/root/version")"
same "and what it did to .env" "$(cat "$n/env-two"; echo NEW=1)" "$(cat "$n/env")"
made three; echo mine > "$n/root/version"
! update || { echo "FAIL a file of yours was written over" >&2; exit 1; }
same "a file that you changed is kept, and nothing is started" mine "$(cat "$n/root/version" "$n/ran")"
command git -C "$n/root" checkout -q version; command git -C "$n/root" -c user.name=t -c user.email=t@t commit -q --allow-empty -m mine
! update || { echo "FAIL commits of your own were passed over" >&2; exit 1; }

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
printf '#!/bin/sh\nfor a; do url=$a; done; cat >/dev/null\ncase $url in */principals) echo "{\\"key\\":\\"gk-1\\"}" ;; *) echo "{}" ;; esac\n' > "$u/bin/curl"
chmod +x "$u/bin/curl"
# stand-ins for the GPU, its libraries, the models and the list of ports
mkdir -p "$u/dev" "$u/lib" "$u/models/qwen3-embedding-0.6b"
touch "$u/dev/nvidia0" "$u/dev/nvidia-uvm" "$u/lib/libcuda.so.1" "$u/lib/libnvidia-ml.so.1" "$u/lib/libnvidia-ptxjitcompiler.so.1" \
  "$u/models/m" "$u/models/qwen3-embedding-0.6b/Qwen3-Embedding-0.6B-Q8_0.gguf"
printf '#!/bin/sh\ncat "%s" 2>/dev/null\n' "$u/listening" > "$u/bin/ss"; chmod +x "$u/bin/ss"
# XDG_RUNTIME_DIR: no way to your own systemd, should a stand-in be passed over
up() { ( unset ASSISTANT_HOME; : > "$u/engine"; SUBSTRATE_DEV="$u/dev" SUBSTRATE_ENV_FILE="$u/env" PATH="$u/bin:$PATH" XDG_RUNTIME_DIR="$u" sh "$u/root/scripts/up.sh" "$@" ) > "$u/said" 2>&1; }
ups() { up || { echo "FAIL up.sh against stand-ins:"; cat "$u/said"; exit 1; }; }
with() { printf '%s\n' "NVIDIA_LIB_DIR=$u/lib" "ASSISTANT_HOME=$u/data/assistant" COMPOSE_PROJECT_NAME=mgtest-up "$@" > "$u/env"; }
started() { grep ' up -d ' "$u/engine" | tail -1; }
has() { grep -qe "$2" "$u/$1" || { echo "FAIL $3"; cat "$u/$1"; exit 1; }; }
hasnt() { ! grep -qe "$2" "$u/$1" || { echo "FAIL $3"; cat "$u/$1"; exit 1; }; }

with LOCAL_LLM_MODELS_DIR="$u/models" LOCAL_LLM_MODEL=m "MEMORY_MODELS_DIR=$u/models" ASSISTANT_NOTES=on
ups
same "the graph for its key, and the stack" 2 "$(grep -c ' up -d ' "$u/engine")"
same "no up makes what runs anew" "" "$(grep ' up -d ' "$u/engine" | grep -vE -- ' --no-(recreate|deps)' || true)"
for p in llama embedder; do started | grep -q -- "--profile $p " || { echo "FAIL profile $p is not started"; exit 1; }; done
! started | grep -q -- '--profile grader ' || { echo "FAIL a grader is started that nobody named"; exit 1; }
touch "$u/models/small.gguf"; echo GRADER_MODEL=small.gguf >> "$u/env"
ups
started | grep -q -- '--profile grader ' || { echo "FAIL the grader is not started"; exit 1; }

# everything that is missing, at once, and nothing started
rm "$u/dev/nvidia0"; echo 'LISTEN 0 1 127.0.0.1:8100 0.0.0.0:*' > "$u/listening"
with MEMORY_MODELS_DIR=/nonexistent OFFICE_DIR=/nonexistent GRADER_MODEL=none.gguf
! up || { echo "FAIL a start with nothing set was taken"; exit 1; }
for t in 'name a model' 'no embedder at' 'no grader at' 'no NVIDIA GPU' 'OFFICE_DIR is not a folder' 'port 8100 is in use'; do
  has said "$t" "not told: $t"
done
hasnt engine ' up -d \| rm ' "something was changed before all was checked"
: > "$u/listening"

# a model that leaves the card when nobody uses it: asked through Morphogen, and started again by nobody else
touch "$u/dev/nvidia0"
with LOCAL_LLM_MODELS_DIR="$u/models" LOCAL_LLM_MODEL=m LOCAL_LLM_IDLE_MIN=30 CODER_MODEL=local-llm/other
! up || { echo "FAIL turns were taken without Podman's socket"; exit 1; }
has said "needs Podman's socket" "the socket is not named"
# any socket of this machine stands in for Podman's: it is only looked at
mkdir -p "$u/podman"; ln -s "$(find /run -type s 2>/dev/null | head -1)" "$u/podman/podman.sock"
ups
started | grep -q -- '--profile engine ' || { echo "FAIL the filter before Podman is not started"; exit 1; }
same "the gateway asks through Morphogen, and names the models" 'http://morphogen:4320/use/local-llm other,qwen4-35b-a3b' \
  "$(jq -r '.providers["local-llm"] | [.network_config.base_url, (.keys[0].models | join(","))] | join(" ")' "$u"/root/.state/gateway-*.json)"
# containers of your own that share the card: the filter lets those through too, and no name that is a pattern
mkdir -p "$u/services"
echo '{"container": "pictures-1", "url": "http://pictures-1:8080", "card": 0.6}' > "$u/services/pictures.json"
same "the filter lets the containers of services/ through" pictures-1 "$(ROOT=$u; . scripts/lib.sh >/dev/null 2>&1; ROOT=$u service_containers)"
echo '{"container": ".*"}' > "$u/services/all.json"
! (ROOT=$u; . scripts/lib.sh; ROOT=$u service_containers) >/dev/null 2>&1 || { echo "FAIL a pattern was taken for a container's name"; exit 1; }
rm -r "$u/services"
echo MORPHOGEN_ON=host >> "$u/env"
! up || { echo "FAIL turns were taken with Morphogen on the host"; exit 1; }
has said 'needs Morphogen in its container' "not told what it needs"
with LOCAL_LLM_MODELS_DIR="$u/models" LOCAL_LLM_MODEL=m LOCAL_LLM_IDLE_MIN=soon
! up || { echo "FAIL a wrong number of minutes was taken"; exit 1; }
with LOCAL_LLM_MODELS_DIR="$u/models" LOCAL_LLM_MODEL=m
ups
! started | grep -q -- '--profile engine ' || { echo "FAIL the filter is started when it is off"; exit 1; }
has engine '--profile engine rm -sf engine' "off is not off"
rm -rf "$u/podman" "$u/dev/nvidia0"

# a model server that is there already: no GPU, no llama.cpp; the way to it, and the gateway told where
with LOCAL_LLM_URL=http://127.0.0.1:11434/v1 LOCAL_LLM_URL_MODEL=small LOCAL_LLM_URL_KEY=very-secret
ups
started | grep -q -- '--profile llm-here ' || { echo "FAIL no relay for a server on this machine"; exit 1; }
! started | grep -qE -- '--profile (llama|embedder) ' || { echo "FAIL more was started than a server elsewhere needs"; exit 1; }
made=$(echo "$u"/root/.state/gateway-*.json)
same "the gateway's way to it, and the model's names there" 'http://llm.internal:8080 small env.LOCAL_LLM_URL_KEY' \
  "$(jq -r '.providers["local-llm"] | [.network_config.base_url, .keys[0].aliases["qwen4-35b-a3b"], .keys[0].value] | join(" ")' "$made")"
hasnt said very-secret "the key was printed"; hasnt engine very-secret "the key was an argument"
! grep -rq very-secret "$u/root/.state" || { echo "FAIL the key is in a file of the repository"; exit 1; }
has said 'is sent there' "where the messages go is not said"
with LOCAL_LLM_URL=http://192.168.1.20:8000 LOCAL_LLM_URL_MODEL=small
ups
same "a private address is asked directly" 'http://192.168.1.20:8000 no-key' \
  "$(jq -r '.providers["local-llm"] | [.network_config.base_url, .keys[0].value] | join(" ")' "$u"/root/.state/gateway-*.json)"
with LOCAL_LLM_URL=https://api.example.com/v1 LOCAL_LLM_URL_MODEL=small
! up || { echo "FAIL an address outside was taken without the word"; exit 1; }
has said 'LOCAL_LLM_URL_TRUST=api.example.com' "the word is not named"
echo LOCAL_LLM_URL_TRUST=api.example.com >> "$u/env"; ups

# which addresses count as this machine, a private network or outside
kind() { lib "llm_address '$1' '${2:-}'" | cut -d' ' -f1; }
for a in http://localhost:1 'http://[::1]:1' http://127.0.0.1 http://host.containers.internal:1; do same "$a" here "$(kind "$a")"; done
for a in http://10.1.2.3 http://172.16.0.1 http://172.31.255.1:80 http://192.168.0.1 'http://[fd12::1]:8'; do same "$a" private "$(kind "$a")"; done
for a in http://172.32.0.1 http://8.8.8.8 http://127.0.0.1.example.com http://10.1 http://010.0.0.1 http://gpu.lan \
  'http://10.0.0.1\@example.com' http://u:p@10.0.0.1 'http://[fd12::1].example.com' ftp://10.0.0.1; do
  ! lib "llm_address '$a' ''" >/dev/null || { echo "FAIL $a was taken"; exit 1; }
done
! lib "llm_address http://api.example.com api.example.com" >/dev/null || { echo "FAIL plain http outside was taken"; exit 1; }

# Docker (S-373): containers that work on your files are given your user, its `ps` is asked for labels as it can give them, and the
# gateway's log volume gets the gateway's user before the gateway starts
cat > "$u/bin/docker" <<STUB
#!/bin/sh
echo "\$* [\${SUBSTRATE_USER-unset} \${SUBSTRATE_USERNS-unset} \${SUBSTRATE_OFFICE_USERNS-unset}]" >> "$u/engine"
case "\$*" in *'config --images gateway'*) echo gateway-image ;; 'volume inspect'*) exit 1 ;; esac
STUB
cp "$u/bin/docker" "$u/bin/podman"; chmod +x "$u/bin/docker" "$u/bin/podman"
with CONTAINER_ENGINE=docker LOCAL_LLM_URL=http://127.0.0.1:11434 LOCAL_LLM_URL_MODEL=small
ups
has engine "^ps -a .*{{\.Label \"com\.docker\.compose\.service\"}}" "Docker's ps was asked as Podman's is"
has engine "up -d .*\[$(id -u):$(id -g)  \]\$" "Docker was not given your user"
same "the log volume is made and given to the gateway's user before the stack starts" "volume run up" \
  "$(awk '/^volume create .*_gateway-logs/ { print "volume" } /^run .*_gateway-logs:\/app\/data .*gateway-image/ { print "run" }
    / up -d --wait --remove-orphans/ && !/ graph \[/ { print "up" }' "$u/engine" | paste -sd' ')"
with CONTAINER_ENGINE=podman LOCAL_LLM_URL=http://127.0.0.1:11434 LOCAL_LLM_URL_MODEL=small
ups
has engine "up -d .*\[unset unset unset\]$" "Podman was given what is Docker's"
hasnt engine '^volume create' "Podman's volumes were touched"

# the first .env says docker where there is Docker and no Podman
n="$tmp/first"; mkdir -p "$n/bin"
for c in sh install chmod sed awk grep head base64 od tr mkdir cp mv cat tail dirname basename realpath; do ln -s "$(command -v $c)" "$n/bin/$c"; done
ln -s "$u/bin/docker" "$n/bin/docker"
env -u CONTAINER_ENGINE PATH="$n/bin" SUBSTRATE_ENV_FILE="$n/.env" sh "$here/settings.sh" > "$n/said"
same "the first .env on a machine with Docker alone" CONTAINER_ENGINE=docker "$(grep '^CONTAINER_ENGINE=' "$n/.env")"
rm "$n/.env"; ln -s "$u/bin/docker" "$n/bin/podman"
env -u CONTAINER_ENGINE PATH="$n/bin" SUBSTRATE_ENV_FILE="$n/.env" sh "$here/settings.sh" > "$n/said"
same "and with Podman there, Podman" CONTAINER_ENGINE=podman "$(grep '^CONTAINER_ENGINE=' "$n/.env")"

# an .env from when Cognee could be the memory: the ledger stays where it was, and it is said how what was said gets into the graph
o="$tmp/old"; mkdir -p "$o"
printf '%s\n' COGNEE_API_KEY=ck "COGNEE_HOME=$o/data/cognee" > "$o/.env"; env -u ASSISTANT_HOME SUBSTRATE_ENV_FILE="$o/.env" sh "$here/settings.sh" > "$o/said"
same "its ledger is where it was" "ASSISTANT_HOME=$o/data/assistant" "$(grep '^ASSISTANT_HOME=' "$o/.env")"
grep -q 'graph-load.sh log' "$o/said" || { echo "FAIL not told how the memory moves"; cat "$o/said"; exit 1; }
! grep -q '=ck' "$o/said" || { echo "FAIL a key was shown"; exit 1; }
printf '%s\n' COGNEE_API_KEY=ck ASSISTANT_MEMORY=graph > "$o/.env"; env -u ASSISTANT_HOME SUBSTRATE_ENV_FILE="$o/.env" sh "$here/settings.sh" > "$o/said"
! grep -q 'graph-load.sh log' "$o/said" || { echo "FAIL told to move what is in the graph already"; exit 1; }
echo "scripts tested"
