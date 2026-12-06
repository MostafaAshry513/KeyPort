#!/usr/bin/env python3
"""Recompute PROGRESS.md from the table in ROADMAP.md."""
import re, datetime
rows = []
for line in open("ROADMAP.md", encoding="utf-8"):
    # Split on the cells instead of matching a pattern. The old regex required the Built cell to be a single
    # token, so every row with a multi-word Built cell (R11, R13, R14, R15 - 12.3 points) was dropped from
    # BOTH sides of the fraction and the bar read 63% when 54.9 of 100 was verified.
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) != 5:
        continue
    if not re.fullmatch(r"[FR]\d+[ab]?", cells[0]):
        continue
    try:
        weight = float(cells[2])
    except ValueError:
        continue
    rows.append((cells[0], cells[1], weight, cells[3], cells[4]))
if not rows:
    raise SystemExit("no roadmap rows parsed - refusing to report a progress figure")
total = sum(r[2] for r in rows)
# The denominator is part of the answer: 63% and 55% both circulated because one was a fraction of 87.7 and
# the other of 100, and neither said so. A wrong denominator fails the run rather than warning, because a
# warning in a CI log is a green that cannot go red.
if abs(total - 100.0) > 0.05:
    raise SystemExit("roadmap weights sum to %.1f, not 100 - fix ROADMAP.md's weights table before "
                     "reporting a progress figure" % total)
built_unverified = sum(r[2] for r in rows if r[3] != "-" and r[4] in ("-", ""))
ver = sum(r[2] for r in rows if r[4] not in ("-", ""))
def bar(p, n=20):
    k = round(p * n / 100)
    return "[" + "#" * k + "-" * (n - k) + "] " + str(p) + "%"
out = ["# KeyPort progress", "",
       "Updated: " + datetime.date.today().isoformat(), "",
       "**Verified (the real bar): " + bar(round(ver * 100 / total)) + "**", "",
       "Built but not yet verified by QA: " + bar(round(built_unverified * 100 / total)), "",
       "Verified steps: " + (", ".join(r[0] for r in rows if r[4] not in ("-", "")) or "none yet"), "",
       "Built, waiting for QA: " + (", ".join(r[0] for r in rows if r[3] != "-" and r[4] in ("-", "")) or "none"), "",
       "Not started: " + (", ".join(r[0] for r in rows if r[3] == "-") or "none"), "",
       "Denominator: %.1f points across %d roadmap rows (ROADMAP.md weights table). Every percentage above is a "
       "share of that, not of a partial sum." % (total, len(rows)), ""]
# PROGRESS.md carries a hand-written log below the generated summary (one block per branch, with run ids).
# Rewriting the whole file deleted that log, so only the summary is regenerated and everything from the line
# after "Not started:" onward is preserved verbatim.
tail = []
try:
    lines = open("PROGRESS.md", encoding="utf-8").read().splitlines()
    for i, l in enumerate(lines):
        if l.startswith("Not started:"):
            tail = lines[i + 1:]
            while tail and (not tail[0].strip() or tail[0].startswith("Denominator:")):
                tail.pop(0)
            break
except FileNotFoundError:
    pass
open("PROGRESS.md", "w", encoding="utf-8").write("\n".join(out + tail) + "\n")
print("\n".join(out))
