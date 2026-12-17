"""lib.sh's small readers and manager_shadow's labelling (analysis 2026-12-17, 4.4), offline. Run: python3 -I scripts/tests/test_lib.py"""
import os, pathlib, subprocess, sys, tempfile

root = pathlib.Path(__file__).resolve().parents[2]


def sh(script, env_file):
    env = {**os.environ, "SUBSTRATE_ENV_FILE": str(env_file)}
    return subprocess.run(["sh", "-c", f'. "$0"; {script}', str(root / "scripts/lib.sh")], env=env, capture_output=True, text=True).stdout


with tempfile.TemporaryDirectory() as tmp:
    f = pathlib.Path(tmp) / ".env"
    f.write_text("A=\"it's quoted\"\nB='a \"b\" c'\nC=plain\nD=don't\n")
    # only the quotes around a value go; quotes inside it stay
    assert sh("env_file_value A", f) == "it's quoted\n", sh("env_file_value A", f)
    assert sh("env_file_value B", f) == 'a "b" c\n', sh("env_file_value B", f)
    assert sh("env_file_value C", f) == "plain\n"
    assert sh("env_file_value D", f) == "don't\n", sh("env_file_value D", f)

# a part with no checked: has no pin; it never takes the next part's
with tempfile.TemporaryDirectory() as tmp:
    (pathlib.Path(tmp) / "scripts").mkdir()
    (pathlib.Path(tmp) / "repos.yaml").write_text(
        "first:\n  url: https://example.invalid/first\nsecond:\n  url: https://example.invalid/second\n  checked: abc123\n")
    import shutil
    shutil.copy(root / "scripts/lib.sh", pathlib.Path(tmp) / "scripts/lib.sh")
    for d in ("runtime", "secrets"):
        shutil.copytree(root / "scripts" / d, pathlib.Path(tmp) / "scripts" / d)
    env = {**os.environ, "SUBSTRATE_ENV_FILE": str(pathlib.Path(tmp) / ".env")}
    run = lambda name: subprocess.run(["sh", "-c", f'. "$0"; pin_of {name}', f"{tmp}/scripts/lib.sh"], env=env,
                                      capture_output=True, text=True).stdout
    assert run("second") == "abc123\n", run("second")
    assert run("first") == "", run("first")

# sed -i and awk -i inplace change files, so the manager's turn did work
sys.path.insert(0, str(root / "scripts"))
import manager_shadow  # noqa: E402
bash = lambda cmd: manager_shadow._is_work("Bash", {"command": cmd, "description": "x"})
assert bash("sed -i 's/a/b/' f.txt"), "sed -i"
assert bash("sed --in-place 's/a/b/' f.txt"), "sed --in-place"
assert bash("awk -i inplace '{print}' f.txt"), "awk -i inplace"
assert not bash("sed -n 1,5p f.txt"), "sed -n reads"
assert not bash("awk '{print $1}' f.txt"), "awk reads"
# the runtime image checks every download it runs (Node's and uv's tarballs); the local chat model's image is pinned by digest
cf = (root / "deploy/runtime/Containerfile").read_text()
assert 'echo "${UV_SHA256}  /tmp/uv.tar.gz" | sha256sum -c -' in cf and "| tar" not in cf.split("uv-x86_64")[1].split("\n")[0], "uv unchecked"
import yaml
llm = yaml.safe_load((root / "deploy/compose.yaml").read_text())["services"]["local-llm"]["image"]
assert "@sha256:" in llm, llm
# the agent's own Cognee user (S-310): made once with the person's key, then given read and write on every dataset the
# person reads, at every start; never delete or share. A stub Cognee on a local port
import http.server, json, threading  # noqa: E402
calls = []


class Cognee(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, body):
        data = json.dumps(body).encode()
        self.send_response(200); self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data))); self.end_headers(); self.wfile.write(data)

    def do_GET(self):
        if self.path == "/health":
            return self.reply({})
        calls.append(("GET", self.path, self.headers["X-Api-Key"], None))
        self.reply({"/api/v1/agents/list": [{"agentId": "a1", "agentEmail": "agent@cognee.agent"}],
                    "/api/v1/datasets": [{"id": "d1"}, {"id": "d2"}]}[self.path])

    def do_POST(self):
        n = int(self.headers.get("content-length") or 0)
        body = self.rfile.read(n).decode() if n else None
        calls.append(("POST", self.path, self.headers["X-Api-Key"], body))
        self.reply({"agentId": "a1", "agentApiKey": "agent-key"} if self.path.startswith("/api/v1/agents/create") else {})


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Cognee)
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{server.server_port}"
with tempfile.TemporaryDirectory() as tmp:
    f = pathlib.Path(tmp) / ".env"
    f.write_text("COGNEE_API_KEY=person-key\n")
    env = {**os.environ, "SUBSTRATE_ENV_FILE": str(f), "NO_PROXY": "127.0.0.1", "no_proxy": "127.0.0.1"}
    for k in ("COGNEE_API_KEY", "COGNEE_AGENT_KEY"):
        env.pop(k, None)
    agent = lambda: subprocess.run(["sh", "-c", f'. "$0"; cognee_agent {url}', str(root / "scripts/lib.sh")], env=env,
                                   capture_output=True, text=True)
    done = agent()
    assert done.returncode == 0, done.stderr
    assert "COGNEE_AGENT_KEY=agent-key" in f.read_text().splitlines(), "the agent's key is kept"
    assert "agent-key" not in done.stdout + done.stderr, "a key is never shown"
    assert all(c[2] == "person-key" for c in calls), "every call is the person's"
    grants = [(c[1], json.loads(c[3])) for c in calls if c[1].startswith("/api/v1/permissions/")]
    assert grants == [("/api/v1/permissions/datasets/a1?permission_name=read", ["d1", "d2"]),
                      ("/api/v1/permissions/datasets/a1?permission_name=write", ["d1", "d2"])], grants
    calls.clear()
    assert agent().returncode == 0
    assert not any(c[1].startswith("/api/v1/agents/create") for c in calls), "made once"
    assert sum(c[1].startswith("/api/v1/permissions/") for c in calls) == 2, "given at every start"
server.shutdown()
print("test_lib: ok")
