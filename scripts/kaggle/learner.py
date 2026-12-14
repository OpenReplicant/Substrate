"""The learner's meter on Kaggle (2x T4): push the bench, wait, fetch its output, score it here.

    python3 -I scripts/kaggle/learner.py --words WORDS --answers ANSWERS [--graphboard COMMIT] [--name NAME] [--collect]
    python3 -I scripts/kaggle/learner.py --words WORDS --picks [--graphboard COMMIT]    Morphogen's run: the picks

Measures the learner's two skills at a graphboard commit (default: repos.yaml's pin) on WORDS, a words file for
graphboard's bench/terms.py. The notebook (`run.py`, with JOB filled in) runs as a private notebook
KAGGLE_USERNAME/substrate-learner-bench; it gets the words, never ANSWERS, which are scored here with that commit's
bench/terms_score.py. Prints one JSON line: term, match, decided and cases on the practice set (the packs' own words) and on the
held-out words, and System 1's share of each skill's steps.
Output in LEARNER_HOME/../bench/NAME (default ~/.local/share/substrate/bench/NAME), not in this repository.

Needs on Kaggle, private to the account: the dataset KAGGLE_USERNAME/substrate-keys (nvidia_api_key, System 2's key),
the dataset KAGGLE_USERNAME/pplx-decider-v13-v4-noncausal (DECIDER_MODEL), and the notebook
KAGGLE_USERNAME/metasoar-build-llama-b12627 (llama.cpp b12627). Needs here: the Kaggle CLI (its own token, which
nothing here reads) and the Substrate commit pushed, since the notebook clones it.
"""
import argparse, glob, hashlib, json, os, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def env(name):
    """A setting through lib.sh's env_value (never a secret here)."""
    return subprocess.run(["sh", "-c", f". scripts/lib.sh; env_value {name} || true", "scripts/x"], cwd=ROOT,
                          capture_output=True, text=True).stdout.strip()


def git(*a, cwd=ROOT):
    return subprocess.run(["git", *a], cwd=cwd, capture_output=True, text=True, check=True).stdout.strip()


def kaggle(*a, check=True):
    r = subprocess.run([shutil.which("kaggle") or "kaggle", *a], capture_output=True, text=True)
    if check and r.returncode:
        raise SystemExit(f"kaggle {' '.join(a)}: {r.stdout}{r.stderr}")
    return r.stdout + r.stderr


def share(folder):
    """Of each skill's steps in its traces, the share System 1 settled."""
    out = {}
    for skill in ("adopt-term", "match-terms"):
        actors = [s.get("actor") for f in glob.glob(f"{folder}/learner/{skill}/traces/*.json")
                  for s in json.load(open(f)).get("steps", [])]
        if actors:
            out[skill] = {"s1": round(actors.count("s1") / len(actors), 3), "steps": len(actors)}
    return out


