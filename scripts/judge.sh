#!/bin/sh
# The judge's verdicts, the operator's to ask for (S-298): Morphogen's command line in the running judge container
# (scripts/start.sh starts it), on the agent's skills folder, with the operator's held-out answers and the judge's
# Podman sandbox. The agent's own server offers only lib.sh's JUDGE_TOOLS, so judge, measure and tune are run here.
#
#   scripts/judge.sh status
#   scripts/judge.sh judge cell:NAME BRANCH        # a verdict on the agent's branch, by main's rules
#   scripts/judge.sh measure cell:NAME             # main's score
#   scripts/judge.sh tune cell:NAME
#   scripts/judge.sh --help                        # every command
set -eu
. "$(dirname "$0")/lib.sh"

[ $# -gt 0 ] || set -- --help
morphogen=$(pinned morphogen)
# the judge's own environment (compose.yaml): MORPHOGEN_PROJECT, the skills folder, is where Morphogen's command works
exec_t=$( [ -t 0 ] && [ -t 1 ] && echo "" || echo "-T")
compose --profile agent exec $exec_t judge sh -c 'cd "$MORPHOGEN_PROJECT" && exec "$0" "$@"' "$morphogen/.venv/bin/morphogen" "$@"
