"""The desktop's browser end-to-end check (D6). Runs INSIDE the Playwright container (scripts/tests/desktop_e2e.sh starts it,
on the host's network, against the desktop that scripts/desktop.sh brought up). Prints one evidence line per check; exit 1 on a failure.

    python3 desktop_e2e.py BASE_URL [SHOTS]   e.g. http://127.0.0.1:8100 /shots (screenshots: home, one view, two views, 1000px wide)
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


shots = sys.argv[2] if len(sys.argv) > 2 else ""   # a folder for screenshots (optional)


def shot(name):
    if shots:
        page.screenshot(path=f"{shots}/{name}.png")
        print(f"     screenshot {shots}/{name}.png", flush=True)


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
    page.set_viewport_size({"width": 1400, "height": 900})
    page.goto(base + "/")
    until(page, "() => !!window.desktop && document.querySelectorAll('#home .card').length >= 1")
    until(page, "() => ![...document.querySelectorAll('#home .status-text')].some(s => s.innerText.includes('Connecting'))")
    cards = page.evaluate("""() => [...document.querySelectorAll('#home .card')].map(c => ({
        server: c.querySelector('h2').innerText, status: c.querySelector('.status-text').innerText,
        views: [...c.querySelectorAll('.open-view')].map(e => e.innerText)}))""")
    for c in cards:
        print("     home:", c["server"], c["status"], c["views"], flush=True)
    check(any(c["views"] for c in cards), "the home screen lists views from the servers that declare them")
    fx = [c for c in cards if c["server"].lower() == "fixture"]
    check(bool(fx) and "Fixture echo" in fx[0]["views"], "the fixture server's view is listed")
    check(all(c["status"] == "Running" for c in cards), "every server is reachable through the proxy",
          "; ".join(f"{c['server']}: {c['status']}" for c in cards))
    shot("home")

    def layout():
        return page.evaluate("JSON.stringify(window.desktop.layout)")

    def count(where):
        return page.evaluate(f"window.desktop.groups().filter(g => g.location === '{where}').length")

    # the MCP servers' views (Start also lists the web UIs, which have no view handshake)
    view_titles = page.evaluate("[...window.desktop.servers.values()].flatMap(s => [...s.views.values()].map(v => v.title))")

    def start_items():   # Start's (the taskbar's menu) items for the MCP views, in its order
        page.click("#start")
        page.locator("#start-menu").wait_for(state="visible")
        page.wait_for_timeout(300)
        items = page.locator("#start-menu .start-item")
        titles = items.evaluate_all("els => els.map(e => (e.querySelector('span') || e).textContent)")
        return [(t, items.nth(i)) for i, t in enumerate(titles) if t in view_titles]

    # open each view from Start and see its handshake (ui/initialize) land in the host's audit log
    names = [t for t, _ in start_items()]
    page.keyboard.press("Escape")
    for i, name in enumerate(names):
        start_items()[i][1].click()
        try:
            until(page, "() => window.desktop.audit.some(a => a.what === 'ui/initialize')", 15)
            check(True, f"opened '{name}': the view completed ui/initialize")
        except Exception:
            check(False, f"opened '{name}': the view completed ui/initialize")
        page.evaluate("window.desktop.audit.length = 0")
        if i == 0:
            check(count("floating") == 1 and count("grid") == 0, "the first view opens as a window floating over the home screen",
                  f"{count('floating')} floating, {count('grid')} docked")
            page.wait_for_timeout(800)
            shot("one-view")
        if i == 1:
            check(count("floating") == 2, "the second view opens as a second window", f"{count('floating')} floating")
            page.wait_for_timeout(800)
            shot("two-views")
    tasks = page.locator("#tasks button").count()
    check(tasks == len(names) and count("floating") == len(names), "each view is a window of its own with a button on the taskbar",
          f"{count('floating')} window(s), {tasks} button(s), {len(names)} view(s)")
    probs = page.evaluate("JSON.stringify(window.desktop.layout)")
    page.set_viewport_size({"width": 1000, "height": 760})
    page.wait_for_timeout(800)
    shot("width-1000")
    page.set_viewport_size({"width": 1400, "height": 900})

    # a saved layout with a tiny window is not restored: the desktop falls back to its default
    bad_layout = json.loads(probs)
    bad_layout["floatingGroups"] = [{"data": {"views": [], "id": "x"}, "position": {"left": 0, "top": 0, "width": 40, "height": 30}}]
    page.evaluate("l => localStorage.setItem('viewspace.layout.v2', l)", json.dumps(bad_layout))
    page.reload()
    until(page, "() => !!window.desktop && document.querySelectorAll('#home .card').length >= 1")
    page.wait_for_timeout(500)
    lay = json.loads(page.evaluate("JSON.stringify(window.desktop.layout)") or "{}")
    check(not any(g.get("position", {}).get("width", 999) < 320 for g in lay.get("floatingGroups") or []), "a saved layout with a tiny window is not restored")

    # the fixture view: a tool call through the bridge returns
    if fx:
        next(it for t, it in start_items() if t == "Fixture echo").click()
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
