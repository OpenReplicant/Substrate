# The assistant, mapped

The map is [catalog/assistant.sysml](../catalog/assistant.sysml): a SysML v2 model, with a small part of that language, made on
2026-12-22 from the configuration, the decisions and the tests (S-342). It holds only what we can change here, or measure to
decide a change (S-336). It begins with what may vary. [catalog/assistant.yaml](../catalog/assistant.yaml) says the same parts
to Morphogen's judge, which reads Backstage files; until one is made from the other, change both.

It is checked with OpenSysML 0.14.1 (Apache-2.0), which found nine errors in the first draft. After a change, from the repository's root:

```sh
podman run --rm --network none --read-only --cap-drop ALL -v "$PWD/catalog:/work:ro" -w /work --entrypoint sysml \
  docker.io/openmbee/opensysml@sha256:e707ee11b4440fdea0630abb63963d1b40933cbe199af7192a37a3e829991d5b -validate assistant.sysml
```

It was tried first on three questions that the Backstage files could not answer.

## 1. What may vary

A star is what runs on this machine. "Alone" is whether it can be changed without opening another part's settings.

| Choice | Options | Alone |
| --- | --- | --- |
| The assistant's prompt | long\*, short, long with examples | yes |
| How long it thinks first | none, low\*, high, xhigh | no |
| Which tools wait for a yes | none\*, handing over, the web | yes |
| The reader's prompt | current\*, search wide | yes |
| The web | off\*, researcher | yes |
| Memory | Cognee\*, Graphboard (being built) | no |
| The coder | Qwen Code\*, OpenCode | yes |
| The chat model | Qwen4 35B-A3B\* | yes |
| How the model server runs it | beside the decider, experts in RAM, GPU to itself\* | yes |
| The decision model | off\*, on the GPU, on the CPU | yes |
| Where Morphogen runs | container\*, host | yes |

- **The chat model has one option**, so it is a choice in name only. Everything waits on it, so other options are worth finding.
- **Two of the four levels of thinking were never measured.**
- **Ten numbers had a value and no range** (steps, tokens, context, time), and six of them sat in `assistant.exs` with other parts' settings.
  Since S-355 those that shape an answer are in `deploy/assistant/settings.json`, with a range and its reason in `catalog/assistant.yaml`.
- **One pair excludes the other**: the decision model on the GPU, and the chat model with the GPU to itself.

## 2. What flows through the gateway

| From | What | With | To |
| --- | --- | --- | --- |
| the assistant | calls for private tasks | the private key | the chat model here |
| the assistant | calls for tasks marked not private | the open key | the chat model here; NVIDIA's models could be reached |
| the coder | calls about code | the coder's key | the chat model here |
| the gateway | a trace of each call, without content | | the collector, then Morphogen |

The open key's way outside is unused unless `ASSISTANT_OUTSIDE` has `nvidia` (README, "Open look-ups"): the profile `recipes.json` names is
"local only".

## 3. What it must do, and which of it is tested

15 requirements. Eleven have a test, two of those since this map showed they had none (`scripts/tests/check_promises.sh`: the
private key and the coder's reach local models only; the coder has no way out but the gateway). Four have none:

- an answer marked bad is not kept as memory;
- each model call of the assistant and the coder goes through the gateway;
- each decision keeps the version that made it;
- it works in compose and on the host alike (only the compose files are checked, not a run).

**One has a test and does not pass it:** an answer in 60 seconds or less. In the last baseline 17 of 32 look-ups were in time,
with a median of 50 s. And "a look-up's answer is right" has a test but no target: 28 of 32, and nobody has said what is enough.

## 4. What stops when something stops

The model states what cannot do its work without what (`dependency`). Loaded into Graphboard (`bin/graphboard-load URL sysml model.json`), it answers by
following `depends_on` and `part_of` inwards from a part:

| Stops | And with it |
| --- | --- |
| the model server | the chat model, the gateway, the assistant with its reader, the coder, the page |
| the gateway | the assistant with its reader, the coder, the page |
| the collector | the watching; nobody notices in a conversation |

The assistant answers without memory and without the coder, so those are not among its dependencies.

## Questions for Pete

- What must the assistant be good at first: look-ups, handing over code, or conversation?
- How many look-ups must be right, and how many in time?
- How far may the caps go? A range for steps and context is what lets them be tuned.
