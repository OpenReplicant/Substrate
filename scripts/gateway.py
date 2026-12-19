#!/usr/bin/env python3
"""The model gateway (S-77): Bifrost's config.json rendered from .env and the callers below.

    python3 scripts/gateway.py render     # writes .state/gateway/config.json (no secret in it: Bifrost reads env.NAME)
    python3 scripts/gateway.py keys       # the callers that get a key
    python3 scripts/gateway.py meter-open|meter-close RUN_ID   # Morphogen's meter: a judged run's key and tag, then its counts through the gateway's API (S-193, S-227)

Providers are the ones this machine has: the decider when DECIDER_MODEL is set, the local chat model when LOCAL_LLM_MODEL is, NVIDIA NIM when
NVIDIA_API_KEY is; only providers some caller may use (CALLERS; OpenRouter and Anthropic went, analysis 2026-12-17). Every call
is logged by the gateway in its own SQLite file (S-228) without message content; a call with no key is refused; each
caller has its own virtual key (an hourly cap when GATEWAY_REQUESTS_PER_HOUR is set), named in .env or derived from
GATEWAY_KEY_SECRET (caller_key), so a caller's process can reach its key without it being stored. Keys and fields
from Bifrost v2.3.2's transports/config.schema.json (read 2026-11-11; its SQLite stores 2026-12-08).
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import json
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / ".state/gateway/config.json"


NAMES = ("GATEWAY_REQUESTS_PER_HOUR", "GATEWAY_KEY_SECRET",
         "GATEWAY_ADMIN_PASSWORD", "GATEWAY_PORT", "NVIDIA_API_KEY", "NIM_MODELS", "DECIDER_MODEL", "JUDGE_MODELS",
         "LOCAL_LLM_MODEL")
# what the assistant's messages must carry (S-321): derived like a caller's key, but the gateway knows nothing of it. It
# keeps anything else on this machine, the agent's container included, from writing as the person
MESSAGES_TOKEN = "assistant:messages"


def settings() -> dict[str, str]:
    """The settings this needs, each through scripts/lib.sh's env_value (the secrets slot, S-31); kept in memory."""
    out = subprocess.run(["sh", "-c", '. "$(dirname "$0")/lib.sh"; for n in "$@"; do printf "%s=" "$n"; env_value "$n" | base64 -w0; echo; done',
                          str(ROOT / "scripts/gateway.sh"), *NAMES], capture_output=True, text=True, check=True).stdout
    return {k: base64.b64decode(v).decode().strip() for k, _, v in (l.partition("=") for l in out.splitlines()) if k}


def caller_key(secret: str, caller: str) -> str:
    """The virtual key a caller gets when .env names none: derived, so its process can compute it from the secret."""
    return "sk-bf-" + hmac.new(secret.encode(), caller.encode(), hashlib.sha256).hexdigest()[:40]


# Every caller, and the only providers each may use. After S-228 the stack is the gateway, the decider and the
# harness: the harness (cascode:decide) reaches its decider (`openai`, see render) and NVIDIA NIM for System 2 (the
# owner, 2026-12-06: NIM's free models for test runs); Morphogen's judged runs (S-193) the same, counted by its meter.
# the agent you talk to (graphboard's Claude Code session, S-231) is a caller too: NIM only, never the Claude login;
# graphboard's benchmarks (LongMemEval, S-241) answer and judge on NIM's free models, counted apart from the agent
# the local chat model on the CPU (compose's local-llm, S-288) may be the agent's small model or System 2
# private tasks (S-316) go with a key of their own that reaches the local chat model and nothing else: the second check,
# after Cascode's own, that nothing private leaves this machine
CALLERS = {"morphogen:judge": ("openai", "nim"), "cascode:decide": ("openai", "nim", "local-llm"),
           "cascode:private": ("local-llm",),
           "dogfood:claude-code": ("nim", "local-llm"), "graphboard:bench": ("nim",)}
LOCAL = ("openai", "local-llm")
FIXED_KEYS = {"cascode:decide": "CASCODE_GATEWAY_KEY"}   # keys read from .env by the gateway and the caller


def caller_value(env: dict[str, str], name: str) -> str:
    """The key `name` is called with: the one .env names (FIXED_KEYS), else the one derived from the secret."""
    if name in FIXED_KEYS:
        out = subprocess.run(["sh", "-c", '. "$(dirname "$0")/lib.sh"; env_value "$1"', str(ROOT / "scripts/gateway.sh"), FIXED_KEYS[name]],
                             capture_output=True, text=True, check=True).stdout.strip()
        return out
    return caller_key(env["GATEWAY_KEY_SECRET"], name)


def callers() -> list[str]:
    return sorted(CALLERS)


