# The whole: one mind, in parts

What the repositories add up to, and which part of it each one is. Pete's direction (2026-12-22, S-340); it brings MetaSoar's
`docs/cognitive-architecture.md` (2026-11-30) up to date with what has been built since. **Built** and **not built** are said each time.

**An agent that keeps one picture of now, answers from the cheapest thing that has proved right, thinks when it must, and turns
what thinking solved into something cheaper. The language model is one of its parts, not where everything happens.**

## The loop

```
event -> what it brings to mind -> decide or do -> what came of it -> learn --+
  ^      (activation, over the picture of now)                                |
  +---------------------- changes what comes to mind next --------------------+
```

## The parts

| Part | Where | State |
| --- | --- | --- |
| Senses: messages, timers, other programs' events | Cascode, events and lanes | built |
| Fast answers: rules, small models, a decision model | Cascode, skills and operators | built; the assistant uses none yet |
| Deliberation: a language model, or a harness over ACP | Cascode, System 2 | built |
| Acting: tools and sub-agents | Cascode; the coder in its container | built |
| Long-term memory: a graph of what was said and found | Cognee, with Graphboard's extractor | built |
| **The picture of now** (working memory) | Cascode, `Cascode.Now` | built, and off in the assistant |
| **What comes to mind** (activation) | `Cascode.Now`: what an event names lights up, and some of it spreads; else fixed triggers, and memory near a message | built, and off in the assistant |
| What came of it, and how good that was (fitness) | outcomes in Cascode's ledger; nothing reads them | half built |
| Learning from deliberation | operators made from examples; the teaching is by hand | partly |
| Judgement: what may replace what | Morphogen: trials on cases the author did not see, and a person's yes | built for files and settings; not for operators |
| Prediction and surprise: what should follow, and what did not | Graphboard (`observe`, `expect`) | built; nothing here asks it |
| **A body**: what it senses and does, how fast, and what of that may be kept | nowhere as one thing; Cascode has sources, tools and lanes | **not built** ([below](#a-body)) |
| Keeping it alive and watching it | Morphogen's cells and KPIs | built |
| What it runs on: machines, models, network, settings | Substrate | built |
| The desktop | Viewspace | built |

## The picture of now

The picture of now is **the part of the long-term graph that is active**, not another store:

1. An event is matched in memory, before anything is written to a graph.
2. What it names lights up nodes: a project, a person, a decision, an open pull request. Some of that spreads to their neighbours.
   What nothing touches fades.
3. Skills are nodes too, tied to what they work on, so one mechanism brings up both what to remember and what to do.
4. Every part reads the same small picture, and what it finds is posted there.
5. Only what should last is written to the graph.

What is active, and how strongly, belongs in the memory of a running process and can be lost. What is known belongs in the graph.

**Three kinds of match, cheapest first:** exact fields (Cascode's triggers); likeness (words, an embedding, a small model or the
decision model); relations (a graph query, from the nodes already lit). What none of them settles goes to deliberation.

**No score can switch on what is forbidden.** Privacy, permissions and what needs a person's yes are checked outside activation.

## A body

A body is what the loop senses and acts through: the running system itself, a voice, a screen, a robot. Described in one place it has:

- **what it senses**, as events, and how often. Sound and pictures stay out of the events and the ledger; what was made of them goes in.
- **what it can do**, each action with a start, progress, an end and a way to stop it.
- **how old an event may be** before it is dropped. An answer to a sound from ten minutes ago is wrong.
- **what may be written down**, decided before anything is recorded, since the ledger keeps all it gets.

Any body needs a fast level first. The assistant has only its language model, so every event waits for it.

**The first one is proposed to be the running system** (its services, their health, and what depends on what): it needs no graphics memory, most of it is built, and
it can be checked, since stopping a service shows whether the prediction was right. It fails if, for services that it never saw stop, it predicts no better than
following "depends on" does. Voice comes next, then the desktop.

## Steps, and what fills them

A skill is SKILL.md, and where it pays a graph of steps: **decide** (one of a fixed list), **do** (a tool or a sub-agent) and
**write** (open text). A step names its question and its answers, never the model that fills it. A new `decide` starts with a rule
if one will do, else with the decision model; a smaller model takes over when real cases show that it can and speed or memory
is worth it. Questions are shared between skills, since most skills run too seldom to teach one alone. Whoever converts a skill,
a person approves its safety steps.

## What earlier work taught

- **Failure is quiet** (MetaSoar, `docs/atlas.md`): an agent that does not understand is seldom unsure. "Not sure" is not enough:
  a share of sure answers is checked again (`Cascode.Operator.Check`), and what did not go as expected should count (not built).
- **A language model is not right by default** (MetaSoar E-30, one development stream): on the 90 steps handed to it, it was right
  on 50, where the simple rules would have been on 61. It needs a track record too, as the fallback and as the teacher.
- **Invented examples do not carry over** (2026-12-22): small models taught on them did well on invented messages and badly on real ones.

## How the graph earns its place

The question "does this message need a look-up?", on real messages and with the same model, given (a) the message, (b) the recent
messages too, (c) what the graph ties to them too. The graph is the hub only if (c) beats (b). Until then, (b) is the picture of now.

The whole is working if it asks the language model less about what comes back, does no worse, and beats each simpler part alone.
