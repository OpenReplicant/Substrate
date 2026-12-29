# Containers of your own that share the graphics card

With `LOCAL_LLM_IDLE_MIN` the chat model is on the graphics card only while somebody uses it (docs/using.md, "The graphics card"). A file here
lets a container of your own take turns with it. Write `services/NAME.json` and run `scripts/up.sh`:

```json
{"about": "draws pictures", "container": "pictures-1", "url": "http://pictures-1:8080", "card": 0.6, "idle_min": 10}
```

A program then asks it at `http://morphogen:4320/use/NAME/...`, from a container on the network `substrate_default`. Morphogen starts the
container for the first request, which waits until it is well, and stops it when nobody has used it for `idle_min` minutes. If the card is full,
what nobody is using leaves first. A `GET` starts nothing. `scripts/gpu.sh` shows who has the card, and `take` keeps all of them off it.

| Field | | |
|---|---|---|
| `container` | needed | its name. It must be there already, stopped, on `substrate_default`, with a restart policy of `no`: letters, digits, `-` and `_` |
| `url` | needed | where it answers on that network; `/health` there must give a 200 when it is ready |
| `card` | needed | how much of the card it takes, above 0 and up to 1. The chat model takes 1. Nothing is measured |
| `about` | | what it is, for the map |
| `idle_min` | | minutes; without it, `LOCAL_LLM_IDLE_MIN` |
| `start_s` | | how long it may take to be ready: 300 |

Any other field stops the assistant from starting, with a message that names the file. Morphogen can look at, start and stop the containers
that are named here, and no others. Nothing ships here but this file, so an update never touches yours.
