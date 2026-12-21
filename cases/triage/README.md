# Cases for triage

Made-up but faithful messages (paraphrases of requests sent across four projects, 2026-11-25 to 2026-11-27), each with the
decision a manager should take: start, message or stop a worker, open a decision, ask, answer, or acknowledge. They are to
be the first cases of the `triage` cell (the re-plan, step 10). Labels stay with whoever scores and never reach a
decision: this folder is outside what the assistant may read.

- `scenarios.json`: 43 cases, each with `expected` (action, project, runner, escalate), labelled before anything ran.
- `scenarios-v2-proposed.json`: 220 more, **proposed, waiting for the owner's review** (`scenarios-v2-review.md`), each
  with `label_confidence` and `label_reason`.
- `split.json`: a seeded split of the 43 into train 20, dev 10 and held-out 13 (held-out ids as a hash).
- `portfolio_fixture.json`: the projects and workers the messages are about.

The actions are not the assistant's classes (it has one, S-332), so using them needs either a mapping or new labels.

The runner, scorer and results are at the tag `archive/scripts-1`, in `scripts/trials/manager`. On the 43, one run each:
Haiku 5.5 routed 81.4% right (95%: 70 to 93), Inkling 69.8% (56 to 84), LFM3 20.9% (9 to 33).
