"""S-266, S-267: by default the agent runs in compose's agent and reaches the judge (compose's judge, outside the
agent's container) over loopback; AGENT_CONTAINER=0 runs it on the host with the judge its child, a new root gets an empty operator file (Morphogen refuses a MORPHOGEN_LOCAL that names none),
and no Write(...) allow rule is given (Claude Code 2.1 reads only Edit rules for file edits). A dry start, offline."""
import json, os, pathlib, subprocess, sys, tempfile

def env_value(name):
    for line in (root / ".env").read_text().splitlines():
        if line.startswith(name + "="):
            return line.split("=", 1)[1].strip().strip("'\"")
    return ""


def files_holding(value, *dirs):
    """The files under these folders that hold the value (a secret: never printed)."""
    return [str(f) for d in dirs if d.exists() for f in d.rglob("*") if f.is_file() and value.encode() in f.read_bytes()]

root = pathlib.Path(__file__).resolve().parents[2]
if not all((root / "repos" / n / ".git").exists() for n in ("cascode", "graphboard", "morphogen")) or not (root / ".env").exists():
    print("test_agent_container: the pinned clones or .env absent, skipped"); sys.exit(0)

with tempfile.TemporaryDirectory() as tmp:
    agent = pathlib.Path(tmp) / "agent"
    for container in ("", "0"):
        env = {**os.environ, "SUBSTRATE_DRY": "1", "AGENT_CONTAINER": container, "AGENT_JUDGE_PORT": "18095"}
        out = subprocess.run(["sh", str(root / "scripts/start.sh"), str(agent)], env=env, capture_output=True, text=True)
        assert out.returncode == 0, out.stderr[-600:]
        cfg = json.loads((agent / "agent-servers.json").read_text())
        mog = cfg["mcpServers"]["morphogen"]
        if container != "0":
            assert mog == {"type": "http", "url": "http://127.0.0.1:18095/mcp"}, mog
            assert "compose's agent" in out.stdout, out.stdout
            # S-299: the agent's Cascode is the desktop's server, so the harness's gateway key is in no file it reads
            assert cfg["mcpServers"]["cascode"] == {"type": "http", "url": "http://127.0.0.1:8801/mcp"}, sorted(cfg["mcpServers"]["cascode"])
            key = env_value("CASCODE_GATEWAY_KEY")
            if key:
                held = files_holding(key, agent, pathlib.Path(str(agent) + ".operator"))
                assert not held, f"the gateway key is in {held}"
        else:
            assert mog["command"] == "uv" and mog["env"]["MORPHOGEN_LOCAL"].endswith(".operator/morphogen.local.yaml"), mog
        assert not any(t.startswith("Write(") for t in cfg["tools"]), cfg["tools"]
        # S-300: the judge's verdicts are denied the agent, in Claude Code's words and OpenCode's, never left to ask
        verdicts = ("judge", "judge_change", "measure", "tune", "improve", "evidence_note")
        assert set(verdicts) <= set(cfg["deny"]["morphogen"]), cfg.get("deny")
        assert not set(verdicts) & set(cfg["allow"]["morphogen"]), cfg["allow"]
        ocfg = json.loads((pathlib.Path(str(agent) + ".operator") / "opencode/opencode.json").read_text())
        oc = ocfg["permission"]
        for v in verdicts:
            assert oc.get(f"morphogen_{v}") == "deny", (v, oc.get(f"morphogen_{v}"))
        # S-311: the manager is OpenCode's only primary agent, its prompt Substrate's text (not OpenCode's coding one,
        # nor that text a second time as an instruction), and every subagent stops and reports at a step cap
        ag = ocfg["agent"]
        assert ocfg["default_agent"] == "manager" and ag["manager"]["mode"] == "primary", ag.get("manager")
        assert ag["manager"]["prompt"] == (root / "deploy/manager/about.md").read_text().strip()
        assert ag["build"] == {"disable": True} and ag["plan"] == {"disable": True}, (ag["build"], ag["plan"])
        assert not any(i.endswith("about.md") for i in ocfg["instructions"]), ocfg["instructions"]
        subs = [n for n, a in ag.items() if a.get("mode") == "subagent"] + ["general", "explore"]
        assert {"worker", "reviewer"} <= set(subs) and all(ag[n].get("steps") for n in subs), {n: ag[n].get("steps") for n in subs}
    op = pathlib.Path(str(agent) + ".operator") / "morphogen.local.yaml"
    assert op.exists() and op.stat().st_mode & 0o777 == 0o600, op

    # a root whose graphboard.yaml names no model (a first start without NVIDIA_API_KEY wrote one) gets the gateway's model
    # once a key is set, and keeps what the file already said (analysis 4.4)
    if env_value("NVIDIA_API_KEY"):
        again = pathlib.Path(tmp) / "again"
        again.mkdir()
        (again / "graphboard.yaml").write_text("cognee: http://127.0.0.1:18096\n")
        out = subprocess.run(["sh", str(root / "scripts/start.sh"), str(again)],
                             env={**os.environ, "SUBSTRATE_DRY": "1", "AGENT_JUDGE_PORT": "18095"}, capture_output=True, text=True)
        assert out.returncode == 0, out.stderr[-600:]
        import yaml
        said = yaml.safe_load((again / "graphboard.yaml").read_text())
        assert said.get("cognee") == "http://127.0.0.1:18096" and said.get("model", {}).get("name"), said
print("test_agent_container: ok")
