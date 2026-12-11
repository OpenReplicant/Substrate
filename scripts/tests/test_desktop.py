"""D3: the desktop's static checks, offline. Vendored files match their README hashes and licences, servers.json and
config.json parse, the page has no inline script or style (its CSP is `script-src 'self'; style-src 'self'`), every
page script is a same-origin file, and the fixture MCP server answers in process (needs a Python with `mcp`; skipped
with a message otherwise)."""
import hashlib, json, os, pathlib, re, subprocess, sys
from html.parser import HTMLParser

root = pathlib.Path(__file__).resolve().parents[2]
web = root / "desktop/web"

# vendored files: hashes in vendor/README.md, licences present
readme = (web / "vendor/README.md").read_text()
hashes = dict(re.findall(r"`([^`]+\.(?:js|css))`.*?`([0-9a-f]{64})`", readme))
assert len(hashes) == 3, hashes
for name, want in hashes.items():
    got = hashlib.sha256((web / "vendor" / name).read_bytes()).hexdigest()
    assert got == want, f"{name}: {got} != {want}"
for lic, needle in (("dockview-LICENSE.md", "MIT License"), ("alpine-LICENSE.md", "MIT License")):
    assert needle in (web / "vendor" / lic).read_text()[:40], lic

# config
servers = json.loads((web / "servers.json").read_text())
assert isinstance(servers, list) and servers and all(
    set(s) >= {"name", "url"} and re.fullmatch(r"[a-z0-9-]+", s["name"]) and s["url"].startswith("/mcp/") for s in servers), servers
assert len({s["name"] for s in servers}) == len(servers)
assert set(json.loads((web / "config.json").read_text())) <= {"sandboxOrigin", "agentRoot"}


class Page(HTMLParser):
    def __init__(self):
        super().__init__(); self.bad = []; self.scripts = []
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "style":
            self.bad.append("<style>")
        if tag == "script":
            if "src" not in a: self.bad.append("inline <script>")
            else: self.scripts.append(a["src"])
        for k in a:
            if k == "style" or (k.startswith("on") and k not in ("only",)):
                self.bad.append(f"{tag}[{k}]")
    # an inline script's body would arrive as data inside <script>; src-less scripts are caught above


for page in ("index.html", "sandbox.html"):
    p = Page(); p.feed((web / page).read_text())
    assert not p.bad, (page, p.bad)
    for s in p.scripts:
        assert not re.match(r"[a-z]+:|//", s) and (web / s).is_file(), (page, s)
    assert p.scripts, page

# the page scripts load only vendored or local modules
for js in list(web.glob("*.js")) + list((web / "js").glob("*.js")):
    for imp in re.findall(r"""from\s+['"]([^'"]+)['"]""", js.read_text()):
        assert imp.startswith("./") or imp.startswith("../"), (js.name, imp)
        assert (js.parent / imp).resolve().is_file(), (js.name, imp)
    assert "eval(" not in js.read_text() and "innerHTML" not in js.read_text(), js.name

# no 'unsafe-eval' anywhere in the dev server's policy; the inner view frame never gets allow-same-origin
assert "'unsafe-eval'" not in (root / "desktop/dev/serve.py").read_text()
assert "allow-same-origin" not in (web / "sandbox.js").read_text()

# the fixture, in process
def with_mcp():
    cands = [os.environ.get("DESKTOP_MCP_PYTHON"), sys.executable,
             str(root.parent / "Dual-Process Harness/.venv/bin/python"), str(root.parent / "cascode/.venv/bin/python")]
    for py in filter(None, cands):
        if pathlib.Path(py).exists() and subprocess.run([py, "-c", "import mcp.server.apps"], capture_output=True).returncode == 0:
            return py
py = with_mcp()
if py is None:
    print("test_desktop: fixture check skipped (no Python with mcp 2.x; set DESKTOP_MCP_PYTHON)")
else:
    r = subprocess.run([py, "-I", str(root / "desktop/dev/check_fixture.py")], capture_output=True, text=True)
    assert r.returncode == 0 and "fixture: ok" in r.stdout, r.stdout + r.stderr
    r = subprocess.run([py, "-I", str(root / "desktop/dev/check_agent_env.py")], capture_output=True, text=True)
    assert r.returncode == 0 and "agent env: ok" in r.stdout, r.stdout + r.stderr
print("test_desktop: ok")
