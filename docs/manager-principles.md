# Manager principles

Salvaged 2026-12-10 from closed PR #34 (its design S-223 was never adopted; its S-224 number collides with main's). Under current decisions routing is a cascade decision (a decision model first, System 2 on escalation), not a chat LLM's; who builds a manager is the user's and the dogfood agent's choice.

These are the parts of the design that hold whatever the stack. The trial data and scorer are in `scripts/trials/manager/`.

## The manager

- It is a router with a ledger. It knows every project, hands work to workers, and answers the person. It has no work tools: no shell, no file edit, no subagent. An instruction not to work does not hold; taking the tools away does.
- Anything that would take more than a few tool calls becomes a worker. A turn cap (a hook that denies the ninth call with "hand this to a worker") backs this up, and its denials are counted.
- State lives outside the manager (a portfolio of projects, workers and decisions). The manager reads it before answering about state and can be restarted with nothing lost.
- The server, not the manager, checks a start: the project must exist, the runner and gate come from the project's class, and the brief must fill its fields (objective, output, boundaries, done when). When two projects fit, it asks.

## Workers

*Current direction, 2026-12-17 (S-308):* a gap the manager has no action, skill or observer for becomes an intent with its
own success test, matched to a worker of the user's choice (any LLM and harness), so the manager's System 2 never writes
code. A worker's change runs as provisional until Morphogen's judge decides.

- Workers are background sessions (later containers or scheduled runs), never subagents, each in its own worktree and branch. One writer per project at a time.
- A worker reports through one tool: a kind (progress, needs_input, done, failed), a summary of at most 300 words, and references (branch, pull request, results file), never contents or a transcript. The server refuses a longer summary or file contents.
- A worker opens a draft pull request, never a merge, a tag or a settings change. It reports needs_input and keeps working on what does not depend on the answer.
- Reports are claims. A worker's state comes from the supervisor, which does not depend on the worker remembering to report.

## The supervisor

*Current direction, 2026-12-17 (S-308):* the supervisor becomes Morphogen's keeper: a watcher on Cascode's loop under its
own OS user, with an Elixir orchestrator as its hands. It deploys only builds the CI judge signed and rolls back what
fails. The lines below still hold for watching workers.

- A small service outside the manager's reach applies the actuators (start, message, stop) and watches every runner on a short interval.
- It publishes each change of state: stalls (no change for a set time), failures with the log's last line, and stops at the usage limit, which it resumes one at a time after the reset and calls failed on a second failure.
- It caps concurrent workers and flips starts to "needs approval" when a project's daily token budget is spent. The manager never chooses the gate.

## The person

- Two kinds of thing wait on the person: gated actions (approve or reject) and questions (accept the proposed answer, edit it, respond, ignore). Neither the manager nor a worker can answer either.
- Notify only on transitions that need the person: needs_input, failed or stalled, a verdict ready, over budget. Starts, progress and resumed limits are not notifications.

## Done

- "Done" is decided by a judge with a clean context (Morphogen), never by the manager or the worker that did the work. Only a judge's verdict marks work verified, and the person merges. Verdicts by the author must be zero.

## Failure modes and guards

| Failure | Guard |
|---|---|
| The manager works itself | no tools, turn cap, delegation measured against labels |
| Wrong project, runner or a vague brief | the server refuses unknown projects and incomplete briefs; ask when ambiguous |
| Workers do not report | state from the supervisor; a finish with no done report opens a question |
| Context loss in the manager | the portfolio is the memory; unacknowledged events redeliver |
| Cost blow-up | worker cap, budgets, no manager-to-worker message loops |
| A worker approves its own work | a separate judge, a clean context |
| Two writers on one project | one writer per project, one worktree each |
| Stopped at the usage limit and forgotten | the supervisor's timed resume |
