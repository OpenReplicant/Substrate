"""The gateway's rendered config (scripts/gateway.py render, S-77, S-83), from settings given here: no stack needed.
It should:
- name every caller in CALLERS, each with its own key, and no other
- hold a local-only caller (the store's embeddings) to Ollama even when OpenRouter is configured
- hold Morphogen's judged runs to the local models, and give no caller Anthropic (no Anthropic key in the config)
- refuse calls without a key, keep no message content, and carry no secret (only env.NAME references or derived keys)
- give no caller a key when GATEWAY_KEY_SECRET is unset
- hold the dual-process harness to its decider and NIM (S-223)

    python3 scripts/tests/test_gateway.py
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

import gateway  # noqa: E402

checks = []


def check(name, ok, detail=""):
    checks.append(bool(ok))
    print(("ok  " if ok else "FAIL"), name, "" if ok else detail)


def main():
    env = {"OPENROUTER_API_KEY": "or-secret-value", "OLLAMA_URL": "http://ollama:11434", "GATEWAY_KEY_SECRET": "s" * 32,
           "GATEWAY_DB_PASSWORD": "db-secret-value"}
    cfg = gateway.render(env)
    keys = {k["name"]: k for k in cfg["governance"]["virtual_keys"]}
    check("every caller has a key, and only they do", sorted(keys) == gateway.callers(), sorted(keys))
    check("keys are distinct", len({k["value"] for k in keys.values()}) == len(keys))
    embed = keys["store:embed"]
    check("the store's embeddings reach Ollama only", [p["provider"] for p in embed["provider_configs"]] == ["ollama"],
          embed["provider_configs"])
    check("its key is read from .env", embed["value"] == "env.STORE_EMBED_KEY", embed["value"])
    check("the providers are configured", sorted(cfg["providers"]) == ["anthropic", "ollama", "openrouter"], sorted(cfg["providers"]))
    local = gateway.render({**env, "LLM_MODEL": "model.gguf"})
    lk = {k["name"]: k for k in local["governance"]["virtual_keys"]}
    check("with a local model, it is a provider of its own", "local" in local["providers"]
          and local["providers"]["local"]["network_config"]["base_url"] == "http://llm:8080")
    check("Morphogen's judged runs reach local providers only (S-193)",
          {p["provider"] for p in lk["morphogen:judge"]["provider_configs"]} <= set(gateway.LOCAL)
          and "local" in {p["provider"] for p in lk["morphogen:judge"]["provider_configs"]}, lk["morphogen:judge"]["provider_configs"])
    check("its key is derived from GATEWAY_KEY_SECRET, not stored", lk["morphogen:judge"]["value"].startswith("sk-bf-"))
    both = gateway.render({**env, "LLM_MODEL": "model.gguf", "LLM_FAST_MODEL": "fast.gguf"})
    bk = {k["name"]: k for k in both["governance"]["virtual_keys"]}
    check("with a fast model too, it is provider fast, which Morphogen's runs reach (S-169)",
          both["providers"]["fast"]["network_config"]["base_url"] == "http://llm-fast:8080"
          and "fast" in {p["provider"] for p in bk["morphogen:judge"]["provider_configs"]})
    check("no caller reaches Anthropic since the old assistant retired (S-194)",
          not any(p["provider"] == "anthropic" for k in bk.values() for p in k["provider_configs"]))
    check("Anthropic has no key of its own (only a caller's Claude login reaches it)", cfg["providers"]["anthropic"] == {"keys": []})
    client = cfg["client"]
    check("a call needs a key", client["enforce_auth_on_inference"] is True)
    check("no message content is logged", client["disable_content_logging"] is True)
    text = json.dumps(cfg)
    check("no secret value is in the file", not any(v in text for v in ("or-secret-value", "db-secret-value", "s" * 32)))
    dp = gateway.render({**env, "LLM_FAST_MODEL": "fast.gguf", "DECIDER_MODEL": "decider.gguf", "NVIDIA_API_KEY": "nv-secret-value"})
    dk = {k["name"]: k for k in dp["governance"]["virtual_keys"]}["s1pair:decide"]
    allowed = {p["provider"]: p["allowed_models"] for p in dk["provider_configs"]}
    check("the harness reaches its decider and NIM only, the decider by its one model name (S-223)",
          allowed == {"openai": ["local/decider.gguf"], "nim": ["regex:.*"]}, allowed)
    check("the decider is the openai provider at the compose service decider, NIM keeps its key in .env",
          dp["providers"]["openai"]["network_config"]["base_url"] == "http://decider:8080"
          and dp["providers"]["nim"]["keys"][0]["value"] == "env.NVIDIA_API_KEY"
          and "nv-secret-value" not in json.dumps(dp))
    check("the harness's key is read from .env (a container cannot derive one)", dk["value"] == "env.S1PAIR_GATEWAY_KEY")
    bare = gateway.render({k: v for k, v in env.items() if k != "GATEWAY_KEY_SECRET"})
    check("no keys without GATEWAY_KEY_SECRET", bare["governance"]["virtual_keys"] == [])
    print(f"{sum(checks)}/{len(checks)} checks passed")
    sys.exit(0 if all(checks) else 1)



def meter_through_api():
    """S-227: meter-close asks Bifrost's logs API for the judge key's calls carrying the run's tag; no database."""
    seen = []

    def stats(env, q):
        seen.append(q)
        return {"total_requests": 4, "prompt_tokens": 40, "completion_tokens": 8, "success_rate": 75, "average_latency": 10.0}

    m = gateway.meter_close({}, "run-7", settle=0, quiet=2, stats=stats)
    check("the meter asks the gateway's API for the judge key and the run's tag (S-227)",
          seen[0] == {"virtual_key_ids": "vk-morphogen-judge", "metadata_x-wb-run": "run-7"}, seen[:1])
    check("the meter's counts", m == {"calls": 4, "errors": 1, "prompt_tokens": 40, "completion_tokens": 8, "tokens": 48,
                                      "latency_ms": 40.0}, m)
    check("a run is told the header to send its tag in",
          gateway.meter_open({"GATEWAY_KEY_SECRET": "s"}, "run-7")["env"]["GATEWAY_RUN_HEADER"] == "x-wb-run")


if __name__ == "__main__":
    main()

