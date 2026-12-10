"""The desktop's browser end-to-end check (D6). Runs INSIDE the Playwright container (scripts/tests/desktop_e2e.sh starts it,
on the host's network, against the desktop that scripts/desktop.sh brought up). Prints one evidence line per check; exit 1 on a failure.

    python3 desktop_e2e.py BASE_URL        e.g. http://127.0.0.1:8100
"""
import json
import sys
import urllib.request

from playwright.sync_api import sync_playwright

base = sys.argv[1].rstrip("/")
fails = []


def check(ok, what, detail=""):
    print(("ok   " if ok else "FAIL ") + what + (f"  [{detail}]" if detail else ""), flush=True)
    if not ok:
        fails.append(what)


def until(target, js, timeout=30.0):
    """Poll a JS expression in the page or a frame. (Playwright's wait_for_function evals a string, which the page's CSP forbids.)"""
    import time
    end = time.time() + timeout
    while time.time() < end:
        v = target.evaluate(js)
        if v:
            return v
        time.sleep(0.25)
    raise TimeoutError(js)


def head(url):
    req = urllib.request.Request(url, method="GET")
    try:
        r = urllib.request.urlopen(req, timeout=10)
        return r.status, dict(r.headers)
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers)


cfg = json.load(urllib.request.urlopen(base + "/config.json", timeout=10))
box = cfg["sandboxOrigin"]
st, h = head(base + "/")
check(st == 200 and "script-src 'self'" in h.get("Content-Security-Policy", ""), "main origin sends a strict CSP", h.get("Content-Security-Policy", "")[:60])
st, h = head(box + "/sandbox.html")
check(st == 200 and "Content-Security-Policy" not in h, "sandbox.html has no CSP header", f"{st}, origin {box}")
check(head(box + "/app.js")[0] == 404, "the sandbox origin does not serve the desktop's own files")

with sync_playwright() as p:
    b = p.chromium.launch(args=["--no-sandbox"])
    page = b.new_page()
    console = []
    page.on("console", lambda m: console.append((m.type, m.text)))
    page.goto(base + "/")
    until(page, "() => !!window.desktop && document.querySelectorAll('nav .group').length >= 1")
    until(page, "() => !document.body.innerText.includes('connecting')")
    groups = page.evaluate("""() => [...document.querySelectorAll('nav .group')].map(g => ({
        server: g.querySelector('h2').innerText, note: (g.querySelector('.note') || {}).innerText || '',
        views: [...g.querySelectorAll('.entry')].map(e => e.innerText)}))""")
    for g in groups:
        print("     launcher:", g["server"], g["views"] or g["note"], flush=True)
    check(any(g["views"] for g in groups), "the launcher lists views from the servers that declare them")
    fx = [g for g in groups if g["server"].lower() == "fixture"]
    check(bool(fx) and "Fixture echo" in fx[0]["views"], "the fixture server's view is listed")
    check(all("not reachable" not in g["note"] for g in groups), "every server is reachable through the proxy",
          "; ".join(f"{g['server']}: {g['note'] or 'ok'}" for g in groups))

    # open each view and see its handshake (ui/initialize) land in the host's audit log
    entries = page.locator("nav .entry")
    for i in range(entries.count()):
        name = entries.nth(i).inner_text()
        entries.nth(i).click()
        try:
            until(page, "() => window.desktop.audit.some(a => a.what === 'ui/initialize')", 15)
            check(True, f"opened '{name}': the view completed ui/initialize")
        except Exception:
            check(False, f"opened '{name}': the view completed ui/initialize")
        page.evaluate("window.desktop.audit.length = 0")

    # the fixture view: a tool call through the bridge returns
    if fx:
        entries = page.locator("nav .entry", has_text="Fixture echo")
        entries.first.click()
        frame = None
        for _ in range(60):
            frame = next((f for f in page.frames if f != page.main_frame and f.query_selector("#go")), None)
            if frame:
                break
            page.wait_for_timeout(250)
        check(frame is not None, "the fixture view is rendered in a frame under the sandbox origin")
        if frame:
            until(frame, "() => document.getElementById('greeting').textContent !== '(waiting)'", 15)
            greeting = frame.inner_text("#greeting")
            check("hello from the fixture" in greeting, "tool-result reached the view (the linked read-only tool ran on open)", greeting)
            frame.fill("#word", "bridge")
            frame.click("#go")
            until(frame, "() => document.getElementById('out').textContent !== '(none yet)'", 15)
            out = frame.inner_text("#out")
            check(out == "BRIDGE!", "a tools/call from the view went through the host to the server and back", out)
            calls = page.evaluate("window.desktop.audit.filter(a => a.what === 'tools/call').map(a => a.tool)")
            check("shout" in calls, "the host audit log records the call", str(calls))
    bad = [t for k, t in console if "Content Security Policy" in t or "Refused to" in t]
    check(not bad, "no CSP violation in the page's console", "; ".join(bad)[:200])
    b.close()

sys.exit(1 if fails else 0)
