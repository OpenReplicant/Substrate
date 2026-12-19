"""The gateway's rendered config (scripts/gateway.py render, S-77, S-83), from settings given here: no stack needed.
It should:
- name every caller in CALLERS, each with its own key, and no other
- hold a local-only caller (the store's embeddings) to Ollama even when OpenRouter is configured
- hold Morphogen's judged runs to the local models, and give no caller Anthropic (no Anthropic key in the config)
- refuse calls without a key, keep no message content, and carry no secret (only env.NAME references or derived keys)
- give no caller a key when GATEWAY_KEY_SECRET is unset
- hold the dual-process harness to its decider and NIM (S-223)
- hold private tasks to the local chat model, and agree with the recipe table on what is local (S-316)
- send traces, without content, only when the assistant runs, and not know the token its messages carry (S-321)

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
    env = {"OPENROUTER_API_KEY": "or-secret-value", "GATEWAY_KEY_SECRET": "s" * 32}   # a key nothing reads any more
    cfg = gateway.render(env)
    keys = {k["name"]: k for k in cfg["governance"]["virtual_keys"]}
    check("every caller has a key, and only they do", sorted(keys) == gateway.callers(), sorted(keys))
    check("keys are distinct", len({k["value"] for k in keys.values()}) == len(keys))
    every = gateway.render({**env, "DECIDER_MODEL": "d.gguf", "NVIDIA_API_KEY": "n", "LOCAL_LLM_MODEL": "m.gguf"})
    check("every provider configured is one some caller may use (analysis 4.4: no dead config)",
          set(every["providers"]) == {p for ps in gateway.CALLERS.values() for p in ps}, sorted(every["providers"]))
    check("no provider without its key or model", cfg["providers"] == {}, sorted(cfg["providers"]))
    check("its stores are SQLite files, no database server (S-228)",
          cfg["config_store"]["type"] == cfg["logs_store"]["type"] == "sqlite"
          and cfg["logs_store"]["config"]["path"].startswith("/app/logs/"), (cfg["config_store"], cfg["logs_store"]))
    bk = {k["name"]: k for k in gateway.render({**env, "DECIDER_MODEL": "d.gguf", "NVIDIA_API_KEY": "n"})["governance"]["virtual_keys"]}
    provs = lambda key: {p["provider"]: p["allowed_models"] for p in key["provider_configs"]}
    check("the agent you talk to reaches NIM only, never the decider or Anthropic (S-231)",
          list(provs(bk["dogfood:claude-code"])) == ["nim"], provs(bk["dogfood:claude-code"]))
    jk = {k["name"]: k for k in gateway.render({**env, "NVIDIA_API_KEY": "n", "DECIDER_MODEL": "d.gguf",
                                                "JUDGE_MODELS": "z-ai/glm-5.3-flash, nim/thinkingmachines/inkling-2-mini"})["governance"]["virtual_keys"]}
    check("JUDGE_MODELS bounds what judged runs may call on NIM, and no one else (S-231)",
          provs(jk["morphogen:judge"])["nim"] == ["z-ai/glm-5.3-flash", "thinkingmachines/inkling-2-mini"]
          and provs(jk["dogfood:claude-code"])["nim"] == provs(bk["cascode:decide"])["nim"], provs(jk["morphogen:judge"]))
    check("Morphogen's judged runs reach the decider and NIM (S-228)",
          {p["provider"] for p in bk["morphogen:judge"]["provider_configs"]} == {"openai", "nim"}, bk["morphogen:judge"]["provider_configs"])
    check("its key is derived from GATEWAY_KEY_SECRET, not stored", bk["morphogen:judge"]["value"].startswith("sk-bf-"))
    check("no caller reaches Anthropic since the old assistant retired (S-194)",
          not any(p["provider"] == "anthropic" for k in bk.values() for p in k["provider_configs"]))
    client = cfg["client"]
    check("a call needs a key", client["enforce_auth_on_inference"] is True)
    check("no message content is logged", client["disable_content_logging"] is True)
    check("only its own UI's origin, no \"*\"", client["allowed_origins"] == ["http://127.0.0.1:8809"], client["allowed_origins"])
    text = json.dumps(cfg)
    check("no secret value is in the file", not any(v in text for v in ("or-secret-value", "db-secret-value", "s" * 32)))
    dp = gateway.render({**env, "LLM_FAST_MODEL": "fast.gguf", "DECIDER_MODEL": "decider.gguf", "NVIDIA_API_KEY": "nv-secret-value"})
    dk = {k["name"]: k for k in dp["governance"]["virtual_keys"]}["cascode:decide"]
    allowed = {p["provider"]: p["allowed_models"] for p in dk["provider_configs"]}
    check("the harness reaches its decider and NIM only, the decider by its one model name (S-223)",
          allowed == {"openai": ["local/decider.gguf"], "nim": ["regex:.*"]}, allowed)
    check("the decider is the openai provider at the compose service decider, NIM keeps its key in .env",
          dp["providers"]["openai"]["network_config"]["base_url"] == "http://decider:8080"
          and dp["providers"]["nim"]["keys"][0]["value"] == "env.NVIDIA_API_KEY"
          and "nv-secret-value" not in json.dumps(dp))
    lp = gateway.render({**env, "NVIDIA_API_KEY": "n", "LOCAL_LLM_MODEL": "m/q-00001-of-00002.gguf"})
    lk = {k["name"]: provs(k) for k in lp["governance"]["virtual_keys"]}
    check("the local chat model is a keyless provider at the compose service local-llm, for the agent and System 2 only (S-288)",
          lp["providers"]["local-llm"]["network_config"]["base_url"] == "http://local-llm:8080"
          and lk["dogfood:claude-code"].get("local-llm") == ["regex:.*"] and "local-llm" in lk["cascode:decide"]
          and "local-llm" not in lk["morphogen:judge"] and "local-llm" not in lk["graphboard:bench"]
          and "local-llm" not in gateway.render(env)["providers"], lk)
    private = [p["provider"] for k in every["governance"]["virtual_keys"] if k["name"] == "cascode:private" for p in k["provider_configs"]]
    check("private tasks reach the local chat model and nothing else, and nothing at all without one (S-316)",
          private == ["local-llm"] and provs(bk["cascode:private"]) == {}, private)
    check("what counts as local is served by this compose file (S-316)",
          all(every["providers"][p]["network_config"]["base_url"] == f"http://{host}:8080" for p, host in
              (("openai", "decider"), ("local-llm", "local-llm"))) and set(gateway.LOCAL) == {"openai", "local-llm"})
    table = json.loads((ROOT / "deploy/recipes.json").read_text())
    models = [(c, p, m) for c, r in table["classes"].items() for p, m in r["models"].items()]
    check("the recipe table's local providers are the private key's", table["local"] == private, table["local"])
    check("every class has the three profiles, and its local only model is local (S-316)",
          table["profile"] in ("local only", "cheapest", "best quality")
          and all(set(r["models"]) == {"local only", "cheapest", "best quality"} for r in table["classes"].values())
          and all(m.split("/")[0] in private for _, p, m in models if p == "local only"), models)
    check("every recipe's model is one the harness may call, with a price",
          all(m.split("/")[0] in gateway.CALLERS["cascode:decide"] and m in table["prices"] for _, _, m in models), models)
    check("the harness's key is read from .env (a container cannot derive one)", dk["value"] == "env.CASCODE_GATEWAY_KEY")
    otel = lp.get("plugins", [])
    check("traces go to the Collector, without content, only where the assistant runs",
          [(p["name"], p["config"]["disable_content_logging"]) for p in otel] == [("otel", True)]
          and "plugins" not in gateway.render(env), otel)
    token = gateway.caller_key(env["GATEWAY_KEY_SECRET"], gateway.MESSAGES_TOKEN)
    check("the token of a person's messages is no caller's key",
          gateway.MESSAGES_TOKEN not in gateway.CALLERS and token not in json.dumps(lp))

    bare = gateway.render({k: v for k, v in env.items() if k != "GATEWAY_KEY_SECRET"})
    check("no keys without GATEWAY_KEY_SECRET", bare["governance"]["virtual_keys"] == [])
    check("the gateway logs the run's tag", "x-wb-run" in cfg["client"]["logging_headers"], cfg["client"]["logging_headers"])
    meter_through_api()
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

