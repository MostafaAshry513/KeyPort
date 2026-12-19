#!/usr/bin/env python3
"""Rewrite the Weight column in ROADMAP.md from tools/effort.csv (run from repo root)."""
import csv, re, sys
rows = list(csv.DictReader(open("tools/effort.csv", encoding="utf-8")))
# impl_days is read as a float because a step can be half a day: F06b is the frame judgement carved off F06, and the
# estimate for one judgement row is 0.5 days. int() here refused the value rather than rounding it, which is the right
# way to fail - but the plan needs to be able to say half a day.
eff = lambda r: float(r["impl_days"]) * (1 + 0.2 * (int(r["risk"]) - 1)) * (1 + 0.1 * (int(r["test"]) - 1))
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

# THE FILE HAS TWO TABLES AND THIS TOOL USED TO WRITE ONLY THE ROWS THAT WERE ALREADY THERE. A new step added to effort.csv landed in
# the detail table and not in the status table (or the other way round) and nothing said so: run 0fc45120 left R18 and R19 in the
# status table only, the detail table summed to 98.6 and the commit message claimed 100.0 over 42 rows. Both tables are checked
# against effort.csv here, and the check exits non-zero rather than printing a number nobody can verify.
t = open("ROADMAP.md", encoding="utf-8").read()
status = {m[1]: float(m[2]) for m in re.finditer(r"^\| ([FR]\d+[ab]?) \| [^|]*? \| ([\d.]+) \| [^|]*? \| [^|]*? \|$", t, flags=re.M)}
detail = {m[1]: float(m[2]) for m in re.finditer(r"^\| ([FR]\d+[ab]?) \| \d+ \| \d+ \| \d+ \| [\d.]+ \| ([\d.]+) \| [^|]* \|$", t, flags=re.M)}
ids = {r["id"] for r in rows}
problems = []
if set(status) != ids: problems.append("status table ids differ from effort.csv: missing %s, extra %s" % (sorted(ids - set(status)), sorted(set(status) - ids)))
if set(detail) != ids: problems.append("detail table ids differ from effort.csv: missing %s, extra %s" % (sorted(ids - set(detail)), sorted(set(detail) - ids)))
for name, tab in (("status", status), ("detail", detail)):
    if abs(sum(tab.values()) - 100.0) > 0.05:
        problems.append("%s table sums to %.1f, not 100.0" % (name, sum(tab.values())))
for problems_line in problems:
    print("MISMATCH: " + problems_line, file=sys.stderr)
sys.exit(1 if problems else 0)
