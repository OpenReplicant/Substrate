# Workers: routing roles to anything that can do them

Dec 11, 2026 · @Pete

> Research, not a decision. Copied on 2026-12-11 from a Claude Doc (https://claude.ai/artifact/1By1pYhQinDfspjw5b8B5n). The owner's Dec 10 answers below are answers to a proposal; none is recorded in `DECISIONS.md`.

Pete's framing (Dec 10): "worker" is the label space for assigning models to roles. A task or role is routed to a worker, wherever it lives: a local process, a swarm container, an API service. A worker is not model-specific; it can also be a function, a script or an outside API. It fits a manager and organisation model: the manager over a sea of specialist workers with track records, executing workflows.

This came out of the [manager agent prior-art doc](manager-agent-prior-art.md), where the manager in Substrate is the front door and routes work to workers.

## How it could connect to what exists

These are suggestions, not decisions.

- **Placement:** the worker slot, widened from Substrate's runtime slot (`rt_up`, `rt_down`, `rt_status`, `rt_logs`, with Compose as the one backend today), says where each worker runs.
- **Routing:** Cascode's routing could match a task or role to a worker.
- **Track records:** Morphogen's verdicts could score workers, and graphboard could keep the history.

## Still to define

- **A short list of roles** that tasks are routed by.
- **One way of scoring results,** so that workers' track records compare fairly.

## Prior art

Every piece of the idea exists already, in four separate fields. Nobody packages all four together for a personal stack, so the work is joining them, not inventing any.

### 1. Routers that learn which model to send a task to

- [RouteLLM](https://arxiv.org/abs/2406.18665) (Berkeley, ICLR 2025, open source): learns from about 80k Chatbot Arena votes to choose between a strong and a weak model per query; reports over 2x lower cost at the same quality. Its four router types (similarity-weighted ranking, matrix factorisation, BERT, a small LLM classifier) are ready-made options.
- [BaRP](https://arxiv.org/abs/2510.07429v1) (2025): routes as a contextual bandit, learning only from the score and cost of the model it actually picked, which is the feedback a live system has. Reports beating offline routers by at least 12% on RouterBench.
- [Dueling-feedback routing](https://arxiv.org/html/2510.00841) (2025): learns from "which of these two answers is better" instead of absolute scores, which people find easier to give.
- [Not Diamond](https://docs.notdiamond.ai/docs/real-time-personalization): a hosted router that takes a 1 or 0 per answer and shifts routing toward what was rated well.
- [RouterBench](https://arxiv.org/abs/2403.12031) (ICML 2024): a shared benchmark for comparing routers on quality and cost.

**For Substrate:** the bandit framing (BaRP) fits workers best, since only the chosen worker's result is ever seen. Cascode's cascade already does the cheap-first, escalate-when-unsure half.

### 2. Routing to agents and roles, not just models

- [MasRouter](https://arxiv.org/abs/2502.11133) (ACL 2025): for a multi-agent system, chooses the collaboration mode, the roles and the model for each role in one learned controller; reports up to 52% lower overhead on HumanEval.
- [MoMA](https://arxiv.org/html/2509.07571v2) (2025): routes a query to a specialised agent when one fits and to a model of the right size otherwise, balancing predicted quality against cost.

**For Substrate:** this is the "worker, not model" idea, published. MoMA's "a specialist agent if one fits, otherwise a model" is close to Pete's framing.

### 3. Scoring results so records compare fairly

- [Chatbot Arena](https://arxiv.org/abs/2403.04132): ranks models by fitting Bradley-Terry scores to pairwise votes, with confidence intervals; it moved from online Elo to Bradley-Terry because the latter gives sounder estimates.
- [TrueSkill](https://www.microsoft.com/en-us/research/publication/trueskilltm-a-bayesian-skill-rating-system/) (Microsoft, NeurIPS 2006): a rating with its own uncertainty, so a new worker with three results is not ranked as if it had three hundred.
- Morphogen's judge already does the strictest form: the same held-out cases for every candidate, scored outside the candidate, with a statistical verdict.

**For Substrate:** records compare fairly when two things hold: every worker in a role is scored by the same scorer, and either on the same cases (Morphogen's held-out set) or by pairwise comparison (Bradley-Terry). A rating should carry its uncertainty, so routing can still try a new worker.

### 4. Sending work to workers wherever they run

- [Temporal task queues](https://docs.temporal.io/task-routing): work goes to a named queue and any worker polling it picks it up, on any host; a queue per capability (GPU, no GPU) routes by what a worker can do.
- [Celery routing](https://docs.celeryq.dev/en/main/userguide/routing.html): tasks are routed to named queues by rules, and workers subscribe to the queues they serve.
- [A2A Agent Cards](https://docs.cloud.google.com/agent-registry/a2a-protocol): a JSON card per agent with its endpoint and skills (id, description, tags, examples); a registry indexes the cards so a client can find an agent by skill.
- [Contract Net](https://en.wikipedia.org/wiki/Contract_Net_Protocol) (Smith, 1980): the classic manager announces a task, workers bid, the manager awards it. The "manager over specialist workers" shape is 45 years old.

**For Substrate:** a worker registry entry can take A2A's card shape (endpoint, skills as roles). The worker slot decides where it runs; a queue per role decouples the manager from where workers live.

## How implementable it looks

Very. The routing maths is the easy part and is published. The hard part is a scorer for each role: a way to turn a worker's result into a number that means the same thing whoever produced it. Roles with tests or a gold set (code, the manager's own routing via the 43 PM-1a scenarios) have one today. Open-ended roles (research, writing) need pairwise judgements, by Pete or a judge model.

## A smallest first version (suggestion)

1. **A registry file.** One entry per worker in A2A's card shape: id, roles, where it runs (a worker-slot filler), endpoint, cost, and the name of its key in the secrets slot.
2. **Two or three roles only,** each with one scorer that returns 0 to 1: for example *route* (scored on the 43 PM-1a scenarios) and *code change* (tests pass and Morphogen's verdict).
3. **An entry test.** A new worker runs its role's held-out cases once through Morphogen before it takes live work, so every record starts on the same cases.
4. **A ledger of outcomes.** Role, worker, task, score, cost, time, written for every task. Cascode already has a `Ledger`.
5. **A bandit router.** Per role, pick a worker by Thompson sampling on its score per cost, so good workers get most of the work and new ones still get tried. Keep the random audits from the open review items so scores do not drift toward the router's own picks.

Roles beyond the first two, pairwise scoring and a learned router like RouteLLM's can wait until the ledger has data.
