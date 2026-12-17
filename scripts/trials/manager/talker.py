"""The talker cases' scorer (S-311): what a manager did first, from the tool calls of its first turn, against the label.

A turn's tool calls are a list of (name, arguments). Its first move is, in this order:
handoff if it started a helper (OpenCode's `task` tool), track if it remembered a `task` or `goal`, do if it called
anything but a read of memory or files, answer otherwise. Reads are free: an answer may look things up first.
Labels never reach the manager: this runs on traces after the fact."""
import json
import os
import sys

READS = {"window", "search", "context", "recall", "read", "grep", "glob", "list", "webfetch"}
CASES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "talker-cases.json")


def base(name):
    """A tool's own name, without the MCP server's prefix OpenCode adds (graphboard_remember -> remember)."""
    return name.rsplit("_", 1)[-1].lower() if "_" in name and not name.startswith("_") else name.lower()


def first_move(calls):
    names = [base(n) for n, _ in calls]
    if "task" in names:
        return "handoff"
    if any(base(n) == "remember" and (a or {}).get("type") in ("task", "goal") for n, a in calls):
        return "track"
    if any(n not in READS for n in names):
        return "do"
    return "answer"


def score(cases, traces):
    """traces: case id -> list of (name, arguments). Returns per-case rows and the share right."""
    rows = []
    for c in cases:
        if c["id"] not in traces:
            continue
        calls = traces[c["id"]]
        move = first_move(calls)
        rows.append({"id": c["id"], "label": c["label"], "move": move, "calls": len(calls),
                     "ok": move == c["label"] or move in c.get("also", [])})
    return rows, (sum(r["ok"] for r in rows) / len(rows) if rows else 0.0)


def load():
    return json.load(open(CASES))["cases"]


if __name__ == "__main__":
    # python3 -I talker.py traces.json   (a JSON object: case id -> [[name, arguments], ...])
    rows, share = score(load(), {k: [tuple(x) for x in v] for k, v in json.load(open(sys.argv[1])).items()})
    for r in rows:
        print(("ok  " if r["ok"] else "NO  ") + f'{r["id"]} {r["label"]:8} {r["move"]:8} {r["calls"]} calls')
    print(f"{share:.0%} right")
