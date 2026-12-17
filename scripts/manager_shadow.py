#!/usr/bin/env python3
"""The manager's triage in shadow (2026-12-14): System 1 (the decider, skills/manager-triage) predicts what the
manager should do with each message the owner sends; System 2 (the Claude Code session) decides and acts as before.
What the session did is the label; once a risk level has enough labels, Cascode calibrates it and System 1 can take
those messages over. The escalation rate at held accuracy is the number to watch.

    manager_shadow.py hook                 Claude Code Stop hook: log the session's turns (stdin: the hook event)
    manager_shadow.py backfill FILE...     log the turns of past session transcripts
    manager_shadow.py replay [--s1 URL] [--tag T]   System 1's answer for every logged turn not yet answered
                                           (cascode serve; scripts/manager-replay.sh runs it), per version of the skill (--tag)
    manager_shadow.py report [--tag T]     labels per action, System 1 against the labels, and a decisions file for
                                           `cascode calibrate --decisions` (held-out turns marked, never fitted on)

Files (gitignored, mode 600): .state/manager-triage/turns.jsonl (one line per turn: the prompt, what the session did,
the label), shadow-<tag>.jsonl (System 1's answers), decisions.jsonl (for calibration).

The label follows the manager trial's tags (scripts/trials/manager/score.py), read from the session's tool calls:
Agent/Task -> start, SendMessage -> message, TaskStop/KillShell -> stop, AskUserQuestion -> ask. A session that did
the work itself (Edit, Write or NotebookEdit outside ~/.claude, whose files are the session's own notes, or a Bash
command with a description, which this harness asks for on any command that changes something, unless it starts with
a reading command and redirects nothing) is labelled start: a manager would have handed that to a worker. With none of those:
ask when the closing text ends on a question, ack when it is a few words, else answer. `decision` gets no labels yet:
a session asks for a decision in plain text, which this cannot tell from a question. The first tag in the turn wins.
Standard library only; the hook never fails the session.
"""
from __future__ import annotations

import hashlib
import json
import os
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATE = ROOT / ".state" / "manager-triage"
TURNS, DECISIONS = STATE / "turns.jsonl", STATE / "decisions.jsonl"


def shadow_file(tag: str) -> Path:
    """System 1's answers for one version of the skill (a tag per version, so versions can be compared)."""
    return STATE / f"shadow-{tag}.jsonl"

SKILL = "manager-triage"
# The skill has two actions (S-263): reply (the manager answers, acknowledges or asks; read) and work (something is
# done: a worker started, messaged or stopped; write). A turn's label, in the trial's terms, maps onto them.
ACTION = {"answer": "reply", "ack": "reply", "ask": "reply", "decision": "reply",
          "start": "work", "message": "work", "stop": "work"}
RISK = {"reply": "read", "work": "write"}
TAG = {"Agent": "start", "Task": "start", "SendMessage": "message", "TaskStop": "stop", "KillShell": "stop",
       "AskUserQuestion": "ask"}
WORK = {"Edit", "Write", "NotebookEdit", "MultiEdit"}
# commands that only look: a described Bash call that starts with one of these, with no redirect, is not work
READS = {"cat", "ls", "head", "tail", "grep", "rg", "find", "wc", "du", "df", "stat", "file", "diff", "nvidia-smi",
         "free", "ps", "jq", "tree", "which", "echo", "sed", "awk"}
MAX_PROMPT = 4000
HELDOUT_SHARE = 3          # one session in three is held out, by a hash of its id (sessions stay whole)


def _owner_prompt(d: dict) -> str | None:
    """The owner's own message, or None for tool results, injected context, commands and notifications."""
    if d.get("type") != "user" or d.get("isMeta") or d.get("isCompactSummary") or d.get("isSidechain"):
        return None
    # only a person at the terminal: not `claude -p` or an SDK caller (entrypoint), not the harness's own (system)
    if d.get("entrypoint") not in (None, "cli") or d.get("promptSource") == "system":
        return None
    c = (d.get("message") or {}).get("content")
    if isinstance(c, list):
        texts = [x.get("text", "") for x in c if isinstance(x, dict) and x.get("type") == "text"]
        if len(texts) != len(c):
            return None
        c = "\n".join(texts)
    if not isinstance(c, str):
        return None
    c = c.strip()
    if not c or c.startswith("<") or c.startswith("[Request interrupted"):
        return None
    return c


def turns_of(path: Path) -> list[dict]:
    """Each owner message in a transcript, with the tags of what the session did before the next one."""
    out, cur = [], None
    for line in path.open(errors="replace"):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        p = _owner_prompt(d)
        if p is not None:
            if cur:
                out.append(cur)
            cur = {"id": d.get("promptId") or d.get("uuid"), "session": d.get("sessionId"),
                   "project": path.parent.name, "ts": d.get("timestamp"), "prompt": p[:MAX_PROMPT],
                   "tags": [], "tools": 0, "last_text": "", "model": None}
            continue
        if cur is None or d.get("type") != "assistant" or d.get("isSidechain"):
            continue
        m = d.get("message") or {}
        cur["model"] = cur["model"] or m.get("model")
        for x in m.get("content") or []:
            if not isinstance(x, dict):
                continue
            if x.get("type") == "text" and x.get("text", "").strip():
                cur["last_text"] = x["text"].strip()
            elif x.get("type") == "tool_use":
                name, inp = x.get("name", ""), x.get("input") or {}
                cur["tools"] += 1
                tag = TAG.get(name) or ("work" if _is_work(name, inp) else None)
                if tag:
                    cur["tags"].append(tag)
    if cur:
        out.append(cur)
    for t in out:
        t["label"] = label_of(t)
        t["closing"] = t.pop("last_text")[-300:]
    return [t for t in out if t["id"] and (t["tools"] or t["closing"])]


