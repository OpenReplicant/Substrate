#!/usr/bin/env python3
"""Write to the assistant (S-321), from a terminal. scripts/up.sh starts it.

    scripts/assistant.py                 a conversation
    scripts/assistant.py "a question"    one message, one answer

In a conversation, a line that starts with / is about the last answer:

    /class NAME     the class of task it should have been (/class alone lists them); the routing learns it
    /good, /bad     how it came out, with a note after it if you like
    /new            forget the conversation, start another (the ledgers keep everything)
    /quit

The conversation lives in this program and its end goes with each message; what the assistant did is in its two ledgers,
in ASSISTANT_HOME. Standard library only.
"""
from __future__ import annotations

import json
import select
import subprocess
import sys
import threading
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CLASSES = list(json.loads((ROOT / "deploy/recipes.json").read_text())["classes"])
KEPT = 6   # exchanges sent with a message; Morphogen cuts to its own limits


def setting(name: str) -> str:
    """One setting, through scripts/lib.sh's env_value; never printed."""
    return subprocess.run(["sh", "-c", '. "$(dirname "$0")/lib.sh"; env_value "$1"', str(ROOT / "scripts/assistant.sh"), name],
                          capture_output=True, text=True, check=True).stdout.strip()


def ledger() -> Path:
    """The assistant cell's ledger, where scripts/up.sh put it."""
    home, cognee = setting("ASSISTANT_HOME"), setting("COGNEE_HOME")
    beside = Path(cognee).expanduser() if cognee else Path.home() / ".local/share/substrate/cognee"
    return (Path(home).expanduser() if home else beside.parent / "assistant") / "assistant.jsonl"


class Refused(Exception):
    pass


class Assistant:
    def __init__(self, url: str, token: str):
        self.url, self.token = url, token

    def post(self, path: str, body: dict) -> dict:
        request = urllib.request.Request(self.url + path, json.dumps(body).encode(),
                                         {"content-type": "application/json", "authorization": f"Bearer {self.token}"})
        try:
            with urllib.request.urlopen(request) as r:   # no timeout: the recipe's own caps end a message
                return json.load(r)
        except urllib.error.HTTPError as e:
            try:
                raise Refused(json.load(e).get("error", f"HTTP {e.code}")) from None
            except ValueError:
                raise Refused(f"HTTP {e.code}") from None
        except OSError as e:
            raise Refused(f"the assistant does not answer at {self.url} ({e}); scripts/up.sh starts it") from None


def step(entry: dict) -> str | None:
    """A line for a step in the ledger, or None for the entries a person need not see."""
    if entry.get("step") != "tool":
        return None
    said = ", ".join(str(v) for v in (entry.get("arguments") or {}).values()).replace("\n", " ")
    return f"  {entry['tool']}: {said[:100]}" + ("" if entry.get("ok") else "  (failed)")


def watch(path: Path, stop: threading.Event, show) -> None:
    """Shows the ledger's new steps until told to stop. The ledger is only read."""
    at = path.stat().st_size if path.exists() else 0
    rest = b""
    while not stop.wait(0.5):
        if not path.exists():
            continue
        with path.open("rb") as f:
            f.seek(at)
            new = f.read()
        at += len(new)
        *lines, rest = (rest + new).split(b"\n")
        for line in lines:
            try:
                text = step(json.loads(line)["entry"])
            except (ValueError, KeyError):
                continue
            if text:
                show(text)


def took(answer: dict) -> str:
    """What a message took, in one line."""
    cost = "no price" if answer.get("cost") is None else f"${answer['cost']:.4f}"
    by = "the default" if answer["chosen_by"] == "default" else answer["chosen_by"]
    return f"[{answer['class']} by {by}; {answer.get('model') or 'no model'}; {answer['ms'] / 1000:.0f} s; {cost}]"


def ask(assistant: Assistant, text: str, earlier: list[dict], path: Path | None) -> dict:
    stop = threading.Event()
    thread = threading.Thread(target=watch, args=(path, stop, lambda t: print(t, flush=True)), daemon=True) if path else None
    if thread:
        thread.start()
    try:
        return assistant.post("/messages", {"text": text, "earlier": earlier[-KEPT:]})
    finally:
        stop.set()
        if thread:
            thread.join(2)


def read_message() -> str:
    """One message: a line, and what was pasted with it."""
    lines = [input("\n> ")]
    while sys.stdin.isatty() and select.select([sys.stdin], [], [], 0.05)[0]:
        lines.append(input())
    return "\n".join(lines).strip()


def command(assistant: Assistant, line: str, last: dict | None) -> str:
    """Does what a / line says about the last answer, and returns what to tell the person."""
    word, _, rest = line.partition(" ")
    rest = rest.strip()
    if word == "/class" and not rest:
        return "classes: " + ", ".join(CLASSES)
    if word not in ("/class", "/good", "/bad"):
        return "/class NAME, /good, /bad, /new or /quit"
    if last is None:
        return "there is no answer yet"
    if word == "/class":
        if rest not in CLASSES:
            return f"no class {rest!r}; there are: " + ", ".join(CLASSES)
        assistant.post("/corrections", {"triage": last["triage"], "class": rest})
        return f"noted: that was {rest}"
    assistant.post("/results", {"message": last["message"], "good": word == "/good", **({"note": rest} if rest else {})})
    return "noted"


def main() -> None:
    if any(a in ("-h", "--help") for a in sys.argv[1:]):
        print(__doc__)
        return
    try:
        import readline  # noqa: F401  (line editing and history in input())
    except ImportError:
        pass
    sys.path.insert(0, str(ROOT / "scripts"))
    import gateway
    secret = gateway.settings().get("GATEWAY_KEY_SECRET")
    if not secret:
        sys.exit("GATEWAY_KEY_SECRET is empty; run scripts/settings.sh")
    assistant = Assistant(f"http://127.0.0.1:{setting('ASSISTANT_PORT') or 8092}", gateway.caller_key(secret, gateway.MESSAGES_TOKEN))
    if len(sys.argv) > 1:
        try:
            answer = ask(assistant, " ".join(sys.argv[1:]), [], None)
        except Refused as e:
            sys.exit(str(e))
        print(answer.get("reply") or f"(no answer: {answer.get('reason')})")
        print(took(answer), file=sys.stderr)
        sys.exit(0 if answer.get("reply") else 1)
    path, earlier, last = ledger(), [], None
    print("Write to the assistant. /class, /good, /bad, /new, /quit; --help says more.")
    while True:
        try:
            text = read_message()
        except (EOFError, KeyboardInterrupt):
            print()
            return
        if not text:
            continue
        if text in ("/quit", "/exit"):
            return
        if text == "/new":
            earlier, last = [], None
            print("a new conversation")
            continue
        try:
            if text.startswith("/") and "\n" not in text:
                print(command(assistant, text, last))
                continue
            last = ask(assistant, text, earlier, path)
        except Refused as e:
            print(e)
            continue
        except KeyboardInterrupt:
            print("\nno longer waiting; the assistant finishes that message by itself, and takes the next one after it")
            continue
        if last.get("reply"):
            print("\n" + last["reply"])
            earlier = (earlier + [{"text": text, "reply": last["reply"]}])[-KEPT:]
        else:
            print(f"\nno answer: {last.get('reason')}")
        print(took(last))


if __name__ == "__main__":
    main()
