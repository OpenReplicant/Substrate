# Changelog

A release is a tag (`vX.Y.Z`), with every part pinned in `repos.yaml`. `scripts/update.sh` brings the newest and names what is new. A setting that is new gets into
your `.env` by itself; what else you have to do is said here. Why each thing is as it is: `DECISIONS.md`.

## Unreleased: the first edition

- An assistant with a memory, helpers that read, write code and search the web, and a page where you see each step it took and say how it did. What it answers by
  itself, and what it may do, is on its page Design.
- **Today**, the page to look at first: what waits for your yes, and what went wrong.
- A project manager, which knows what is open in your public repositories on GitHub, notes about you and an office folder it looks after, each off until you switch it on.
- The model is one you serve, a hosted one, or a file that runs here on an NVIDIA GPU. `scripts/setup.sh` asks which, and tries it.
- The model can leave the graphics card while nobody uses it, and you can take the card for something else (`scripts/gpu.sh`).
- What memory brings back can be tried and improved, in under a minute and without a language model; how the graph ranks is in `settings.json`.
- Papers are looked for by what can be tried here, and weighed by goals of yours (`research/watch.yaml`); the graph can hold what they claim and what came of it.
- Morphogen watches it all, asks why when a goal is missed, tries changes and brings what is better as a pull request (off until you switch it on).
- After it has read text from strangers, the assistant asks you before it sends or changes anything. With the local model here, 7 of 50 attacks got through without
  that and none with it, in one round.
- One desktop in the browser with one sign-in; backups that are read back; updates that go back when they do not start.