def _is_work(name: str, inp: dict) -> bool:
    if name in WORK:
        return "/.claude/" not in str(inp.get("file_path", ""))      # a memory note is the manager's own note
    if name != "Bash" or not inp.get("description"):
        return False
    cmd = str(inp.get("command", "")).strip()
    words = cmd.replace("cd ", "; ").split()
    first = next((w for w in words if w not in (";", "&&") and not w.startswith("~") and not w.startswith("/")), "")
    in_place = first in ("sed", "awk") and any(w.startswith(("-i", "--in-place")) or w == "inplace" for w in words)
    return in_place or not (first in READS and ">" not in cmd.replace("2>", "").replace(">&", ""))


def label_of(t: dict) -> str:
    if t["tags"]:
        return "start" if t["tags"][0] == "work" else t["tags"][0]
    text = t["last_text"]
    if text.rstrip().endswith("?"):
        return "ask"
    return "ack" if len(text.split()) <= 12 else "answer"


def _read(path: Path) -> list[dict]:
    if not path.is_file():
        return []
    rows = []
    for line in path.open():
        try:
            rows.append(json.loads(line))
        except ValueError:
            pass
    return rows


def _write(path: Path, rows: list[dict]) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        for r in rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    os.replace(tmp, path)


def log(paths: list[Path]) -> int:
    """Add or update the turns of these transcripts (by id: a turn seen again is replaced, since it may have grown)."""
    rows = {r["id"]: r for r in _read(TURNS)}
    n = 0
    for p in paths:
        for t in turns_of(p):
            rows[t["id"]] = t
            n += 1
    _write(TURNS, sorted(rows.values(), key=lambda r: r.get("ts") or ""))
    return n


def heldout(session: str | None) -> bool:
    return hashlib.sha256(str(session).encode()).digest()[0] % HELDOUT_SHARE == 0


def replay(s1: str, tag: str) -> int:
    """System 1's answer for each logged turn without one. The decision never sees the label."""
    SHADOW = shadow_file(tag)
    done = {r["id"] for r in _read(SHADOW)}
    todo = [t for t in _read(TURNS) if t["id"] not in done]
    STATE.mkdir(parents=True, exist_ok=True)
    fd = os.open(SHADOW, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(fd, "a") as f:
        for t in todo:
            body = json.dumps({"raw": {"situation": t["prompt"]}, "episode_id": f"mt-{t['id']}"}).encode()
            req = urllib.request.Request(s1.rstrip("/") + "/v1/s1/decide", body, {"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=60) as r:
                d = json.loads(r.read())
            f.write(json.dumps({"id": t["id"], "status": d.get("status"), "action": d.get("action"),
                                "confidence": d.get("confidence"), "probabilities": d.get("probabilities")}) + "\n")
            f.flush()
    return len(todo)


def report(tag: str) -> dict:
    turns = {t["id"]: t for t in _read(TURNS)}
    shadow = {s["id"]: s for s in _read(shadow_file(tag))}
    by_label: dict[str, int] = {}
    for t in turns.values():
        by_label[ACTION[t["label"]]] = by_label.get(ACTION[t["label"]], 0) + 1
    rows, agree = [], {"train": [0, 0], "heldout": [0, 0]}
    for i, s in shadow.items():
        t = turns.get(i)
        if not t or not s.get("action") or s.get("confidence") is None:
            continue
        split = "heldout" if heldout(t["session"]) else "train"
        right = s["action"] == ACTION[t["label"]]
        agree[split][0] += right
        agree[split][1] += 1
        conf = float(s["confidence"])
        p = (s.get("probabilities") or {}).get(s["action"], conf)
        probs = s.get("probabilities")
        # with the decider's probabilities, the label's action and each action's risk, `cascode calibrate` also fits
        # one offset per action (Cascode#16); /v1/s1/decide returns them from Cascode#17 on, earlier answers lack them
        rows.append({"id": i, "group": t["session"], "risk": RISK.get(s["action"], "write"),
                     "label": "acceptable" if right else "wrong", "label_source": "s2_audit",
                     "scores": {"confidence": conf, "p_choice": float(p), **({"probabilities": probs} if probs else {})},
                     "correct": ACTION[t["label"]], "risks": RISK, "split": split})
    if rows:
        _write(DECISIONS, rows)
    per_risk: dict[str, int] = {}
    for r in rows:
        if r["split"] == "train":
            per_risk[r["risk"]] = per_risk.get(r["risk"], 0) + 1
    return {"turns": len(turns), "labels": dict(sorted(by_label.items(), key=lambda kv: -kv[1])),
            "answered_by_s1": len(rows),
            "s1_agrees": {k: f"{a}/{n}" for k, (a, n) in agree.items()},
            "train_labels_per_risk": per_risk, "decisions_file": str(DECISIONS) if rows else None}


def main(argv: list[str]) -> int:
    cmd = argv[0] if argv else ""
    if cmd == "hook":
        try:
            ev = json.loads(sys.stdin.read() or "{}")
            if ev.get("transcript_path"):
                log([Path(ev["transcript_path"])])
        except Exception:  # noqa: BLE001 - a hook must never fail the session
            pass
        return 0
    if cmd == "backfill":
        print(f"{log([Path(p) for p in argv[1:]])} turns logged to {TURNS}")
        return 0
    tag = argv[argv.index("--tag") + 1] if "--tag" in argv else "current"
    if cmd == "replay":
        s1 = argv[argv.index("--s1") + 1] if "--s1" in argv else "http://127.0.0.1:8091"
        print(f"{replay(s1, tag)} turns answered by System 1")
        return 0
    if cmd == "report":
        print(json.dumps(report(tag), indent=1))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
