#!/usr/bin/env python3
"""Summarise a harness-polyglot results file: python3 summarize.py RESULTS.jsonl

Per harness: passed on the first try, after the retry, failed or errored; time per exercise (median and total);
then the exercises where the two harnesses differ.
"""
import json, statistics, sys
from collections import defaultdict

rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
by = defaultdict(dict)
for r in rows:
    by[r["harness"]][r["exercise"]] = r
both = sorted(set.intersection(*(set(v) for v in by.values()))) if len(by) > 1 else []
print(f"{len(rows)} runs; {len(both)} exercises done by both harnesses\n")
print(f"{'harness':14}{'done':>5}{'pass_1':>8}{'pass_2':>8}{'passed':>8}{'fail':>6}{'error':>6}{'median s':>10}{'total min':>10}")
for h, ex in sorted(by.items()):
    st = [r["status"] for r in ex.values()]
    secs = [r["seconds"] for r in ex.values()]
    p1, p2 = st.count("pass_1"), st.count("pass_2")
    print(f"{h:14}{len(ex):5}{p1:8}{p2:8}{f'{(p1 + p2) / len(ex):.0%}':>8}{st.count('fail'):6}{st.count('error'):6}"
          f"{statistics.median(secs):10.0f}{sum(secs) / 60:10.1f}")
if both:
    print("\nOn the exercises both did:")
    for h, ex in sorted(by.items()):
        sel = [ex[n] for n in both]
        ok = sum(r["status"] in ("pass_1", "pass_2") for r in sel)
        print(f"  {h:14} passed {ok}/{len(both)}, {sum(r['seconds'] for r in sel) / 60:.1f} min")
    hs = sorted(by)
    diff = [n for n in both if (by[hs[0]][n]["status"] in ("pass_1", "pass_2")) != (by[hs[1]][n]["status"] in ("pass_1", "pass_2"))]
    if diff:
        print("\nDiffering:")
        for n in diff:
            print("  " + n + ": " + ", ".join(f"{h} {by[h][n]['status']} ({by[h][n]['seconds']:.0f} s)" for h in hs))
