#!/bin/sh
# Run a question's trial on Kaggle's two T4 (30 hours a week are free), in a private notebook; see README.md beside this.
#
#   trials/kaggle/push.sh data                              # once: the assistant's image and the look-up questions, as a private dataset
#   trials/kaggle/push.sh try [N]                           # the trial's script on N questions (2), to see that it works there
#   trials/kaggle/push.sh run QUESTION                      # the registered question's one run
#   trials/kaggle/push.sh go-on QUESTION                    # when Kaggle's 12 hours were not enough: the same run, from where it was
#   trials/kaggle/push.sh get QUESTION [2]                  # its run into questions/runs/, once it is there; 2: after go-on
#   trials/kaggle/push.sh status QUESTION                   # none, running, done or failed: for `morphogen maintain`
#
# The commit has to be on GitHub: the job takes the repository from there. MORPHOGEN: the commit of Morphogen whose `questions` runs it.
set -eu
here=$(cd "$(dirname "$0")" && pwd) root=$(cd "$(dirname "$0")/../.." && pwd)
user=${KAGGLE_USER:-$(kaggle config view 2>/dev/null | sed -n 's/^- username: //p')}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# Kaggle refuses a title of more than 50 letters, with a bare "400 Bad Request" (S-371): a longer name is cut, with a sum of all of it at its end,
# and room is left for the -2 of go-on
notebook() {   # QUESTION
  name=substrate-$1
  [ ${#name} -le 48 ] || name=$(printf %.37s "$name" | sed 's/-*$//')-$(printf %s "$name" | cksum | cut -d' ' -f1)
  echo "$name"
}

send() {   # NAME QUESTION ONLY [NOTEBOOK whose output it goes on from]
  commit=$(git -C "$root" rev-parse HEAD)
  [ -n "$(git -C "$root" branch -r --contains "$commit")" ] || { echo "push $commit to GitHub first" >&2; exit 1; }
  sed -e "s/@COMMIT@/$commit/" -e "s/@MORPHOGEN@/${MORPHOGEN:?a commit of Morphogen}/" -e "s/@QUESTION@/$2/" -e "s/@ONLY@/$3/" "$here/job.sh" > "$tmp/job"
  # Kaggle runs Python or R; this one line of it starts the shell
  printf 'import subprocess, sys\nsys.exit(subprocess.run(["bash", "-c", %s]).returncode)\n' "$(jq -Rsa . "$tmp/job")" > "$tmp/run.py"; rm "$tmp/job"
  jq -n --arg id "$user/$1" --arg title "$1" --arg data "$user/substrate-look-up" --arg from "${4:+$user/$4}" '{id: $id, title: $title, code_file: "run.py", language: "python",
    kernel_type: "script", is_private: "true", enable_gpu: "true", enable_internet: "true", dataset_sources: [$data], kernel_sources: ($from | if . == "" then [] else [.] end)}' > "$tmp/kernel-metadata.json"
  kaggle kernels push -p "$tmp" --accelerator NvidiaTeslaT4 -t 42000
}

case ${1:-} in
  data)
    . "$root/scripts/lib.sh"
    image=${LOOKUP_IMAGE:-$("$ENGINE" inspect substrate-morphogen-1 --format '{{.ImageName}}')} c=$("$ENGINE" create "$image")
    "$ENGINE" export "$c" | gzip > "$tmp/morphogen-image.bin"; "$ENGINE" rm "$c" >/dev/null
    tar -C "${LOOKUP_HOME:-$HOME/.local/share/substrate-judge/assistant-lookup}" -czf "$tmp/lookup.bin" corpus practice/cases.json
    jq -n --arg id "$user/substrate-look-up" '{id: $id, title: "substrate look-up", licenses: [{name: "other"}]}' > "$tmp/dataset-metadata.json"
    if kaggle datasets status "$user/substrate-look-up" >/dev/null 2>&1; then kaggle datasets version -p "$tmp" -m "${image##*:}"; else kaggle datasets create -p "$tmp"; fi ;;
  try) send substrate-try "" "${2:-2}" ;;
  run) grep -q '^  registered:' "$root/questions/$2.yaml" || { echo "register $2 first" >&2; exit 1; }; send "$(notebook "$2")" "$2" "" ;;
  go-on) send "$(notebook "$2")-2" "$2" "" "$(notebook "$2")" ;;
  status) said=$(timeout 300 kaggle kernels status "$user/$(notebook "$2")" 2>&1) || true
    case $said in
      *COMPLETE*) echo done ;; *RUNNING*|*QUEUED*|*NEW_SCRIPT*) echo running ;; *ERROR*|*CANCEL*) echo failed ;;
      *404*|*"Not Found"*|*"not found"*|*403*|*ermission*) echo none ;;      # Kaggle says of a notebook that is not there that it is not yours
      *) echo "$said" >&2; exit 1 ;;                       # no answer is not "none": it would be started twice
    esac ;;
  get) mkdir -p "$root/questions/runs"; kaggle kernels output "$user/$(notebook "$2")${3:+-$3}" -p "$tmp" >/dev/null; cp -r "$tmp/runs/$2" "$root/questions/runs/" ;;
  *) sed -n '2,12p' "$0" >&2; exit 2 ;;
esac
