#!/usr/bin/env bash
# One job: Qwen Code as an ACP agent on this script's input and output, in fresh clones of the repositories at the commits
# they are on (what is not committed stays out). When the other side has closed its end and Qwen Code is done, the changes
# go out as one more message, `_changes`: they are taken with git, not from what the model says.
set -eu
export HOME=/tmp/home QWEN_CODE_SYSTEM_SETTINGS_PATH=/tmp/home/settings.json
mkdir -p "$HOME"
cp /coder/settings.json "$HOME/settings.json"
git config --global --add safe.directory '*'
git config --global user.name coder
git config --global user.email coder@localhost
# a dependency on one of these repositories comes from here: there is no internet
git config --global url./repos/repos/cascode/.git.insteadOf https://github.com/OpenReplicant/Cascode.git

repos() { (cd /repos && find . -name .git -prune | sed 's#/\.git$##; s#^\./##' | sort); }   # "." is Substrate, and the first
for r in $(repos); do
  git clone -q --shared "/repos/$r/.git" "/work/$r" >&2
  git -C "/work/$r" rev-parse HEAD > "/tmp/base.$(echo "$r" | tr / _)"
done

who=${PERSON:-the user}
prompt=$(cat /coder/prompt.md)

cd /work
# through pipes: with the connection itself as its input and output, Node closes both ways when its input ends.
# tee, not cat: BusyBox's cat passes nothing on from a socket until that ends
qwen --acp --approval-mode yolo --append-system-prompt "${prompt//\{person\}/"$who"}" < <(tee) | tee || true

for r in $(repos); do
  base=$(cat "/tmp/base.$(echo "$r" | tr / _)")
  git -C "/work/$r" add -A >&2 && git -C "/work/$r" diff --cached --no-ext-diff --no-textconv --binary "$base" > /tmp/patch || continue
  [ -s /tmp/patch ] || continue
  jq -Rsc --arg repository "$r" --arg base "$base" '{repository: $repository, base: $base, patch: .}' /tmp/patch
done | jq -sc '{jsonrpc: "2.0", method: "_changes", params: {changes: .}}'
