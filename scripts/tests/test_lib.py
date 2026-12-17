"""lib.sh's small readers and manager_shadow's labelling (analysis 2026-12-17, 4.4), offline. Run: python3 -I scripts/tests/test_lib.py"""
import os, pathlib, subprocess, sys, tempfile

root = pathlib.Path(__file__).resolve().parents[2]


def sh(script, env_file):
    env = {**os.environ, "SUBSTRATE_ENV_FILE": str(env_file)}
    return subprocess.run(["sh", "-c", f'. "$0"; {script}', str(root / "scripts/lib.sh")], env=env, capture_output=True, text=True).stdout


with tempfile.TemporaryDirectory() as tmp:
    f = pathlib.Path(tmp) / ".env"
    f.write_text("A=\"it's quoted\"\nB='a \"b\" c'\nC=plain\nD=don't\n")
    # only the quotes around a value go; quotes inside it stay
    assert sh("env_file_value A", f) == "it's quoted\n", sh("env_file_value A", f)
    assert sh("env_file_value B", f) == 'a "b" c\n', sh("env_file_value B", f)
    assert sh("env_file_value C", f) == "plain\n"
    assert sh("env_file_value D", f) == "don't\n", sh("env_file_value D", f)

# a part with no checked: has no pin; it never takes the next part's
with tempfile.TemporaryDirectory() as tmp:
    (pathlib.Path(tmp) / "scripts").mkdir()
    (pathlib.Path(tmp) / "repos.yaml").write_text(
        "first:\n  url: https://example.invalid/first\nsecond:\n  url: https://example.invalid/second\n  checked: abc123\n")
    import shutil
    shutil.copy(root / "scripts/lib.sh", pathlib.Path(tmp) / "scripts/lib.sh")
    for d in ("runtime", "secrets"):
        shutil.copytree(root / "scripts" / d, pathlib.Path(tmp) / "scripts" / d)
    env = {**os.environ, "SUBSTRATE_ENV_FILE": str(pathlib.Path(tmp) / ".env")}
    run = lambda name: subprocess.run(["sh", "-c", f'. "$0"; pin_of {name}', f"{tmp}/scripts/lib.sh"], env=env,
                                      capture_output=True, text=True).stdout
    assert run("second") == "abc123\n", run("second")
    assert run("first") == "", run("first")

# sed -i and awk -i inplace change files, so the manager's turn did work
sys.path.insert(0, str(root / "scripts"))
import manager_shadow  # noqa: E402
bash = lambda cmd: manager_shadow._is_work("Bash", {"command": cmd, "description": "x"})
assert bash("sed -i 's/a/b/' f.txt"), "sed -i"
assert bash("sed --in-place 's/a/b/' f.txt"), "sed --in-place"
assert bash("awk -i inplace '{print}' f.txt"), "awk -i inplace"
assert not bash("sed -n 1,5p f.txt"), "sed -n reads"
assert not bash("awk '{print $1}' f.txt"), "awk reads"
# the runtime image checks every download it runs (Node's and uv's tarballs); the local chat model's image is pinned by digest
cf = (root / "deploy/runtime/Containerfile").read_text()
assert 'echo "${UV_SHA256}  /tmp/uv.tar.gz" | sha256sum -c -' in cf and "| tar" not in cf.split("uv-x86_64")[1].split("\n")[0], "uv unchecked"
import yaml
llm = yaml.safe_load((root / "deploy/compose.yaml").read_text())["services"]["local-llm"]["image"]
assert "@sha256:" in llm, llm
print("test_lib: ok")
