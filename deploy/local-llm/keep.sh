#!/bin/sh
# Reads the chat model's file back into memory when other programs have pushed it out, so that the next answer does not wait for the disk (S-350).
# llama.cpp maps the file, and the experts are used from there; what was pushed out comes back in small pieces while somebody waits.
#
#   keep.sh FILE
#
# KEEP_SHARE: below so many hundredths of the file it is read (80: about a sixth of it is on the GPU, and is not missed; 0: never). KEEP_EVERY: seconds
# between two looks (15). It is read only when all of it fits into memory that is to be had, with KEEP_SPARE MB to spare (1024): it does not fight a program
# that wants the memory now. When it did not stay all the same, it waits twice as long each time, up to KEEP_MOST seconds (900).
# KEEP_WHILE: an address that has to answer, the server's health: a model that nobody serves is left alone (empty: always).
set -eu
file=${1:-} share=${KEEP_SHARE:-80} every=${KEEP_EVERY:-15} most=${KEEP_MOST:-900} spare=${KEEP_SPARE:-1024} while=${KEEP_WHILE:-}
trap 'exit 0' TERM INT
rest() { sleep "$1" & wait $! || true; }
[ -n "$file" ] && [ "$share" -gt 0 ] || { echo "nothing to keep in memory"; while :; do rest 86400; done; }
[ -r "$file" ] || { echo "no model at $file" >&2; exit 1; }
size=$(stat -L -c %s "$file") wait=$every
held() { echo $(($(fincore -bnr -o RES "$file") * 100 / size)); }
fits() { [ "$(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo)" -ge $((size / 1048576 + spare)) ]; }
while :; do
  before=$(held)
  if [ "$before" -ge "$share" ]; then
    wait=$every
  elif fits && { [ -z "$while" ] || wget -q -T 5 -O /dev/null "$while"; }; then
    began=$(date +%s)
    cat "$file" > /dev/null
    after=$(held)
    echo "$(date -u +%FT%TZ) $before % of the model was in memory; read it in $(($(date +%s) - began)) s, now $after %"
    if [ "$after" -lt "$share" ]; then wait=$((wait * 2)); [ "$wait" -le "$most" ] || wait=$most; else wait=$every; fi
  fi
  rest "$wait"
done
