#!/usr/bin/env python3
"""Recompute PROGRESS.md from the table in ROADMAP.md."""
import re, datetime
rows = []
for line in open("ROADMAP.md", encoding="utf-8"):
    m = re.match(r"\| ([FR]\d+[ab]?) \| ([^|]*) \| ([\d.]+) \| (\S+) \| ([^|]*) \|$", line.rstrip())
    if m:
        rows.append((m[1], m[2], float(m[3]), m[4], m[5].strip()))
total = sum(r[2] for r in rows)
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
       "Not started: " + (", ".join(r[0] for r in rows if r[3] == "-") or "none"), ""]
open("PROGRESS.md", "w", encoding="utf-8").write("\n".join(out))
print("\n".join(out))
