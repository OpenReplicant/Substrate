# The assistant, mapped (2026-12-21)

The map is [catalog/assistant.yaml](../catalog/assistant.yaml), named by [catalog-info.yaml](../catalog-info.yaml). It holds
only what we can change here, or measure to decide a change (S-336). It was made from the files and the ledger's kinds,
times and counts, with the stack down; no message was read, and nothing was run to measure it.

## What it is for, and what we know

| Measure (`assistant.exs`) | Target | Seen so far |
| --- | --- | --- |
| Result: Pete's word on it | none | look-ups 15 of 16 right, in a scratch copy (S-334); nothing from real use |
| Time to the answer | none | a plain reply 2.5 s, a look-up 57 s (median), in the same trial; the coder 3 to 14 minutes a job |
| Cost, dollars a message | none | 0, all models are local |

## What may vary

| Part | Where | Can it be changed and judged alone? |
| --- | --- | --- |
| Prompt | `deploy/assistant/prompt.md` | yes, once there are cases |
| Model, caps | `deploy/recipes.json` | yes, once there are cases |
| Coder's prompt and settings | `deploy/coder/` | yes, once there are cases |
| Reader's prompt | `deploy/assistant/reader.md` (S-337) | yes, on the look-up cases |
| Reader's caps, memory, researcher, hand-over to the coder | all in `deploy/assistant/assistant.exs` | no: one file holds them all |
| Model server's settings (threads, cache, context) | `LOCAL_LLM_ARGS` in `.env` | no: not in git, so no candidate can carry them |

## What the map shows, as work

As drawn on the morning of 2026-12-21. Since then (S-337): look-up cases exist and are kept outside the repository, with their
runner in `cases/lookup/` (1); slow answers are watched, and become a work item (2); the reader's prompt has a file of its own
(4). No part has a `run` yet, so nothing is judged.

1. **No test cases are kept.** S-333 and S-334 were measured on about 30 messages and 8 look-ups, in a scratch copy; the cases
   are not in this repository or Cascode's. So no change to the prompt, reader or model can be compared with those results.
   Everything below waits on this.
2. **No measure has a target, and none is watched.** Morphogen watches one thing, the gateway's share of errors
   (`kpis.json`). A slow or wrong assistant raises nothing.
3. **There is no real use to learn from.** The ledger holds five messages, all from 2026-12-20 before 07:08, and the present
   design (S-331) was committed at 07:51.
4. **Four parts share one file,** so the reader, the likeliest thing to tune, cannot be changed without opening the rest.
5. **One model serves everyone, one request at a time** (`-np 1`): the assistant waits while a sub-agent thinks. This looks
   like the limit on time, but that is inferred, not measured.
6. **One interface of 15 has a test here** (`coder-changes`, and only the side that takes the patch). Cascode's own tests are
   not counted.

## Questions for Pete

- What must the assistant be good at first: look-ups, handing over code, or conversation?
- How long may a look-up take before it is a failure?
- May the test cases use your real questions, or only made-up ones?

## What the format could not say

- Whether a goal is intended, observed or still open: `spec.morphogen` has no field for it, so it is in the tables above.
- A setting that lives in `.env` or in an Elixir file: `change` takes settings in Python, YAML, JSON and TOML only.
