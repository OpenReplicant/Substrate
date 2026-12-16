"""The duet-browser tool (docs/duet-browser.md): the request it writes, what it refuses, and how it reads the CLI's answer.
Offline: a stand-in `claude` on PATH records what it was given and answers as `claude -p --cloud ID --output-format json` does."""
import json, os, pathlib, stat, subprocess, sys, tempfile

root = pathlib.Path(__file__).resolve().parents[2]
tool = root / "deploy/duet-browser-plugin/skills/duet-browser/duet_browse.py"
SID = "session_01HJKLMNOPQRSTUVWXYZ"


def run(args, env=None, path=None):
    e = {k: v for k, v in os.environ.items() if not k.startswith("DUET_BROWSER_")}
    e.update(env or {})
    if path:
        e["PATH"] = path + os.pathsep + e.get("PATH", "")
    r = subprocess.run([sys.executable, "-I", str(tool), *args], capture_output=True, text=True, env=e)
    return r.returncode, json.loads(r.stdout.strip().splitlines()[-1])


# refusals: no session, a session that is not an id, no reply name, a quote in it, an empty or oversized task
assert run(["--task", "x", "--reply-to", "w"])[0] == 2
assert run(["--task", "x", "--reply-to", "w", "--session", "https://evil.example/x"])[0] == 2
assert run(["--task", "x", "--session", SID])[0] == 2
assert run(["--task", "x", "--session", SID, "--reply-to", 'a"b'])[0] == 2
assert run(["--task", "  ", "--session", SID, "--reply-to", "w"])[0] == 2
assert run(["--task", "y" * 16001, "--session", SID, "--reply-to", "w"])[0] == 2

# --dry: the request names the job, the reply target and the read-only limit; settings may come from the environment
code, out = run(["--task", "Find the opening hours of the library", "--done", "Saturday's hours", "--dry"],
                env={"DUET_BROWSER_SESSION": SID, "DUET_BROWSER_REPLY_TO": "substrate-dev"})
assert code == 0 and out["dry"] and out["command"] == ["claude", "-p", "--cloud", SID, "--output-format", "json"], out
req = out["request"]
assert req.startswith(f"[duet-browser request job={out['job']}]"), req
assert '"substrate-dev"' in req and f"[duet-browser result job={out['job']}]" in req
assert "Find the opening hours of the library" in req and "Done when: Saturday's hours" in req
assert "Do not sign in" in req

# a send: the request goes on stdin, the CLI's JSON answer is read, and a failure from the CLI is passed on
with tempfile.TemporaryDirectory() as d:
    log = pathlib.Path(d) / "log"
    fake = pathlib.Path(d) / "claude"
    fake.write_text("#!/bin/sh\n"
                    f'printf "%s\\n" "$*" > "{log}"; cat >> "{log}"\n'
                    'if [ "$FAKE_FAIL" = 1 ]; then echo \'{"ok": false, "session_id": "x", "error": "session is archived"}\'; exit 1; fi\n'
                    f'echo \'{{"ok": true, "session_id": "{SID}", "url": "https://claude.ai/code/{SID}"}}\'\n')
    fake.chmod(fake.stat().st_mode | stat.S_IXUSR)
    code, out = run(["--task", "Check a page", "--session", SID, "--reply-to", "w"], path=d)
    assert code == 0 and out["ok"] and out["session_id"] == SID and out["job"].startswith("db-"), out
    sent = log.read_text()
    assert sent.splitlines()[0] == f"-p --cloud {SID} --output-format json" and "Check a page" in sent, sent
    code, out = run(["--task", "Check a page", "--session", SID, "--reply-to", "w"], env={"FAKE_FAIL": "1"}, path=d)
    assert code == 2 and out == {"ok": False, "error": "session is archived"}, out

json.load(open(root / "deploy/duet-browser-plugin/.claude-plugin/plugin.json"))
skill = (root / "deploy/duet-browser-plugin/skills/duet-browser/SKILL.md").read_text()
assert skill.startswith("---\nname: duet-browser\n") and "duet_browse.py" in skill
print("test_duet_browse: ok")
