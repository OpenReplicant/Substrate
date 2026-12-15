"""Observer written by cascode new_skill: the situation as given, its fields, and the options to choose from.

Pure function: standard library only, no I/O, no clock, no randomness.
"""


def observe(raw, goal, prev):
    fields = dict(raw.get("fields") or {})
    text = str(raw.get("situation") or "")
    if fields:
        text += "\n" + "\n".join(f"{k}: {v}" for k, v in sorted(fields.items()))
    return {
        "text": text,
        "fields": fields,
        "candidates": {"options": {str(o): str(o) for o in raw.get("options") or []}},
        "terminal": False,
        "artifacts": [],
        "realtime": False,
    }
