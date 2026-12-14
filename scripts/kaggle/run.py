"""Kaggle: the learner's bench on 2x T4. Pushed by `scripts/kaggle/learner.py`, which writes JOB below; not run locally.

1. Substrate cloned at the job's commit (public), with repos.yaml's graphboard pin set to the job's graphboard commit:
   the candidate measured. Cascode and Cognee at Substrate's pins.
2. llama-server from the build notebook (llama.cpp b12627, the version deploy/compose.yaml runs), attached as a kernel
   source. The decider (System 1) from a private dataset, checked against its SHA-256, on GPU 0 with compose's
   flags; the embedder from Hugging Face, checked, on GPU 1. No gateway: Cascode reaches the decider directly, and
   System 2 (`nim/...`) reaches NVIDIA NIM with the key from a private dataset.
3. Cognee by `scripts/memory.sh --no-models --no-learner`, as on the owner's PC, with a throwaway .env.
4. The two learner skills by `cascode serve`, as memory.sh serves them, then the catalog loaded and the job's words put
   through `bench/terms.py`. The answers never come here: scoring is local.
5. The picks, the learner's decisions and traces, and the logs copied to /kaggle/working/out/.
"""
import glob, hashlib, json, os, secrets, shutil, subprocess, sys, time, urllib.request

JOB = {}  # written by learner.py
T0 = time.time()
OUT = "/kaggle/working/out"
TMP = "/kaggle/tmp"
SUB = f"{TMP}/Substrate"
MODELS = f"{TMP}/models"
EMBED = ("Qwen/Qwen3-Embedding-0.6B-GGUF", "Qwen3-Embedding-0.6B-Q8_0.gguf",
         "06507c7b42688469c4e7298b0a1e16deff06caf291cf0a5b278c308249c3e439")
DECIDER_PORT, EMBEDDER_PORT, COGNEE_PORT, ADOPT_PORT, MATCH_PORT = 8081, 8094, 8096, 8098, 8099
times = {}


def log(*a):
    print(f"[{time.time() - T0:7.0f}s]", *a, flush=True)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 24), b""):
            h.update(b)
    return h.hexdigest()


def sh(cmd, **kw):
    """A command through Substrate's lib.sh (env_value, pinned), from the clone's root."""
    return subprocess.run(["sh", "-c", ". scripts/lib.sh; " + cmd, "scripts/x"], cwd=SUB, check=True,
                          capture_output=True, text=True, **kw).stdout.strip()


def up(url, proc, name, tries=600):
    for _ in range(tries):
        try:
            with urllib.request.urlopen(url, timeout=5):
                return
        except Exception:
            pass
        if proc is not None and proc.poll() is not None:
            raise SystemExit(f"{name} exited; see {name}.log")
        time.sleep(2)
    raise SystemExit(f"{name}: nothing answers on {url}")