def render(env: dict[str, str]) -> dict:
    providers: dict[str, dict] = {}
    # the decision model (compose service decider, llama.cpp's /v1/systemone). Bifrost forwards a non-OpenAI route
    # only through a built-in provider's passthrough (/openai_passthrough/v1/systemone; a custom provider has none:
    # checked 2026-12-06), so the decider is the `openai` provider here. It has no key; no OpenAI key is configured.
    if env.get("DECIDER_MODEL"):
        providers["openai"] = {
            "keys": [{"name": "decider", "value": "no-key", "models": ["*"], "weight": 1.0}],
            "network_config": {"base_url": "http://decider:8080", "default_request_timeout_in_seconds": 120,
                               "allow_private_network": True}}
    # NVIDIA NIM (build.nvidia.com), OpenAI-compatible; the owner's key, free models for test runs
    if env.get("NVIDIA_API_KEY"):
        providers["nim"] = {
            "keys": [{"name": "nim", "value": "env.NVIDIA_API_KEY", "models": ["*"], "weight": 1.0}],
            "network_config": {"base_url": "https://integrate.api.nvidia.com", "default_request_timeout_in_seconds": 300},
            "custom_provider_config": {"base_provider_type": "openai",
                                       "allowed_requests": {"chat_completion": True, "chat_completion_stream": True}}}
    # the local chat model on the CPU (compose service local-llm, S-288), OpenAI-compatible, no key: local-llm/<alias>
    if env.get("LOCAL_LLM_MODEL"):
        providers["local-llm"] = {
            "keys": [{"name": "local-llm", "value": "no-key", "models": ["*"], "weight": 1.0}],
            "network_config": {"base_url": "http://local-llm:8080", "default_request_timeout_in_seconds": 900,
                               "allow_private_network": True},
            "custom_provider_config": {"base_provider_type": "openai",
                                       "allowed_requests": {"chat_completion": True, "chat_completion_stream": True}}}
    allowed = {# a key's allowed models take names or regex:, not "*" (checked 2026-12-06); the decider is named by
               # the id its caller sends, local/<GGUF file name>
               "openai": [f"local/{env.get('DECIDER_MODEL') or ''}"],
               "nim": [m.strip() for m in (env.get("NIM_MODELS") or "regex:.*").split(",") if m.strip()],
               "local-llm": ["regex:.*"]}
    secret = env.get("GATEWAY_KEY_SECRET") or ""
    # a provider's free tier limits the account and answers 429 past it (OpenRouter's did, S-87), which handlers take as the
    # gateway's refusal and retry; a cap per caller is optional
    per_hour = int(env.get("GATEWAY_REQUESTS_PER_HOUR") or 0)
    # the models a judged run may call on NIM (JUDGE_MODELS, comma separated; empty: the same as everyone). The judge itself
    # uses no model; this bounds what the cells it runs can spend, counted by its meter
    judge_nim = [m.strip().removeprefix("nim/") for m in (env.get("JUDGE_MODELS") or "").split(",") if m.strip()]
    return {
        "source_of_truth": "config.json",
        # every call logged, without its content; a call needs a key; the call id a caller sends is kept with it
        "client": {"enable_logging": True, "disable_content_logging": True, "enforce_auth_on_inference": True,
                   "logging_headers": ["x-wb-call", "x-wb-run"], "log_retention_days": 365,
                   # the web pages that may call it from a browser: its own UI as the desktop serves it (S-280). Bifrost
                   # always allows loopback origins; the default, "*", let any site's page call it
                   "allowed_origins": [f"http://127.0.0.1:{env.get('GATEWAY_UI_PORT') or 8809}"]},
        "providers": providers,
        # a trace of every request, without its content, to the Collector, for Morphogen to watch (S-320, S-321)
        **({"plugins": [{"enabled": True, "name": "otel", "config": {
            "service_name": "gateway", "collector_url": "http://collector:4318/v1/traces", "trace_type": "genai_extension",
            "protocol": "http", "disable_content_logging": True}}]} if env.get("LOCAL_LLM_MODEL") else {}),
        # SQLite (S-228): the config store on the container's tmpfs, rebuilt from this file at every start, so no
        # stale rule outlives a restart (what `prune` did on Postgres); the call log in the volume gateway-logs
        "config_store": {"enabled": True, "type": "sqlite", "config": {"path": "/app/data/config.db"}},
        "logs_store": {"enabled": True, "type": "sqlite", "config": {"path": "/app/logs/logs.db"}},
        "governance": {
            "auth_config": {"is_enabled": True, "admin_username": "admin", "admin_password": "env.GATEWAY_ADMIN_PASSWORD"},
            # one limit per caller: a limit several keys point at is one counter, shared (seen 2026-11-11, S-83)
            "rate_limits": [{"id": "rl-" + c.replace(":", "-"), "request_max_limit": per_hour, "request_reset_duration": "1h"}
                            for c in callers() if not set(CALLERS.get(c, providers)) <= set(LOCAL)] if secret and per_hour else [],
            "virtual_keys": [{
                "id": "vk-" + c.replace(":", "-"), "name": c, "is_active": True,
                "value": f"env.{FIXED_KEYS[c]}" if c in FIXED_KEYS else caller_key(secret, c),
                "description": f"{c}'s calls, counted by the gateway",
                # the hourly cap guards a provider's quota; a caller held to local models has none to guard
                **({} if set(CALLERS.get(c, providers)) <= set(LOCAL) or not per_hour else {"rate_limit_id": "rl-" + c.replace(":", "-")}),
                "provider_configs": [{"provider": p, "allowed_models": judge_nim if (c == JUDGE_CALLER and p == "nim" and judge_nim) else allowed[p], "key_ids": ["*"]} for p in providers
                                     if p in CALLERS.get(c, providers)],
            } for c in callers()] if secret else [],
        },
    }


