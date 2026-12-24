# Trials on Kaggle

`morphogen maintain` calls this by itself (S-354: `run`, `status`, `get`). For a trial that would keep this machine's model busy for hours (S-349). Kaggle gives two T4 for 30 hours a week, 12 hours at a time.

```sh
export MORPHOGEN=<a commit of Morphogen>      # whose `questions run` carries the trial out
trials/kaggle/push.sh data                    # once, and when the assistant's image or the questions change
trials/kaggle/push.sh try                     # two questions, each variant once
trials/kaggle/push.sh run look-up-in-a-minute # the registered question's one run
trials/kaggle/push.sh get look-up-in-a-minute # its result, into questions/runs/
```

**What is the same as here**: the model's files (by checksum), the llama.cpp build (by digest), the assistant's image, its configuration and the files it
reads. **What is not**: the GPUs, the gateway (left out, the assistant asks the model server itself), and memory, which is empty as in every look-up trial.

**So it tells how many tokens and calls an answer takes and whether it is right, never how long it takes here.** Seconds are worked out from the tokens, with
the speed measured on this machine. A change that is adopted is timed here once more.

**What leaves this machine**: the practice questions with their key, a frozen copy of files that are all in the public repositories, and the assistant's image
without its configuration, in a private dataset; the notebooks are private too. No key, no conversation, no memory.
