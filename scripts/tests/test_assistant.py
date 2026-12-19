"""The assistant's terminal (scripts/assistant.py) and configuration (deploy/assistant, S-321), offline, against a stub.
It should:
- send a message with the token, with no more than the last exchanges, and say what it took
- file a correction or a result against the last answer, and refuse a class that is not in the recipe table
- say why, when the assistant refuses or is not there
- show the ledger's tool steps, also when a line arrives in two parts
- watch only with patterns that are only reported, and send traces to Morphogen in the one encoding it reads

    python3 scripts/tests/test_assistant.py
"""
import json
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

import assistant  # noqa: E402

checks = []
got = []
ANSWER = {"message": 7, "triage": 3, "class": "quick answer", "chosen_by": "system2", "model": "local-llm/q", "cost": 0.0,
          "ms": 1500, "reply": "hello"}


def check(name, ok, detail=""):
    checks.append(bool(ok))
    print(("ok  " if ok else "FAIL"), name, "" if ok else detail)


class Stub(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["content-length"])))
        ok = self.headers["authorization"] == "Bearer t"
        got.append((self.path, body))
        out = json.dumps(ANSWER if ok else {"error": "no such token"}).encode()
        self.send_response(200 if ok else 401)
        self.send_header("content-length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)

    def log_message(self, *_):
        pass


def refused(fn):
    try:
        fn()
    except assistant.Refused as e:
        return str(e)
    return ""


def main():
    server = HTTPServer(("127.0.0.1", 0), Stub)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}"
    a = assistant.Assistant(url, "t")

    earlier = [{"text": str(i), "reply": "r"} for i in range(20)]
    answer = assistant.ask(a, "hi", earlier, None)
    check("a message carries its text and the last exchanges",
          got[-1] == ("/messages", {"text": "hi", "earlier": earlier[-assistant.KEPT:]}), got[-1])
    check("what it took is one line", assistant.took(answer) == "[quick answer by system2; local-llm/q; 2 s; $0.0000]",
          assistant.took(answer))
    check("a model with no price says so", "no price" in assistant.took({**answer, "cost": None}))

    assistant.command(a, "/class coding", answer)
    check("a correction names the routing's decision", got[-1] == ("/corrections", {"triage": 3, "class": "coding"}), got[-1])
    assistant.command(a, "/bad it was wrong", answer)
    check("a result names the message", got[-1] == ("/results", {"message": 7, "good": False, "note": "it was wrong"}), got[-1])
    n = len(got)
    said = [assistant.command(a, "/class nonsense", answer), assistant.command(a, "/good", None), assistant.command(a, "/what", answer)]
    check("an unknown class or command, or no answer yet, sends nothing", len(got) == n and all(said), said)

    check("a refusal is said in its own words", refused(lambda: assistant.Assistant(url, "x").post("/messages", {})) == "no such token")
    server.shutdown()
    server.server_close()
    check("an assistant that is not up is said to be", "scripts/up.sh" in refused(lambda: a.post("/messages", {})))

    with tempfile.TemporaryDirectory() as d:
        path, stop, shown = Path(d) / "l.jsonl", threading.Event(), []
        path.write_text(json.dumps({"entry": {"step": "tool", "tool": "old", "ok": True}}) + "\n")
        t = threading.Thread(target=assistant.watch, args=(path, stop, shown.append))
        t.start()
        time.sleep(0.2)
        line = json.dumps({"entry": {"step": "tool", "tool": "read", "ok": True, "arguments": {"path": "a.md"}}}) + "\n"
        with path.open("a") as f:
            f.write(line[:20])
            f.flush()
            time.sleep(0.7)
            f.write(line[20:] + json.dumps({"entry": {"kind": "decision"}}) + "\n")
        deadline = time.time() + 10
        while not shown and time.time() < deadline:
            time.sleep(0.05)
        stop.set()
        t.join()
        check("new tool steps are shown, once, and nothing older", shown == ["  read: a.md"], shown)

    patterns = json.loads((ROOT / "deploy/assistant/kpis.json").read_text())["patterns"]
    check("every KPI pattern is only reported, until the judge can allow more", patterns and not any("cell" in p for p in patterns))
    collector = (ROOT / "deploy/assistant/collector.yaml").read_text()
    check("the Collector sends Morphogen JSON", "http://morphogen:4318/v1/traces" in collector and "encoding: json" in collector)
    config = (ROOT / "deploy/assistant/assistant.exs").read_text()
    check("the configuration holds no key and names the recipe table",
          'env.("ASSISTANT_TOKEN")' in config and "/substrate/deploy/recipes.json" in config)

    print(f"{sum(checks)}/{len(checks)} checks passed")
    sys.exit(0 if all(checks) else 1)


if __name__ == "__main__":
    main()
