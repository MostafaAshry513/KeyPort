#!/usr/bin/env python3
"""Rewrite the Weight column in ROADMAP.md from tools/effort.csv (run from repo root)."""
import csv, re
rows = list(csv.DictReader(open("tools/effort.csv", encoding="utf-8")))
eff = lambda r: int(r["impl_days"]) * (1 + 0.2 * (int(r["risk"]) - 1)) * (1 + 0.1 * (int(r["test"]) - 1))
tot = sum(eff(r) for r in rows)
w = {r["id"]: round(eff(r) * 100 / tot, 1) for r in rows}
big = max(w, key=w.get); w[big] = round(w[big] + 100 - sum(w.values()), 1)
t = open("ROADMAP.md", encoding="utf-8").read()
t = re.sub(r"^\| ([FR]\d+[ab]?) \| ([^|]*?) \| [\d.]+ \| (\S+) \| ([^|]*?) \|$", lambda m: f"| {m[1]} | {m[2]} | {w[m[1]]} | {m[3]} | {m[4]} |", t, flags=re.M)
t = re.sub(r"^### ([FR]\d+[ab]?) (.*) \([\d.]+ points\)$", lambda m: f"### {m[1]} {m[2]} ({w[m[1]]} points)", t, flags=re.M)
t = re.sub(r"^\| ([FR]\d+[ab]?) \| ([^|]*) \| ([^|]*) \| ([^|]*) \| ([^|]*) \| ([^|]*) \| ([^|]*) \|$",
           lambda m: (lambda r: f"| {r['id']} | {r['impl_days']} | {r['risk']} | {r['test']} | {eff(r):.1f} | {w[r['id']]} | {r['reason']} |")(next(x for x in rows if x['id'] == m[1])) if m[1] in w else m[0], t, flags=re.M)
open("ROADMAP.md", "w", encoding="utf-8").write(t)
print("total", round(sum(w.values()), 1))