def push(a, user, slug, substrate, graphboard):
    """Write the notebook with this job filled in and push it."""
    model = env("DECIDER_MODEL")
    path = os.path.join(env("DECIDER_MODELS_DIR"), model)
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 24), b""):
            digest.update(b)
    uv = subprocess.run(["uv", "--version"], capture_output=True, text=True, check=True).stdout.split()[1]
    job = {"name": a.name, "substrate": substrate, "graphboard": graphboard, "uv": uv, "decider": model,
           "decider_sha256": digest.hexdigest(), "system2": env("SYSTEM2_MODEL") or env("CASCODE_S2_MODEL"),
           "words": open(a.words).read()}
    with tempfile.TemporaryDirectory() as d:
        src = open(os.path.join(HERE, "run.py")).read().replace("JOB = {}  # written by learner.py",
                                                                f"JOB = {json.dumps(job)}")
        open(os.path.join(d, "run.py"), "w").write(src)
        json.dump({"id": slug, "title": "substrate learner bench", "code_file": "run.py", "language": "python",
                   "kernel_type": "script", "is_private": "true", "enable_gpu": "true", "enable_tpu": "false",
                   "enable_internet": "true", "machine_shape": "", "competition_sources": [], "model_sources": [],
                   "dataset_sources": [f"{user}/substrate-keys", f"{user}/pplx-decider-v13-v4-noncausal"],
                   "kernel_sources": [f"{user}/metasoar-build-llama-b12627"]},
                  open(os.path.join(d, "kernel-metadata.json"), "w"))
        print(kaggle("kernels", "push", "-p", d, "--accelerator", "NvidiaTeslaT4", "-t", str(a.timeout)).strip(),
              file=sys.stderr)


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--words", required=True)
    ap.add_argument("--answers", help="scored here; never sent")
    ap.add_argument("--picks", action="store_true", help="print the picks instead of scoring them: Morphogen's "
                    "run, piped to the scorer (bench/terms_score.py) by the judge")
    ap.add_argument("--graphboard", help="the commit measured (default: repos.yaml's pin); it must be on GitHub")
    ap.add_argument("--name", default=time.strftime("learner-%Y%m%d-%H%M%S"))
    ap.add_argument("--timeout", type=int, default=11 * 3600, help="seconds (Kaggle's limit is 12 h a session)")
    ap.add_argument("--collect", action="store_true", help="push nothing: wait for the run already pushed, then "
                    "download and score it (give the same --name and --graphboard)")
    a = ap.parse_args()
    if not (a.answers or a.picks):
        raise SystemExit("--answers or --picks")
    user = env("KAGGLE_USERNAME")
    if not user:
        raise SystemExit("KAGGLE_USERNAME is empty: set it in .env")
    substrate = git("rev-parse", "HEAD")
    if not git("branch", "-r", "--contains", substrate):
        raise SystemExit(f"Substrate {substrate[:7]} is not pushed; the notebook clones it")
    pins = open(os.path.join(ROOT, "repos.yaml")).read().split("graphboard:", 1)[1]
    graphboard = a.graphboard or pins.split("checked:", 1)[1].split()[0]
    slug = f"{user}/substrate-learner-bench"
    if not a.collect:
        push(a, user, slug, substrate, graphboard)
    t = time.time()
    while True:
        s = kaggle("kernels", "status", slug, check=False)
        if any(w in s.lower() for w in ("complete", "error", "cancel")):
            break
        time.sleep(60)
    print(s.strip(), f"after {time.time() - t:.0f} s", file=sys.stderr)
    home = env("LEARNER_HOME") or os.path.expanduser("~/.local/share/substrate/learner")
    dest = os.path.join(os.path.dirname(os.path.realpath(home)), "bench", a.name)
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    kaggle("kernels", "output", slug, "-p", dest, check=False)
    out = os.path.join(dest, "out")
    if not os.path.exists(os.path.join(out, "picks.out")):
        raise SystemExit(f"no picks: see the logs in {dest}")
    if a.picks:
        sys.stdout.write(open(os.path.join(out, "picks.out")).read())
        return
    def scored(scorer, answers):
        with open(os.path.join(out, "picks.out")) as f:
            got = json.loads(subprocess.run(["uv", "run", "--quiet", "--script", scorer, "--answers", answers],
                                            stdin=f, capture_output=True, text=True, check=True).stdout)
        return {k: v for k, v in got.items() if k != "per_case"}

    with tempfile.TemporaryDirectory() as d:   # that commit's scorer; the packs' own words are the practice set
        subprocess.run(["git", "clone", "-q", "https://github.com/OpenReplicant/Graphboard", f"{d}/g"], check=True)
        git("checkout", "-q", graphboard, cwd=f"{d}/g")
        scorer = f"{d}/g/bench/terms_score.py"
        subprocess.run(["uv", "run", "--quiet", "--script", scorer, "--export-packs", f"{d}/practice"], check=True,
                       capture_output=True)
        summary = {"practice": scored(scorer, f"{d}/practice/answers.yaml"), "heldout": scored(scorer, a.answers)}
    print(json.dumps({"name": a.name, "graphboard": graphboard, **summary, "s1_share": share(out), "output": dest}))


if __name__ == "__main__":
    main()
