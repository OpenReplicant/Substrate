#!/usr/bin/env python3
"""Aider Polyglot (Python) on two harnesses with one model: little-coder (pi RPC) and OpenCode (`opencode run`).

The protocol is little-coder's own benchmarks/aider_polyglot.py at v1.20.0: the same prompt, the tests, one retry
with the last 4000 characters of the test output, 900 s a prompt. Only the harness differs. Exercises alternate
which harness goes first. Results are appended to RESULTS as one JSON line a run.
"""
import json, os, shutil, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
import rpc_client  # little-coder v1.20.0 benchmarks/rpc_client.py, unchanged

LC_ROOT = Path(subprocess.check_output(["npm", "root", "-g"], text=True).strip()) / "little-coder"
rpc_client.REPO_ROOT = LC_ROOT
rpc_client.PI_BIN = LC_ROOT / "node_modules" / ".bin" / "pi"

PRACTICE = Path(os.environ["POLYGLOT"]) / "python" / "exercises" / "practice"
WORK = Path("/tmp/work")
RESULTS = Path(os.environ["RESULTS"])
LC_MODEL = os.environ.get("LC_MODEL", "llamacpp/qwen3.6-35b-a3b")
OC_MODEL = os.environ.get("OC_MODEL", "llamacpp/qwen4-35b-a3b")
ALLOWED = ["read", "Read", "write", "Write", "edit", "Edit", "bash", "Bash", "glob", "Glob", "grep", "Grep",
           "webfetch", "WebFetch"]
HINT = "Use Python 3. Run tests with `python -m pytest -x -q`."


def prompt_for(name, stubs, tests):
    return (f"Implement the Exercism exercise `{name}`.\n\n"
            f"Stub file(s) to implement:\n" + "\n".join(f"  - {p}" for p in stubs) + "\n\n"
            f"Test file(s) (for reference only — DO NOT edit):\n" + "\n".join(f"  - {p}" for p in tests) + "\n\n"
            f"{HINT}\n\nRead the stubs + any `.docs/instructions.md` in the workspace, then implement the solution. "
            "When you believe the code is correct, stop calling tools.")


def retry_for(out):
    return "The tests failed. Output:\n\n```\n" + out[-4000:] + "\n```\n\nFix the implementation and try again."


def run_tests(work):
    # The test files are restored first, so an edited test cannot pass.
    for t in work.glob("*_test.py"):
        shutil.copy(PRACTICE / work.name / t.name, t)
    try:
        r = subprocess.run([sys.executable, "-m", "pytest", "-x", "-q", "-p", "no:cacheprovider"], cwd=work,
                           capture_output=True, text=True, timeout=90)
        return r.returncode == 0, r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return False, "timed out after 90s"


class LC:
    name = "little-coder"

    def __init__(self, work, prompt):
        self.rpc = rpc_client.PiRpc(model=LC_MODEL, cwd=str(work), allowed_tools=ALLOWED,
                                    session_id=f"poly-{work.name}", env={"LITTLE_CODER_PERMISSION_MODE": "accept-all"})
        self.first = prompt

    def turn(self, msg):
        r = self.rpc.prompt_and_collect(msg, timeout=900)
        return {"turns": r.turn_count, "tools": len(r.tool_calls), "ended": r.agent_ended,
                "notes": len(self.rpc.notifications())}

    def close(self):
        self.rpc.close()


class OC:
    name = "opencode"
    env = dict(os.environ, OPENCODE_DISABLE_PROJECT_CONFIG="1", OPENCODE_DISABLE_CLAUDE_CODE="1",
               OPENCODE_DISABLE_MODELS_FETCH="1", OPENCODE_DISABLE_DEFAULT_PLUGINS="1",
               OPENCODE_DISABLE_LSP_DOWNLOAD="1", OPENCODE_DISABLE_AUTOUPDATE="1")

    def __init__(self, work, prompt):
        self.work, self.session = work, None

    def turn(self, msg):
        cmd = ["opencode", "run", "-m", OC_MODEL, "--format", "json", "--auto", "--dir", str(self.work)]
        if self.session:
            cmd += ["--session", self.session]
        try:
            p = subprocess.run(cmd + [msg], cwd=self.work, env=self.env, capture_output=True, text=True, timeout=900)
            out, ended = p.stdout, p.returncode == 0
        except subprocess.TimeoutExpired as e:
            out, ended = (e.stdout or b"").decode() if isinstance(e.stdout, bytes) else (e.stdout or ""), False
        steps = tools = 0
        tokens = {}
        for line in out.splitlines():
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            self.session = self.session or ev.get("sessionID")
            t = ev.get("type")
            if t == "step_finish":
                steps += 1
                for k, v in ((ev.get("part") or {}).get("tokens") or {}).items():
                    if isinstance(v, (int, float)):
                        tokens[k] = tokens.get(k, 0) + v
            elif t == "tool_use":
                tools += 1
        return {"turns": steps, "tools": tools, "ended": ended, "tokens": tokens}

    def close(self):
        pass


def run(harness, name):
    work = WORK / harness.name / name
    shutil.rmtree(work, ignore_errors=True)
    shutil.copytree(PRACTICE / name, work, ignore=shutil.ignore_patterns(".meta"))
    stubs = sorted(p.name for p in work.glob("*.py") if not p.name.endswith("_test.py"))
    tests = sorted(p.name for p in work.glob("*_test.py"))
    prompt = prompt_for(name, stubs, tests)
    t0 = time.time()
    h = harness(work, prompt)
    rec = {"harness": harness.name, "exercise": name}
    try:
        rec["t1"] = h.turn(prompt)
        rec["s1"] = round(time.time() - t0, 1)
        ok, out = run_tests(work)
        status = "pass_1" if ok else None
        if not ok:
            rec["t2"] = h.turn(retry_for(out))
            ok, out = run_tests(work)
            status = "pass_2" if ok else "fail"
    except Exception as e:  # a harness crash counts as a fail, with its reason
        status, out = "error", repr(e)
    finally:
        h.close()
    rec.update(status=status, seconds=round(time.time() - t0, 1), tail=out[-600:])
    with RESULTS.open("a") as f:
        f.write(json.dumps(rec) + "\n")
    print(f"{harness.name:13} {name:28} {status:7} {rec['seconds']:7.1f}s", flush=True)


def main():
    done = set()
    if RESULTS.exists():
        done = {(r["harness"], r["exercise"]) for r in map(json.loads, RESULTS.read_text().splitlines())}
    names = sorted(p.name for p in PRACTICE.iterdir() if p.is_dir())
    only = os.environ.get("ONLY")
    if only:
        names = [n for n in names if n in only.split(",")]
    for i, name in enumerate(names):
        order = (LC, OC) if i % 2 == 0 else (OC, LC)
        for h in order:
            if (h.name, name) not in done:
                run(h, name)


if __name__ == "__main__":
    main()
