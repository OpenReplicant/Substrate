"""S-266: with AGENT_CONTAINER=1 the agent reaches the judge over loopback (Morphogen's server runs on the host, outside
the agent's container), a new root gets an empty operator file (Morphogen refuses a MORPHOGEN_LOCAL that names none),
and no Write(...) allow rule is given (Claude Code 2.1 reads only Edit rules for file edits). A dry start, offline."""
import json, os, pathlib, subprocess, sys, tempfile

root = pathlib.Path(__file__).resolve().parents[2]
if not all((root / "repos" / n / ".git").exists() for n in ("cascode", "graphboard", "morphogen")) or not (root / ".env").exists():
    print("test_agent_container: the pinned clones or .env absent, skipped"); sys.exit(0)

with tempfile.TemporaryDirectory() as tmp:
    agent = pathlib.Path(tmp) / "agent"
    for container in ("1", ""):
        env = {**os.environ, "SUBSTRATE_DRY": "1", "AGENT_CONTAINER": container, "AGENT_JUDGE_PORT": "18095"}
        out = subprocess.run(["sh", str(root / "scripts/start.sh"), str(agent)], env=env, capture_output=True, text=True)
        assert out.returncode == 0, out.stderr[-600:]
        cfg = json.loads((agent / "agent-servers.json").read_text())
        mog = cfg["mcpServers"]["morphogen"]
        if container:
            assert mog == {"type": "http", "url": "http://127.0.0.1:18095/mcp"}, mog
            assert "in the container" in out.stdout, out.stdout
        else:
            assert mog["command"] == "uv" and mog["env"]["MORPHOGEN_LOCAL"].endswith(".operator/morphogen.local.yaml"), mog
        assert not any(t.startswith("Write(") for t in cfg["tools"]), cfg["tools"]
    op = pathlib.Path(str(agent) + ".operator") / "morphogen.local.yaml"
    assert op.exists() and op.stat().st_mode & 0o777 == 0o600, op
print("test_agent_container: ok")
