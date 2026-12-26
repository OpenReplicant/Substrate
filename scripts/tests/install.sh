#!/bin/sh
# The shortest true install (S-373): a fresh clone of what is committed here, scripts/up.sh, one question answered, a backup,
# everything removed, the backup put back, and scripts/down.sh. The model is a stand-in (stand_in.sh), in a container. It downloads and builds every image, so it is
# not part of scripts/test.sh; .github/workflows/install.yml runs it. It has a compose project, ports and folders of its
# own, and removes its containers and volumes at the end; the images stay. Needs git, curl, jq and Docker or Podman.
#
#   sh scripts/tests/install.sh [docker|podman]     # INSTALL_PORTS: the first two digits of its ports (18)
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
engine=${1:-docker}
p=${INSTALL_PORTS:-18}
project=install-test
alpine=docker.io/library/alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f

[ -z "$("$engine" ps -aq --filter label=com.docker.compose.project="$project")" ] &&
  ! "$engine" volume inspect "${project}_graph-data" >/dev/null 2>&1 ||
  { echo "$0: there is a project $project here already; remove it first" >&2; exit 1; }
tmp=$(mktemp -d)
git clone -q "$here" "$tmp/Substrate"
cd "$tmp/Substrate"

# nothing of the caller's environment may choose another engine, project, .env or data folder
unset SUBSTRATE_ENV_FILE ASSISTANT_HOME OFFICE_DIR ASSISTANT_WEB MORPHOGEN_ON MORPHOGEN_MAINTAIN MEMORY_MODELS_DIR
export CONTAINER_ENGINE="$engine" COMPOSE_PROJECT_NAME="$project"
ok=
end() {
  [ -n "$ok" ] || { "$engine" ps -a --filter label=com.docker.compose.project="$project" >&2 || true
    "$engine" compose --env-file .env -f deploy/compose.yaml --profile '*' logs --tail 40 >&2 || true; }
  echo yes | sh scripts/down.sh --volumes >/dev/null 2>&1 || true
  "$engine" rm -f "$project-stand-in" >/dev/null 2>&1 || true
  cd /; rm -rf "$tmp"
}
trap end EXIT
trap 'exit 1' INT TERM

"$engine" run -d --name "$project-stand-in" -p "127.0.0.1:${p}400:8000" -v "$PWD/scripts/tests/stand_in.sh:/stand_in.sh:ro" "$alpine" \
  sh -c 'apk add -q socat jq && exec socat TCP-LISTEN:8000,fork,reuseaddr EXEC:"sh /stand_in.sh"' >/dev/null
i=0; until curl -sf -o /dev/null "http://127.0.0.1:${p}400/v1/models"; do
  i=$((i + 1)); [ "$i" -lt 60 ] || { "$engine" logs "$project-stand-in" >&2; echo "$0: the stand-in model does not answer" >&2; exit 1; }
  sleep 1
done

# as docs/start.md says: the first run makes .env and says what is missing; set that and run it again
! sh scripts/up.sh || { echo "$0: up.sh started with no model named" >&2; exit 1; }
cat >> .env <<SET
LOCAL_LLM_URL=http://127.0.0.1:${p}400
LOCAL_LLM_URL_MODEL=stand-in
ASSISTANT_HOME=$tmp/assistant
GATEWAY_PORT=${p}090
ASSISTANT_PORT=${p}092
PAGE_PORT=${p}322
DESKTOP_PORT=${p}100
DESKTOP_SANDBOX_PORT=${p}101
DESKTOP_CHAT_PORT=${p}111
DESKTOP_LAB_PORT=${p}112
DESKTOP_GRAPH_PORT=${p}121
DESKTOP_GATEWAY_PORT=${p}122
GRAPH_PORT=${p}120
SET
sh scripts/up.sh

answer=$(scripts/assistant.sh "Are you there?")
[ "$answer" = "The stand-in model answers." ] || { echo "$0: the assistant answered: $answer" >&2; exit 1; }
[ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${p}100/")" = 401 ] || { echo "$0: the desktop does not ask who you are" >&2; exit 1; }
printf 'user = "owner:%s"\n' "$(sed -n 's/^DESKTOP_PASSWORD=//p' .env)" |
  curl -sf -o /dev/null -K - "http://127.0.0.1:${p}100/" || { echo "$0: the desktop does not take the password in .env" >&2; exit 1; }
page=$(printf 'user = "owner:%s"\n' "$(sed -n 's/^DESKTOP_PASSWORD=//p' .env)" | curl -sfL -K - "http://127.0.0.1:${p}111/")
case $page in *"Waiting for your yes"*) ;; *) echo "$0: the first page is not Today" >&2; exit 1 ;; esac

# a backup, everything gone, and back (S-389): what was said is in the graph again
turns() { "$engine" exec "$project-graph-db-1" psql -h 127.0.0.1 -U postgres -Atc "select count(*) from graphboard.node where type = 'Turn'" </dev/null; }
i=0; until [ "$(turns)" -gt 0 ]; do i=$((i + 1)); [ "$i" -lt 30 ] || { echo "$0: what was said did not get into the graph" >&2; exit 1; }; sleep 1; done
said=$(turns)
sh scripts/down.sh
mkdir "$tmp/backup"; echo a-made-up-passphrase > "$tmp/passphrase"; export BACKUP_PASSPHRASE_FILE="$tmp/passphrase"
bash scripts/backup.sh "$tmp/backup"
echo yes | sh scripts/down.sh --volumes >/dev/null
rm -rf "$tmp/assistant"; mv .env "$tmp/env-was"
COMPOSE_PROJECT_NAME="$project" bash scripts/backup.sh --restore "$tmp"/backup/*.gpg
cmp .env "$tmp/env-was" || { echo "$0: the settings came back changed" >&2; exit 1; }
sh scripts/up.sh
[ "$(turns)" = "$said" ] || { echo "$0: $said turns went into the backup, and $(turns) came back" >&2; exit 1; }

# an update to a newer version, which is this one with a line more, and the graph of its copy put back
git clone -q . "$tmp/newer"; echo >> "$tmp/newer/README.md"
git -C "$tmp/newer" -c user.name=t -c user.email=t@localhost commit -qam newer
git remote set-url origin "$tmp/newer"; git fetch -q; git switch -q -C main; git branch -q -u "origin/$(git -C "$tmp/newer" branch --show-current)"
XDG_DATA_HOME="$tmp/data" sh scripts/update.sh
copy=$(ls -d "$tmp"/data/substrate/before-update/*)
echo yes | sh scripts/update.sh --graph "$copy"
sh scripts/up.sh
[ "$(turns)" = "$said" ] || { echo "$0: $said turns were in the graph before the update, and $(turns) after its copy was put back" >&2; exit 1; }
sh scripts/down.sh
ok=1
echo "installed, asked, answered, backed up, removed, restored and stopped with $engine"
