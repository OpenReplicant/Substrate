"""Offline tests for deploy/duet-bridge (S-296): a stand-in `claude` plays Duet and the relay mod."""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRIDGE = ROOT / "deploy/duet-bridge/duet_bridge.py"
MOD = ROOT / "deploy/duet-bridge/relay-mod"

FAKE = """#!/usr/bin/env python3
import json, os, re, sys
body = sys.stdin.read()
open(os.environ["FAKE_LOG"], "a").write(json.dumps({"argv": sys.argv[1:], "stdin": body}) + "\\n")
if os.environ.get("FAKE_FAIL"):
    print(json.dumps({"ok": False, "error": os.environ["FAKE_FAIL"]})); sys.exit(1)
job = re.search(r"\\[duet-bridge request id=(db-[0-9a-f-]+)\\]", body).group(1)
task = body.split("\\n")[1]
if not os.environ.get("FAKE_SILENT"):
    os.makedirs(os.environ["DUET_BRIDGE_SPOOL"], exist_ok=True)
    rec = {"id": job, "text": "echo: " + task}
    open(os.path.join(os.environ["DUET_BRIDGE_SPOOL"], job + ".json"), "w").write(json.dumps(rec))
print(json.dumps({"ok": True, "session_id": sys.argv[3], "url": "https://claude.ai/code/" + sys.argv[3]}))
"""


