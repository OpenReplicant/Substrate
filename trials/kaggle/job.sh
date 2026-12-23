# Runs on Kaggle (2 T4), as root and without containers; push.sh sends it there with the settings below filled in.
# The chat model on the same llama.cpp build as here, the assistant from its own image, and a question's trial, run by Morphogen's `questions run`.
set -eu
commit=@COMMIT@ morphogen=@MORPHOGEN@ question=@QUESTION@ only=@ONLY@
work=/kaggle/tmp out=/kaggle/working; mkdir -p "$work/models" "$work/llama" "$work/image"; cd "$work"
say() { echo "[$SECONDS s] $*"; }
SECONDS=0
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv; free -g | sed -n 2p; df -h "$work" | tail -1
command -v jq >/dev/null || { apt-get update -qq && apt-get install -y -qq jq; } >/dev/null

# the model, by revision and checksum (S-288)
hf=https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF/resolve/4facfd43a2c7e86ceca5197a7a20f86cee0939b5
model=Qwen4-35B-A3B-Uncensored-AD-IQ3_S
part() { curl -sSfL --retry 5 -o "models/$1" "$hf/$1"; echo "$2  models/$1" | sha256sum -c -; }
part "$model-00001-of-00002.gguf" 62aff77b4b3e26b23c6e1e50c3e9eb6f185585a4b9d5f2361789377de966d0dc & one=$!
part "$model-00002-of-00002.gguf" 49b857ad091ade192fedea77effbb613853803ec78cfef2a021d0502106ad089 & two=$!

# llama.cpp: the image compose runs, server-cuda12-b12973, layer by layer; each is checked against its digest
reg=https://ghcr.io/v2/ggml-org/llama.cpp
token=$(curl -sf 'https://ghcr.io/token?scope=repository:ggml-org/llama.cpp:pull' | jq -r .token)
get() { curl -sSfL --retry 5 -H "Authorization: Bearer $token" -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' "$@"; }
get "$reg/manifests/sha256:faf5556af657435c12e26f383b49853bd85466859b8a122eb514898a6992d81f" | jq -r '.layers[] | select(.size > 1000) | .digest' > layers
while read -r d; do get -o layer "$reg/blobs/$d"; echo "${d#sha256:}  layer" | sha256sum -c --quiet -; tar -xf layer -C llama --exclude='.wh.*' --exclude='dev/*'; rm layer; done < layers
# its loader and libraries come from its image, by their real folder (/usr/local/cuda is a link that would lead to Kaggle's own); the driver's are Kaggle's
l=$work/llama; driver=$(dirname "$(find /usr/local/nvidia /usr/lib/x86_64-linux-gnu /usr/lib64 -name 'libcuda.so.1' 2>/dev/null | head -1)")
# called in a shell of its own: it takes that one's place
llama() { cd "$l/app"; exec "$l/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" \
  --library-path "$l/app:$l/usr/lib/x86_64-linux-gnu:$l/usr/local/cuda-12.8/targets/x86_64-linux/lib:$driver" "$@"; }
say "llama.cpp unpacked, the driver is in $driver"
# without its GPU part the server would run on the processor and say nothing
( llama ./llama-server --list-devices ) 2>&1 | tee devices; [ "$(grep -c 'CUDA[01]:' devices)" = 2 ] || { ( llama --list ./libggml-cuda.so ) | grep 'not found' || true; say "it does not see both GPUs"; exit 1; }

# the assistant's image, the frozen files and the questions: a private dataset (push.sh)
data=$(dirname "$(find /kaggle/input -name lookup.bin | head -1)")
tar -xzf "$data/morphogen-image.bin" -C image; mkdir -p home; tar -xzf "$data/lookup.bin" -C home
echo '127.0.0.1 localhost gateway local-llm cognee graph collector' > image/etc/hosts; : > image/etc/resolv.conf
git clone -q https://github.com/OpenReplicant/Substrate; git -C Substrate checkout -q "$commit"
git clone -q https://github.com/OpenReplicant/Morphogen; git -C Morphogen checkout -q "$morphogen"
wait $one; wait $two; say "model fetched and checked"

llama ./llama-server \
    -m "$work/models/$model-00001-of-00002.gguf" --alias qwen4-35b-a3b --host 127.0.0.1 --port 8080 -t 4 -ngl 99 -sm layer \
    --spec-type draft-mtp --spec-draft-n-max 1 --load-mode mmap --lazy-mode on --jinja -c 65536 -np 1 --metrics > "$out/server.log" 2>&1 & server=$!
until curl -sf -o /dev/null http://127.0.0.1:8080/health; do kill -0 $server || { tail -n 40 "$out/server.log"; exit 1; }; sleep 2; done
say "model server up"; nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits | tee used
[ "$(awk '$1 > 5000' used | wc -l)" = 2 ] || { say "the model is not on both GPUs"; tail -n 40 "$out/server.log"; exit 1; }

# the table that it reads as needed, into memory once: from Kaggle's disk it kept both GPUs waiting more than half of the time
cat "models/$model-00002-of-00002.gguf" > /dev/null; say "table read"
export LOOKUP_ROOT="$work/image" LOOKUP_HOME="$work/home" LOOKUP_METRICS=http://127.0.0.1:8080/metrics LOOKUP_KEEP="$out/answers"
cd "$work/Substrate"
if [ -n "$only" ]; then
  export LOOKUP_ONLY="$only"
  for v in now short-results step-budget no-thinking; do say "$v"; nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader -l 5 >> "$out/gpu.csv" & g=$!; sh questions/trials/look-up.sh "$v" 2>&1 | tail -n 3; kill $g; done
else
  command -v uv >/dev/null || pip install -q uv
  earlier=$(find /kaggle/input -path "*/runs/$question/*.json" | head -1)      # a run that was cut off goes on
  [ -z "$earlier" ] || { mkdir -p "questions/runs/$question"; cp "$earlier" "questions/runs/$question/"; }
  nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader -l 30 >> "$out/gpu.csv" & g=$!
  ( while sleep 120; do [ ! -d questions/runs ] || cp -r questions/runs "$out/"; done ) & copy=$!
  # before Kaggle's 12 hours are over, so that what there is can be fetched
  ( cd "$work/Morphogen"; timeout -k 60 39000 uv run -q python -I -m morphogen.questions run "$work/Substrate" "$question" ) || say "not at its end"
  kill $copy $g; cp -r questions/runs "$out/"
fi
say "done"; for f in "$out"/answers/*.jsonl; do jq -sc --arg f "$(basename "$f")" '[$f, length, (map(.read) | add), (map(.written) | add), (map(.ms) | add / 1000 | floor), ([.[].steps[] | select(.kind == "model")] | length)]' "$f"; done
kill $server
