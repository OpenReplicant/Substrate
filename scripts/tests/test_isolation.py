"""What compose and the start scripts give the judge and the agent (analysis 2026-12-17, section 4): offline, from
deploy/compose.yaml and scripts/lib.sh, no stack.

S-297: candidates run in containers of their own, started by the judge through the host's Podman service, so a
candidate never runs beside the held-out answers; their trees are in ROOT.judge, which the agent never sees.
S-298: the agent reaches the judge's port, so the judge serves it only the tools it may call (no verdicts), and the
local chat model publishes no port the agent could call past the gateway's count."""
import os, pathlib, socket, subprocess, sys, tempfile

import yaml

root = pathlib.Path(__file__).resolve().parents[2]
compose = yaml.safe_load((root / "deploy/compose.yaml").read_text())
svc = compose["services"]


def mounts(name):
    return [v if isinstance(v, str) else f"{v['source']}:{v['target']}" for v in svc[name].get("volumes", [])]


# the judge: its candidates' trees on a host path, a client of the host's Podman service
judge = svc["judge"]
assert judge["environment"]["TMPDIR"].startswith("${JUDGE_DIR"), judge["environment"]
assert judge["environment"]["CONTAINER_HOST"] == "${JUDGE_CONTAINER_HOST:-}", judge["environment"]
jm = mounts("judge")
assert "${JUDGE_DIR:-/nonexistent}:${JUDGE_DIR:-/nonexistent}" in jm, jm
assert "${JUDGE_PODMAN_DIR:-/nonexistent}:/run/podman-host:ro" in jm, jm

# the agent: never the judge's folder, the Podman socket or the operator's folder (but its two settings folders)
am = mounts("agent")
for m in am:
    assert "JUDGE" not in m and "podman" not in m, m
    assert not m.startswith("${AGENT_OPERATOR") or "}/opencode:" in m or "}/little-coder:" in m, m
assert not svc["agent"].get("environment", {}).get("CONTAINER_HOST"), svc["agent"]["environment"]

# judge_sandbox (scripts/lib.sh): a new operator file gets the podman runner; one the operator set is kept; on Docker
# nothing is written; a Podman socket is handed to compose's judge
def sandbox(engine, existing=None, with_socket=False):
    with tempfile.TemporaryDirectory() as tmp:
        t = pathlib.Path(tmp)
        agent, run = t / "agent", t / "run"
        (t / "agent.operator").mkdir(mode=0o700)
        op = t / "agent.operator" / "morphogen.local.yaml"
        op.write_text(existing or "")
        (t / "env").write_text("")
        s = None
        if with_socket:
            (run / "podman").mkdir(parents=True)
            s = socket.socket(socket.AF_UNIX); s.bind(str(run / "podman" / "podman.sock"))
        env = {"PATH": os.environ["PATH"], "HOME": tmp, "SUBSTRATE_ENV_FILE": str(t / "env"), "CONTAINER_ENGINE": engine,
               "XDG_RUNTIME_DIR": str(run), "SUBSTRATE_DRY": "1"}
        out = subprocess.run(["sh", "-c", '. ./lib.sh; judge_sandbox "$1"; printf "%s\\n%s\\n%s\\n" "$JUDGE_DIR" '
                              '"$JUDGE_PODMAN_DIR" "$JUDGE_CONTAINER_HOST"', "sh", str(agent)],
                             cwd=root / "scripts", env=env, capture_output=True, text=True)
        if s:
            s.close()
        assert out.returncode == 0, out.stderr
        jdir, pdir, host = out.stdout.split("\n")[:3]
        assert jdir == f"{agent}.judge" and (pathlib.Path(jdir) / "tmp").is_dir(), out.stdout
        assert pathlib.Path(jdir).stat().st_mode & 0o777 == 0o700
        return op.read_text(), pdir, host, str(run / "podman")


text, pdir, host, sockdir = sandbox("podman")
assert "sandbox: podman" in text and "sandbox_image:" in text, text
assert host == "" and pdir.endswith(".judge"), (pdir, host)   # no socket: nothing handed over, verdicts refused
text, pdir, host, sockdir = sandbox("podman", with_socket=True)
assert pdir == sockdir and host == "unix:///run/podman-host/podman.sock", (pdir, host)
text, _, _, _ = sandbox("podman", existing="sandbox: none\nunhidden_answers: true\n")
assert text == "sandbox: none\nunhidden_answers: true\n", text
text, _, host, _ = sandbox("docker")
assert text == "" and host == "", (text, host)
# the judge's server serves lib.sh's JUDGE_TOOLS, and that list holds no verdict and no score on the held-out answers
cmd = " ".join(judge["command"])
assert "--tools" in cmd and "${AGENT_JUDGE_TOOLS" in cmd, cmd
tools = subprocess.run(["sh", "-c", '. ./lib.sh; echo "$JUDGE_TOOLS"'], cwd=root / "scripts", capture_output=True,
                       text=True, env={"PATH": os.environ["PATH"], "SUBSTRATE_ENV_FILE": "/dev/null"}).stdout.strip().split(",")
assert "status" in tools and "probe" in tools, tools
for verdict in ("judge", "judge_change", "measure", "tune", "improve", "evidence_note"):
    assert verdict not in tools, (verdict, tools)
start = (root / "scripts/start.sh").read_text()
assert 'AGENT_JUDGE_TOOLS="$JUDGE_TOOLS"' in start and '"--tools", e["JT"]' in start   # compose's judge, and the stdio one

# services the agent's network reaches with no credential and no count publish no port (the gateway is the way in)
assert not svc["local-llm"].get("ports"), svc["local-llm"].get("ports")
# S-301: the agent's terminal has no TCP port (only a socket in ROOT.terminal, which the desktop's Caddy serves) and a
# credential, which Caddy adds for a signed-in user only; the credential is made once, so the container is not recreated
agent_sh = (root / "deploy/runtime/agent.sh").read_text()
ttyd = next(l for l in agent_sh.splitlines() if l.strip().startswith("exec ttyd"))
assert "-i /run/agent-terminal/ttyd.sock" in ttyd and '-c "$cred"' in ttyd and " -p " not in ttyd, ttyd
assert "AGENT_TERMINAL_PORT" not in svc["agent"]["environment"], svc["agent"]["environment"]
assert "--unix-socket /run/agent-terminal/ttyd.sock" in svc["agent"]["healthcheck"]["test"][1]
assert "${AGENT_ROOT:-/nonexistent}.terminal:/run/agent-terminal" in mounts("agent"), mounts("agent")
assert "${AGENT_ROOT:-/nonexistent}.terminal:/run/agent-terminal:ro" in mounts("desktop"), mounts("desktop")
assert '[ -s "$_tc" ] ||' in start and 'chmod 700 "$root.terminal"' in start
assert '$_k/agent \\"Basic ' in start and "unix//run/agent-terminal/ttyd.sock" in start
# S-302: main is read-only to the agent through its folder, not the one file (git replaces the file on every update, so
# a file bind mount went stale); the agent's branches are agent/*, the one folder it may write
am = mounts("agent")
heads = "${AGENT_SKILLS:-/nonexistent}/.git/refs/heads"
assert f"{heads}:{heads}:ro" in am, am
assert f"{heads}/agent:{heads}/agent" in am, am
assert not any(m.startswith(f"{heads}/main") for m in am), am
assert '"$skills/.git/refs/heads/agent"' in start
print("test_isolation: ok")