def main():
    log("job", json.dumps({k: v for k, v in JOB.items() if k != "words"}))
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(MODELS, exist_ok=True)
    subprocess.run(["nvidia-smi", "--query-gpu=index,name,memory.total", "--format=csv"], check=False)

    t = time.time()
    subprocess.run(["git", "clone", "-q", "https://github.com/OpenReplicant/Substrate", SUB], check=True)
    subprocess.run(["git", "-C", SUB, "checkout", "-q", JOB["substrate"]], check=True)
    pins = open(f"{SUB}/repos.yaml").read().splitlines()
    i = pins.index("graphboard:")
    j = next(k for k in range(i, len(pins)) if pins[k].strip().startswith("checked:"))
    pins[j] = f"  checked: {JOB['graphboard']}"
    open(f"{SUB}/repos.yaml", "w").write("\n".join(pins) + "\n")
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", f"uv=={JOB['uv']}"], check=True)
    graphboard, harness = sh("pinned graphboard"), sh("pinned cascode")
    log("graphboard", graphboard, "cascode", harness)
    times["clone"] = round(time.time() - t)

    t = time.time()
    subprocess.run(["curl", "-sSfL", "--retry", "5", "-o", f"{MODELS}/{EMBED[1]}",
                    f"https://huggingface.co/{EMBED[0]}/resolve/main/{EMBED[1]}"], check=True)
    assert sha256(f"{MODELS}/{EMBED[1]}") == EMBED[2], "embedder sha256"
    decider = glob.glob(f"/kaggle/input/**/{JOB['decider']}", recursive=True)[0]
    assert sha256(decider) == JOB["decider_sha256"], "decider sha256"
    times["models"] = round(time.time() - t)

    built = os.path.dirname(glob.glob("/kaggle/input/**/llama-server", recursive=True)[0])
    llama = f"{TMP}/llama"   # inputs are mounted read-only: copy before marking it executable
    shutil.copytree(built, llama, dirs_exist_ok=True)
    os.chmod(f"{llama}/llama-server", 0o755)
    procs = []
    for name, model, port, dev, flags in (
            ("decider", decider, DECIDER_PORT, "0", "-ngl 99 -c 8192 -np 1 -b 4096 -ub 4096"),
            ("embedder", f"{MODELS}/{EMBED[1]}", EMBEDDER_PORT, "1",
             "--alias qwen3-embedding --embeddings --pooling last -ngl 99 -c 8192 -ub 8192 -b 8192 -np 1")):
        p = subprocess.Popen([f"{llama}/llama-server", "-m", model, "--host", "127.0.0.1", "--port", str(port),
                              *flags.split()], env=dict(os.environ, CUDA_VISIBLE_DEVICES=dev, LD_LIBRARY_PATH=llama),
                             stdout=open(f"{OUT}/{name}.log", "w"), stderr=subprocess.STDOUT)
        procs.append(p)
        up(f"http://127.0.0.1:{port}/health", p, name)
        log(name, "up on", port)

    # Cognee, as on the owner's PC: memory.sh with a throwaway .env (it makes COGNEE_API_KEY into it)
    with open(f"{SUB}/.env", "w") as f:
        f.write(f"COGNEE_HOME={TMP}/cognee\nCOGNEE_PORT={COGNEE_PORT}\nEMBEDDER_PORT={EMBEDDER_PORT}\n"
                f"COGNEE_PASSWORD={secrets.token_urlsafe(24)}\nCOGNEE_API_KEY=\n")
    os.chmod(f"{SUB}/.env", 0o600)
    t = time.time()
    cognee = subprocess.Popen(["scripts/memory.sh", "--no-models", "--no-learner"], cwd=SUB,
                              stdout=open(f"{OUT}/cognee.log", "w"), stderr=subprocess.STDOUT)
    procs.append(cognee)
    up(f"http://127.0.0.1:{COGNEE_PORT}/health", cognee, "cognee", tries=1800)
    for _ in range(150):
        key = sh("env_value COGNEE_API_KEY || true")
        if key:
            break
        time.sleep(2)
    else:
        raise SystemExit("Cognee made no API key; see cognee.log")
    times["cognee"] = round(time.time() - t)
    log("cognee up")

    t = time.time()
    if not os.path.exists(f"{harness}/.venv/bin/cascode"):
        subprocess.run(["uv", "venv", "-q", "--python", "3.12", f"{harness}/.venv"], check=True)
        subprocess.run(["uv", "pip", "install", "-q", "--python", f"{harness}/.venv/bin/python", f"{harness}[mcp]"],
                       check=True)
    nim = open(glob.glob("/kaggle/input/**/nvidia_api_key", recursive=True)[0]).read().strip()
    env = {k: v for k, v in os.environ.items() if not k.startswith("CASCODE_GATEWAY")}
    env["NVIDIA_API_KEY"] = nim
    for skill, port in (("adopt-term", ADOPT_PORT), ("match-terms", MATCH_PORT)):
        p = subprocess.Popen([f"{harness}/.venv/bin/cascode", "serve", "--skill", f"skills/learner/{skill}",
                              "--arm", "pair_step", "--s1-wire", "systemone",
                              "--s1-model", f"http://127.0.0.1:{DECIDER_PORT}", "--s2-model", JOB["system2"],
                              "--calibration", "auto", "--port", str(port), "--out", f"{OUT}/learner/{skill}"],
                             cwd=graphboard, env=env, stdout=open(f"{OUT}/{skill}.log", "w"), stderr=subprocess.STDOUT)
        procs.append(p)
        up(f"http://127.0.0.1:{port}/health", p, skill)
    times["learner"] = round(time.time() - t)
    log("learner up")

    board = f"{TMP}/bench/board"
    os.makedirs(board, exist_ok=True)
    open(f"{TMP}/bench/graphboard.yaml", "w").write(f"cognee: http://127.0.0.1:{COGNEE_PORT}\n")
    open(f"{TMP}/bench/words.yaml", "w").write(JOB["words"])
    benv = dict(os.environ, COGNEE_API_KEY=key)
    uv = ["uv", "run", "--quiet", "--script"]
    t = time.time()
    subprocess.run([*uv, f"{graphboard}/graphboard.py", "ontologies", "load"], cwd=board, env=benv, check=True)
    times["catalog"] = round(time.time() - t)
    terms = f"{graphboard}/bench/terms.py"
    match = ["--match", f"http://127.0.0.1:{MATCH_PORT}"] if "--match" in open(terms).read() else []
    t = time.time()
    with open(f"{OUT}/picks.out", "w") as f:
        r = subprocess.run([*uv, terms, "--at", board, "--learner", f"http://127.0.0.1:{ADOPT_PORT}", *match,
                            "--words", f"{TMP}/bench/words.yaml", "--packs", "--out", f"{OUT}/picks.jsonl"],
                           cwd=board, env=benv, stdout=f)
    times["bench"] = round(time.time() - t)
    for p in procs:
        p.terminate()
    times["total"] = round(time.time() - T0)
    json.dump({"job": {k: v for k, v in JOB.items() if k != "words"}, "seconds": times, "returncode": r.returncode},
              open(f"{OUT}/job.json", "w"), indent=1)
    log("done", json.dumps(times))
    sys.exit(r.returncode)


main()
