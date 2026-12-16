#!/usr/bin/env python3
"""Send one browser task from this Claude Code session to a Claude Duet project (docs/duet-browser.md).

It writes a request with a job id and the name of the session the answer should go back to, and queues it into the
Duet project's coordinator session with the documented `claude -p --cloud <session-id>` (Claude Code 2.1.349). It does
not wait: the answer arrives later in the asking session as a message that starts "[duet-browser result job=ID]".

Settings come from the environment, never from the repository:
  DUET_BROWSER_SESSION   the Duet project's coordinator session id (session_... or cse_...)
  DUET_BROWSER_REPLY_TO  this Claude Code session's name as Remote Control shows it (set it with /rename)

  duet_browse.py --task TEXT [--done TEXT] [--reply-to NAME] [--session ID] [--dry]
Prints one JSON line: {"ok", "job", "session_id", "url"} or {"ok": false, "error"}. Exit 0 when sent (or --dry).
"""
import argparse, json, os, re, secrets, shutil, subprocess, sys, time

MAX_TASK = 16000
SESSION_ID = re.compile(r"^(session|cse)_[A-Za-z0-9]{8,64}$")
REPLY_NAME = re.compile(r"^[^\x00-\x1f\"]{1,80}$")


def job_id(now=None):
    return time.strftime("db-%Y%m%d-%H%M%S", time.gmtime(now)) + "-" + secrets.token_hex(3)


def request_text(job, task, done, reply_to):
    """The message the Duet coordinator reads. Plain text: Duet reads it as a request about browsing, nothing more."""
    lines = [
        f"[duet-browser request job={job}]",
        f'From my Claude Code session "{reply_to}", through its duet-browser tool.',
        "",
        "Please have a task thread do this in its own browser:",
        task.strip(),
    ]
    if done:
        lines += ["", "Done when: " + done.strip()]
    lines += [
        "",
        "Read only: look, search and read pages. Do not sign in, fill or submit forms, buy, book, post or send anything "
        "for this request unless I confirm that step here in Duet.",
        "",
        f'When it is finished or stopped, send the result to my Claude Code session "{reply_to}" with send_message, '
        f'starting with "[duet-browser result job={job}]": the answer, the addresses of the pages it rests on, and what '
        "could not be done and why. Put the same result in the task thread.",
    ]
    return "\n".join(lines) + "\n"


def parse(argv):
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--task", required=True, help="what to find or do in the browser, as a person would say it")
    p.add_argument("--done", default="", help="what the answer must contain to count as done")
    p.add_argument("--reply-to", default=os.environ.get("DUET_BROWSER_REPLY_TO", ""))
    p.add_argument("--session", default=os.environ.get("DUET_BROWSER_SESSION", ""))
    p.add_argument("--dry", action="store_true", help="print the request and the command; send nothing")
    return p.parse_args(argv)


def fail(error):
    print(json.dumps({"ok": False, "error": error}))
    return 2


def main(argv=None):
    a = parse(argv)
    if not a.task.strip():
        return fail("--task is empty")
    if len(a.task) + len(a.done) > MAX_TASK:
        return fail(f"task and done are over {MAX_TASK} characters; send a shorter request")
    if not SESSION_ID.match(a.session):
        return fail("DUET_BROWSER_SESSION (or --session) must be the Duet project's session id, session_... or cse_...")
    if not REPLY_NAME.match(a.reply_to):
        return fail("DUET_BROWSER_REPLY_TO (or --reply-to) must name this session as Remote Control shows it "
                    "(one line, no double quotes, at most 80 characters)")
    job = job_id()
    text = request_text(job, a.task, a.done, a.reply_to)
    cmd = ["claude", "-p", "--cloud", a.session, "--output-format", "json"]
    if a.dry:
        print(json.dumps({"ok": True, "dry": True, "job": job, "command": cmd, "request": text}))
        return 0
    if not shutil.which("claude"):
        return fail("the claude CLI is not on PATH")
    r = subprocess.run(cmd, input=text, capture_output=True, text=True, timeout=120)
    try:
        out = json.loads(r.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        out = {}
    if r.returncode or not out.get("ok"):
        return fail(out.get("error") or (r.stderr.strip()[-500:] or f"claude exited {r.returncode}"))
    print(json.dumps({"ok": True, "job": job, "session_id": out.get("session_id"), "url": out.get("url")}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
