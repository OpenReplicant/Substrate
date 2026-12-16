#!/bin/sh
# Inside a throwaway container of Substrate's runtime image (OpenCode and little-coder as pinned there): run.sh starts it.
set -e
export HOME=/tmp/home XDG_CONFIG_HOME=/tmp/config LLAMACPP_BASE_URL="$LLM_URL/v1" LLAMACPP_API_KEY=noop
mkdir -p "$HOME/.pi/agent" /tmp/config/opencode
cp /trial/pi/settings.json "$HOME/.pi/agent/"   # pi's thinking level "high": Qwen4's template refuses pi's default "medium"
sed "s|http://127.0.0.1:8190|$LLM_URL|" /trial/opencode/opencode.json > /tmp/config/opencode/opencode.json
uv venv -q /tmp/venv --python /usr/bin/python3 && uv pip install -q --python /tmp/venv/bin/python pytest==8.4.2
export PATH=/tmp/venv/bin:$PATH POLYGLOT=/data RESULTS=/out/results.jsonl
exec /tmp/venv/bin/python -I -u /trial/polyglot_ab.py
