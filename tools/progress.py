#!/usr/bin/env python3
"""Recompute PROGRESS.md from the table in ROADMAP.md.

WHAT THIS DOES, AND WHAT IT REFUSES TO DO
  It reads the weights table, sums the weights of the steps whose Verified cell is not "-", and writes PROGRESS.md.
  Every percentage it prints names the total it divided by, and any table row it could not parse is printed as a
  finding of its own rather than being dropped.

  The version this replaces matched the Built cell with a single token (\S+), so every row whose Built cell holds
  prose - R11, R13, R14 and R15, 12.3 points together - fell silently out of the sum and every percentage was taken
  over 87.7 instead of 100. The bar it printed, 63%, was a bigger number than the table supports and nothing said
  so. A step that cannot be read is now a line in the output and an exit status of 2, not a smaller denominator.

  The Verified column is history, not progress: its marks are 2026-11-29 and 2026-12-04 runs against a tree that no
  longer exists, and none has been re-earned since the 2026-12-08 retraction. See ROADMAP.md.
"""
import re, datetime, sys

WEIGHT_ROW = re.compile(r"^\|\s*([FR]\d+[ab]?)\s*\|\s*([^|]*?)\s*\|\s*([\d.]+)\s*\|\s*([^|]*?)\s*\|\s*([^|]*?)\s*\|\s*$")
ANY_ROW = re.compile(r"^\|\s*([FR]\d+[ab]?)\s*\|")

rows, unparsed = [], []
for line in open("ROADMAP.md", encoding="utf-8"):
    line = line.rstrip("\n")
    if not ANY_ROW.match(line):
        continue
    # THE EFFORT TABLE ABOVE THE WEIGHTS TABLE ALSO STARTS WITH AN ID. It has seven cells, the weights table has five;
    # counting the separators is what tells them apart, and it is why this reader no longer calls the effort table unparsed.
    if line.count("|") != 6:
        continue
    m = WEIGHT_ROW.match(line)
    if not m:
        unparsed.append(line)
        continue
    rows.append((m[1], m[2], float(m[3]), m[4].strip(), m[5].strip()))

total = round(sum(r[2] for r in rows), 1)
built_unverified = round(sum(r[2] for r in rows if r[3] not in ("", "-") and r[4] in ("", "-")), 1)
verified = round(sum(r[2] for r in rows if r[4] not in ("", "-")), 1)

def bar(points, denom, n=20):
    pct = round(points * 100 / denom, 1) if denom else 0.0
    k = round(pct * n / 100)
    return "[" + "#" * k + "-" * (n - k) + "] %s%% (%s of %s points)" % (pct, points, denom)

out = ["# KeyPort progress", "",
       "Updated: " + datetime.date.today().isoformat(), "",
       "**Verified (the real bar): " + bar(verified, total) + "**", "",
       "Built but not yet verified by QA: " + bar(built_unverified, total), "",
       "Verified steps: " + (", ".join(r[0] for r in rows if r[4] not in ("", "-")) or "none yet"), "",
       "Built, waiting for QA: " + (", ".join(r[0] for r in rows if r[3] not in ("", "-") and r[4] in ("", "-")) or "none"), "",
       "Not started: " + (", ".join(r[0] for r in rows if r[3] in ("", "-")) or "none"), ""]

if total != 100.0:
    out += ["**The table did not sum to 100.0: %s points were read.** Every percentage above divides by %s, not by 100, "
            "and says so on its own line." % (total, total), ""]
if unparsed:
    out += ["**Rows this script could not parse (%d):**" % len(unparsed), ""]
    out += ["    " + u for u in unparsed]
    out += ["", "A row listed here is missing from every number above. Fix the row or the parser; the bar above is not "
            "a complete reading of the table while this section is here.", ""]
out += ["The Verified marks are 2026-11-29 and 2026-12-04 claims on a tree that no longer exists, not re-earned since the",
        "2026-12-08 retraction. This file reports them; it does not re-measure them.", ""]

open("PROGRESS.md", "w", encoding="utf-8").write("\n".join(out))
print("\n".join(out))
sys.exit(2 if unparsed else 0)