def load():
    spec = importlib.util.spec_from_file_location("duet_bridge", BRIDGE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def check(cond, what):
    if not cond:
        raise AssertionError(what)


def main():
    tmp = Path(tempfile.mkdtemp(prefix="duet-bridge-test-"))
    try:
        fake = tmp / "claude"
        fake.write_text(FAKE)
        fake.chmod(0o755)
        env = {
            "DUET_BRIDGE_CLAUDE": str(fake),
            "DUET_BRIDGE_STATE": str(tmp / "state"),
            "DUET_BRIDGE_SPOOL": str(tmp / "state/inbox"),
            "DUET_BRIDGE_TOKEN_FILE": str(tmp / "token"),
            "DUET_BRIDGE_SESSION": "session_0123456789abcdef",
            "DUET_BRIDGE_REPLY_TO": "duet relay",
            "FAKE_LOG": str(tmp / "log.jsonl"),
        }
        os.environ.update(env)
        b = load()

        # Refusals
        for bad, var, val in [("Duet session id", "DUET_BRIDGE_SESSION", "nope"),
                              ("DUET_BRIDGE_REPLY_TO", "DUET_BRIDGE_REPLY_TO", 'a "quoted" name')]:
            os.environ[var] = val
            try:
                b.send("look something up")
                raise AssertionError("sent with a bad " + var)
            except b.BridgeError as e:
                check(bad in str(e), str(e))
            os.environ[var] = env[var]
        for text in ("", "x" * (b.MAX_TEXT + 1)):
            try:
                b.send(text)
                raise AssertionError("sent bad text")
            except b.BridgeError:
                pass

        # The request names the job, carries the agent note and says how to reply
        dry = b.send("price of the blue chair", dry=True)
        req = dry["request"]
        check(req.startswith(f"[duet-bridge request id={dry['job']}]\nprice of the blue chair"), req)
        check("not typed by the owner" in req and "waits for the owner" in req, "agent note missing")
        check(f'"duet relay"' in req and f"[duet-bridge reply id={dry['job']}]" in req, "reply instructions missing")
        check(dry["command"][1:] == ["-p", "--cloud", "session_0123456789abcdef", "--output-format", "json"], dry["command"])

        # A round trip, and a failure passed through
        rec, answer = b.ask("first question", wait_seconds=5)
        check(answer == "echo: first question", answer)
        log = [json.loads(l) for l in open(env["FAKE_LOG"])]
        check(log[-1]["argv"][:3] == ["-p", "--cloud", "session_0123456789abcdef"], log[-1])
        os.environ["FAKE_FAIL"] = "session is archived"
        try:
            b.send("anything")
            raise AssertionError("a failed send was not reported")
        except b.BridgeError as e:
            check(str(e) == "session is archived", str(e))
        del os.environ["FAKE_FAIL"]

        # Only a job sent from here can be received, and a pending job says so
        try:
            b.receive("db-20261216-000000-abcdef")
            raise AssertionError("received a job that was never sent")
        except b.BridgeError:
            pass
        os.environ["FAKE_SILENT"] = "1"
        silent = b.send("no answer will come")
        check(b.receive(silent["job"], 0.2) is None, "a silent job was answered")
        del os.environ["FAKE_SILENT"]

        # MCP on stdio
        proc = subprocess.Popen([sys.executable, "-I", str(BRIDGE), "mcp"], stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE, text=True, env={**os.environ})
        def rpc(i, method, params=None):
            proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": i, "method": method, "params": params or {}}) + "\n")
            proc.stdin.flush()
            return json.loads(proc.stdout.readline())
        init = rpc(1, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "t"}})
        check(init["result"]["serverInfo"]["name"] == "duet-bridge", init)
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        names = [t["name"] for t in rpc(2, "tools/list")["result"]["tools"]]
        check(names == ["duet_send", "duet_receive", "duet_ask"], names)
        out = rpc(3, "tools/call", {"name": "duet_ask", "arguments": {"text": "via mcp", "wait_seconds": 5}})["result"]
        check(out["content"][0]["text"] == "echo: via mcp" and not out["isError"], out)
        out = rpc(4, "tools/call", {"name": "duet_receive", "arguments": {"job": "not-a-job"}})["result"]
        check(out["isError"], out)
        proc.stdin.close()
        proc.wait(timeout=10)

        # HTTP, shaped like the Messages API
        token = b.load_token(create=True)
        check(oct((tmp / "token").stat().st_mode & 0o777) == "0o600", "token file is not mode 600")
        srv = b.make_server(0, token)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{srv.server_address[1]}"

        def http(path, body=None, key=token, stream=False):
            headers = {"content-type": "application/json", "anthropic-version": "2023-06-01"}
            if key:
                headers["x-api-key"] = key
            data = json.dumps(body).encode() if body is not None else None
            req = urllib.request.Request(base + path, data=data, headers=headers)
            try:
                with urllib.request.urlopen(req, timeout=20) as r:
                    raw = r.read().decode()
                    return r.status, raw if stream else json.loads(raw)
            except urllib.error.HTTPError as e:
                return e.code, json.loads(e.read().decode())

        ask_body = {"model": "duet", "max_tokens": 1024, "messages": [{"role": "user", "content": "via http"}]}
        code, out = http("/v1/messages", ask_body, key="wrong")
        check(code == 401 and out["error"]["type"] == "authentication_error", out)
        code, out = http("/v1/messages", ask_body)
        check(code == 200 and out["content"][0]["text"] == "echo: via http" and out["stop_reason"] == "end_turn", out)
        code, out = http("/anthropic/v1/messages", {**ask_body, "messages": [
            {"role": "user", "content": [{"type": "text", "text": "blocks"}]}]})
        check(code == 200 and out["content"][0]["text"] == "echo: blocks", out)
        code, out = http("/v1/messages", {**ask_body, "messages": [
            {"role": "user", "content": [{"type": "image", "source": {}}]}]})
        check(code == 400, out)
        code, raw = http("/v1/messages", {**ask_body, "stream": True}, stream=True)
        check(code == 200 and "event: message_start" in raw and "echo: via http" in raw and raw.rstrip().endswith(
            'data: {"type": "message_stop"}'), raw)
        code, out = http("/v1/models")
        check(code == 200 and out["data"][0]["id"] == "duet", out)
        srv.shutdown()

        # The relay mod's parser, where Node is installed
        if shutil.which("node"):
            js = ("import {parseReply} from './hooks/register.js';"
                  "console.log(JSON.stringify([parseReply('From x:\\n[duet-bridge reply id=db-20261216-190000-abc123]"
                  "\\nThe answer.\\n'), parseReply('[duet-bridge reply id=db-1]\\nx'), parseReply('hello')]))")
            got = json.loads(subprocess.run(["node", "--input-type=module", "-e", js], cwd=MOD, check=True,
                                            capture_output=True, text=True).stdout)
            check(got == [{"id": "db-20261216-190000-abc123", "text": "The answer."}, None, None], got)
        for f in (".claude-plugin/plugin.json", "hooks/hooks.json"):
            json.load(open(MOD / f))
        print("test_duet_bridge: ok")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
