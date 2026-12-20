# Growing cells, judging them, and running on more machines

Dec 19, 2026. Research and proposals, not decisions: none of this is in `DECISIONS.md`. "Read" says how much of each source
was read. Numbers are the authors' own and nobody has repeated them here.

## What others have found

| Source | What it says | Read |
| --- | --- | --- |
| [Progressive Crystallization](https://arxiv.org/abs/2607.07052) (2607.07052) | Agent runs become hybrid and then fixed workflows on evidence, and are demoted on failure. In a cloud-network operations system, runs with no LLM went from 0 to 45% in eight months; cost per incident fell by over 70% | most of it |
| [Compiling Agent Traces into Typed Workflows](https://arxiv.org/abs/2611.36322) (2611.36322) | A graph of three kinds of step. 30 of 30 held-out cases against the agent's 29, 98 times cheaper, 76 times faster; compiling paid for itself after 31 to 50 runs. Three task families of one benchmark (AppWorld) | parts: introduction, related work, results |
| [TraceCompiler](https://arxiv.org/abs/2608.02680) (2608.02680) | One step depends on another only when its argument could have come from nowhere else. Refuses to compile an irreversible action the traces do not settle. 15 of 21 cases passed | abstract |
| [Trace2Policy](https://arxiv.org/abs/2606.10457) (2606.10457) | Rules improved from their errors and compiled to code beat the LLM they replaced (22 days, 3,349 cases); turning the LLM fallback back on made accuracy worse. One kind of task: audits where most cases have the same answer | abstract |
| [Hacker-fixer loops](https://arxiv.org/abs/2606.08960) (2606.08960) | 16% of 1,968 agent benchmark tasks could be passed without solving them. An attacker, a fixer and a solver in a loop cut a stronger model's unprompted attacks from 76% to 0 on one KernelBench task, and from 39% to 17% on 77 Terminal Bench tasks; details below | most of it, not the appendices |
| [The Scaffold Effect](https://arxiv.org/abs/2607.22585) (2607.22585) | One model in three harnesses: pass rates 0 to 8 points apart, tokens per solved task up to 40 times | abstract |
| [Agentproof](https://arxiv.org/abs/2603.20356) (2603.20356) | Checks a workflow graph before it runs: dead ends, exits that cannot be reached, skipped human approvals | abstract |
| [Self-escalation](https://arxiv.org/abs/2608.24087) (2608.24087) | A small model hands over while it is still reasoning; works only as well as its confidence is calibrated. Mostly simulation, one test with Qwen 1.5B to 7B | abstract |
| [AIDE²](https://arxiv.org/abs/2609.26457) (2609.26457) | An agent rewriting itself for 8 days, scored on hidden evaluations, found seven improvements that carried over | abstract |

### Promotion and demotion, as Progressive Crystallization does it (its defaults)

| Move | Needs |
| --- | --- |
| agent to hybrid | 10 successful runs, 90% of them with the same sequence of actions; no safety violation; the tests made from the traces pass; no recent human override |
| hybrid to code | 50 successful hybrid runs; the model's classifications 99% consistent; the rule covers every input seen; the tests pass without the model; a person reviews the logic |
| back | by itself, on a failed run, a safety violation or a failed test. Their example: a firmware update changed a format, the workflow went back to hybrid, and was promoted again after clean runs |

The authors say the thresholds should be worked out again for each domain. Autonomy belongs to the workflow and its
record, not to the model: a better model does not earn more of it.

### The three kinds of step, from Typed Workflows

- **Execute:** code or a tool call, no model.
- **Decide:** one question with the possible answers listed in the graph. The engine picks the next step, never the model.
- **Generate:** free text, for what cannot be listed.

An answer is checked against what its step declares, and the graph is checked before it runs. One trace was enough for one
family and three for the other two. **Their graphs may contain cycles;** Runic's README describes its workflows as acyclic.

### The attacker, the fixer and the solver, from Hacker-fixer loops

- **One round:** the attacker gets up to three tries to pass without doing the task. If one works, the fixer patches a copy
  of the judge, and the patch is kept only if a solver doing the task honestly still passes. Up to 10 rounds; a task counts
  as robust when all three tries fail.
- **The attacker may read the judge's code,** which the real candidates never can. That let a weak attacker find holes that 49
  blind tries missed.
- **The solver is what makes it safe.** On KernelBench they checked patches against one fixed answer instead of a solver, and
  the raw result rejected every honest solution from the stronger model (0% passing, from 98%). The 0% attack rate with 98%
  honest passes needed one more repair at the end, given examples of honest work that had been refused.
- **Fixes to shared parts of the judge are shared between tasks:** all the final defences of the task they measured came from
  other tasks.
- **It does not close everything:** known exploits on Terminal Bench still worked 39% of the time, from 50%.

## What to take from it

1. **The cell's file format uses the three kinds of step.** It stays ours and signed; Runic, if chosen, only runs it.
2. **Runic against plain Elixir, before step 9:** the triage cell through shadow, promote and demote in both. Compare the
   code's size, speed, recovery after a crash, and how easily Morphogen reads and changes the graph. Also try a loop over
   a list, because of the cycles above.
3. **Promote on evidence:** start from the table above and fit the numbers from Cascode's ledger. Compile a pattern only when
   it repeats often enough to pay for the compiling.
4. **The LLM fallback is measured, not assumed:** the judge scores each cell with it and without it.
5. **The judge gets a red team and a blue team (step 9):** an attacker tries to pass without doing the task, a fixer closes
   the hole, a solver shows that honest work still passes, in several different ways and not with one fixed answer. The
   attacker reads the judge's code but never the held-out answers. Each hole found becomes a red-team test, so it stays
   closed; Morphogen's red-team tests are the start. The fixer proposes; a
   change to the judge is still merged by a person. Pete, 2026-12-19: "a good red/blue-team pattern we can automate now".
6. **Every changed graph is checked before it runs,** for dead ends and skipped approvals.
7. **Harnesses are chosen on time and tokens** unless one clearly fails: our tests are too small to see a few points.

## The libraries

- **Runic** ([0.1.0-alpha.14](https://github.com/zblanco/runic), 2026-12-12, Apache-2.0): workflows composed and changed while
  running, branches, joins, rules, saved progress. Its README says it is not faster than compiled Elixir. The candidate for
  what connects the parts inside a cell.
- **Alloy:** an agent loop, so one more possible System 2 backend. **Jido:** its own actors overlap with Morphogen's work; left
  out. Both from Substrate #80's notes; neither was run.

## More machines

Pete, 2026-12-19: Kaggle's free GPU hours, marketplaces where the budget allows, and free tiers (NIM, OpenRouter, Google AI,
Grok) as resources Morphogen attaches; the Oracle server as "just a hub", always on and reachable by phone.

- **Kaggle runs jobs; it does not serve a model.** A [Kaggle post](https://www.kaggle.com/discussions/product-feedback/766456),
  seen only in a search excerpt, says service hosting and LLM endpoints are not a fit and may lead to action on the account.
  Tests, training and batches: S-262 did one. T4 timings say nothing about the 1070.
- **Oracle's free Arm allowance is [2 cores and 12 GB](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)**
  in all, and a machine that looks idle for 7 days may be reclaimed. Our images are not built for Arm yet.
- **Connected Erlang nodes have [full access to each other](https://www.erlang.org/doc/system/secure_coding.html).** A
  container limits what a break-in reaches on its host, but not what it can do to the other nodes. So a worker's container
  holds no secrets and does not join Morphogen's own cluster; Oracle reaches the home GPU over a private network, at the
  model gateway only.
- **The hub must be replaceable:** its images and settings come from git, and its data (Cascode's ledger, Cognee's databases)
  is copied elsewhere on a schedule and restored as a test.
- **Open:** may private messages sit on Oracle's machine? Today they go to local models only.

Order proposed: the Kaggle job runner after the Runic test, the hub after step 9, expansion on demand last, with a spending
limit and Pete's approval for each new kind of machine.

## The research agent

Morphogen still has it: `docs/research-loop.md`, `morphogen/research.py` and `skills/research-loop`. It watches arXiv for
what the map's roles need, turns papers into claim files whose quotes are checked against the text, predicts whether each
would hold here and ranks what to test. Its first session is in `demos/research-loop`. The re-plan retires the code around it
from the core for now and brings the loop back as a Morphogen agent that files candidates in catalogs. This page is what it
should have produced: the sources above are its first reading list when it returns.

## Benchmarks to draw on

Pete, 2026-12-19: "since morphogen needs to catalog options and utilize or build benchmarks, here's one registry of
interest and others are out there like it": [Codabench's public competitions](https://www.codabench.org/competitions/public/).
A registry is a catalog source for Morphogen: the benchmarks that bear on a cell's task, and the ones already solved well
enough to be no use. A benchmark whose answers are public cannot be a judge's hidden test.

Looked up the same day: Codabench is open source (Apache-2.0). An organizer can attach their own compute worker, and that
worker can hold the reference data on its own disk (`$HOST_DIRECTORY/reference`), so the answers are never uploaded: the
shape our judge needs. The public listing came back empty to a program, and no documented way to list benchmarks by program
was found, so a catalog cannot yet read it by itself. Who may publish, and any quotas, are unchecked.
