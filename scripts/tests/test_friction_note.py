"""S3: the friction instruction matches graphboard's real `note` tool at the pinned commit.
The tool is note(words, source="the user"): any source string is kept, and the note lands in <board>/notes/<time>.md,
headed "# From <source>, <time>", words from line 3. The agent's memory board is <root>/memory, so memory/notes/."""
import pathlib, re, subprocess, sys, tempfile

root = pathlib.Path(__file__).resolve().parents[2]
pin = re.search(r"^graphboard:.*?checked:\s*(\w+)", (root / "repos.yaml").read_text(), re.S | re.M).group(1)
repo = next((d for d in (root / "repos/graphboard", root.parent / "graphboard") if (d / ".git").exists()), None)
if repo is None or subprocess.run(["git", "-C", str(repo), "cat-file", "-e", pin + "^{commit}"], capture_output=True).returncode:
    print("test_friction_note: graphboard clone or pin absent, skipped"); sys.exit(0)

with tempfile.TemporaryDirectory() as src, tempfile.TemporaryDirectory() as board:
    tar = subprocess.run(["git", "-C", str(repo), "archive", pin], capture_output=True, check=True).stdout
    subprocess.run(["tar", "-x", "-C", src], input=tar, check=True)
    sys.path.insert(0, src)
    import graphboard
    path = graphboard.save_note(board, "FRICTION: it blocked me", "friction")
    assert path.parent == pathlib.Path(board) / "notes", path
    lines = path.read_text().splitlines()
    assert lines[0].startswith("# From friction,") and lines[2] == "FRICTION: it blocked me", lines
    assert "def note(words: str, source" in (pathlib.Path(src) / "mcp_server.py").read_text()
print("test_friction_note: ok")
