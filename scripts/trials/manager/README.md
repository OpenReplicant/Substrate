# PM-1a: a labelled routing-decision trial

Salvaged 2026-12-10 from closed PR #34 (data and scorer only; its design, S-223, was never adopted, and `docs/manager-agent.md` is not on main: it is at `refs/pr/34`). The comments in these files that point at that doc, S-223/S-224, "the kernel" and `kernel_search` are history; the portfolio fixture still lists a `kernel` project and a `kernel_search` tool, which the offline test never calls out to.

## What it is

A set of made-up but faithful scenarios (paraphrases of requests sent across four projects in the sessions of 2026-11-25 to 2026-11-27), replayed against a fixture portfolio. For each, a manager must route: start a worker, message or stop one, open a decision, ask, answer, or acknowledge. Labels were written before any arm ran.

- `scenarios.json`: 43 v1 scenarios (PM-1a), each with `expected` (action, project, runner, escalate).
- `scenarios-v2-proposed.json`: 220 v2 scenarios, **still "proposed", pending the owner's confirmation** (`scenarios-v2-review.md`). Each carries a label, `label_confidence` and `label_reason`. They are not an active benchmark.
- `split.json` / `split.py` / `split_v2.py`: a seeded train 20 / dev 10 / held-out 13 split of v1 (held-out ids kept as a hash), and the family-preserving v2 split.
- `score.py`: the frozen scorer (hashes in `results/pm1a-scoring-frozen.json`, checked by `freeze.py`). `stub_pm.py` is the manager's nine tools as an MCP stub that only records calls.

- `talker-cases.json` and `talker.py` (S-311): twenty requests labelled with the manager's first move (answer, do, handoff, track; labels proposed until the owner confirms them), and a scorer that reads that move from a turn's tool calls. They test the manager as a talker and delegator, so the same cases can be run on smaller models and other harnesses (`morphogen/manager-harness.catalog.yaml`). Not yet run.

## Results (copied from `results/pm1a-2026-11-27.md` and the Kaggle files; one run per scenario, 95% bootstrap over scenarios)

| Arm | Routing accuracy | Notes |
|---|---|---|
| Haiku 5.5 (baseline) | 81.4% [70, 93] | escalation precision 82.4%, recall 92.9%; median reply 3.7 s; did the work itself in 0 of 43 |
| Inkling | 69.8% [56, 84] | -11.6 points vs Haiku, paired [-27.9, +4.7]; median reply 55.7 s, about 15x Haiku's latency; project accuracy 93.9% (best), over-asks (escalation precision 60.9%) |
| LFM3 | 20.9% [9, 33] | -60.5 points vs Haiku, paired [-74.4, -46.5]; 10 scenarios looped, 3 hit an 8,192-token serving limit |

The Morphogen/GEPA cell (`results/gepa-2026-11-27.md`, `results/judge-2026-11-27.md`): the optimised prompt's held-out verdict (13 scenarios, 3 paired runs each) was **REFUSE** (routing -2.6 pt, paired 95% [-10.3, +5.1]).

## How to score

Offline, no model calls (a fake driver and the stub): `python3 -I scripts/tests/test_manager_trial.py` (also run by `scripts/test.sh`).

Score saved traces again: `python3 -I scripts/trials/manager/replay.py rescore <results json>`. Compare arms: `replay.py report <arm-a.json> <arm-b.json>`. A live replay (`replay.py run --driver ... --label ...`) calls a model and is not part of the tests.

## Intended next use

A labelled routing-decision workload for Cascode: routing as a cascade decision, with a decision model first and escalation to System 2. Haiku's numbers above are the System 2 baseline. Labels stay with the scorer and never reach a decision. A workload adapter (scenario text and fixture portfolio in, a routing action out) is not written yet.