JUDGE_CALLER = "morphogen:judge"


def meter_open(env: dict[str, str], run_id: str) -> dict:
    """Morphogen's meter contract (plan step 2, S-193): what one judged run calls the gateway with: the judge's key
    (derived; the decider and NIM, CALLERS) and its tag, which the run sends on every call as the header x-wb-run (S-227)."""
    return {"env": {"GATEWAY_KEY": caller_key(env["GATEWAY_KEY_SECRET"], JUDGE_CALLER), "GATEWAY_CALL_TAG": run_id,
                    "GATEWAY_RUN_HEADER": "x-wb-run"}}


def gateway_stats(env: dict[str, str], query: dict[str, str]) -> dict:
    """Bifrost's own logs API (GET /api/logs/stats, v2.3.2: filters virtual_key_ids, start_time, metadata_<header>),
    as its admin: the meter goes through the gateway's interface, not its store, so the store can be any (S-227)."""
    import urllib.parse
    import urllib.request
    url = f"http://127.0.0.1:{env.get('GATEWAY_PORT') or 8090}/api/logs/stats?" + urllib.parse.urlencode(query)
    req = urllib.request.Request(url, headers={"Authorization": "Basic " + base64.b64encode(
        f"admin:{env['GATEWAY_ADMIN_PASSWORD']}".encode()).decode()})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def meter_close(env: dict[str, str], run_id: str, settle: float = 1.0, quiet: int = 3, stats=gateway_stats) -> dict:
    """That run's counts from the gateway's own record, through its logs API (S-227; was a Postgres query). The
    gateway writes its log in batches after the replies (a run's last calls arrived up to seconds late, seen
    2026-11-23; over 5 s on SQLite, 2026-12-08), so it waits two seconds, then until `quiet` reads in a row agree on
    a count above zero, or 30 s. Standard library only."""
    import time
    q = {"virtual_key_ids": "vk-" + JUDGE_CALLER.replace(":", "-"), "metadata_x-wb-run": run_id}
    time.sleep(2 if settle else 0)
    last, same, deadline = None, 0, time.monotonic() + 30
    while time.monotonic() < deadline:
        d = stats(env, q)
        row = (d.get("total_requests", 0), d.get("prompt_tokens", 0), d.get("completion_tokens", 0),
               d.get("success_rate", 100), d.get("average_latency", 0))
        same = same + 1 if row == last else 1
        last = row
        if same >= quiet and row[0]:   # never settle on zero: the log may still be on its way (SQLite, seen 2026-12-08)
            break
        time.sleep(settle)
    calls, prompt, completion, ok, avg = last
    return {"calls": calls, "errors": round(calls * (100 - ok) / 100), "prompt_tokens": int(prompt),
            "completion_tokens": int(completion), "tokens": int(prompt) + int(completion),
            "latency_ms": float(avg) * calls}


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "meter-open":
        print(json.dumps(meter_open(settings(), sys.argv[2])))
    elif cmd == "meter-close":
        print(json.dumps(meter_close(settings(), sys.argv[2])))
    elif cmd == "key":                 # a caller's key, for the process that runs as it (start.sh exports it; never printed to a terminal)
        env = settings()
        name = sys.argv[2]
        if name == MESSAGES_TOKEN:
            print(caller_key(env["GATEWAY_KEY_SECRET"], name))
            return
        if name not in CALLERS:
            sys.exit(f"no caller {name!r}; known: {', '.join(callers())}")
        print(f"{caller_value(env, name)}")
    elif cmd == "keys":
        print("\n".join(callers()))
    elif cmd == "render":
        env = settings()
        cfg = render(env)
        OUT.parent.mkdir(parents=True, exist_ok=True)
        OUT.write_text(json.dumps(cfg, indent=2) + "\n")
        OUT.chmod(0o644)
        print(f"  wrote {OUT.relative_to(ROOT)}: providers {', '.join(cfg['providers']) or 'none'};"
              f" {len(cfg['governance']['virtual_keys'])} callers with keys")
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
