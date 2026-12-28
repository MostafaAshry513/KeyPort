#!/usr/bin/env python3
"""row_ids_check.py - one row per id, and every NO-SIGNAL row in exactly one bucket.

WHY. A ledger row is a claim about one thing. Two rows with the same id are two claims about one thing: a reader counting
PASS and FAIL gets a total larger than the number of rows the script declares, and any aggregate built on top of it carries
the same error. r12_rows.sh writes `RFILE-FOCUS-$1` from a function it calls four times for c.ts, so one file produced four
rows under one id - measured on the device as `dup=1 RFILE-FOCUS-c.ts` in reg-r12_rows.

THE SECOND HALF IS THE SAME QUESTION ABOUT NO-SIGNAL. A row that could not be measured is filed under a reason; if the
reasons do not add up to the number of NO-SIGNAL rows, some row is in no bucket or in two. The classification is the first 28
characters of the reason cell, which is the granularity the reasons in this tree actually differ at.

WHAT IT DOES NOT DO: it does not read the script, so it cannot say which row a duplicate SHOULD have been. It reports the
duplicate and the ids, and a reader decides whether the fix is a per-attempt suffix or a missing arm.

  row_ids_check.py --check reg-*/results.md        # every ledger named
  row_ids_check.py --check tools/qa/reg-x/results.md
  row_ids_check.py --self-test

Exit 1 when any ledger has a duplicate id or a classification that does not add up. Exit 2 when it was pointed at nothing -
a check that read no file has not measured zero duplicates, it has measured nothing.
"""
import argparse
import collections
import glob
import os
import re
import sys
import tempfile

HEADER_CELLS = {"", "---", "result", "step", "feature", "evidence", "id"}


def rows_of(path):
    """[(id, verdict, reason)] from a ledger's table, skipping the header and separator rows."""
    out = []
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return out
    for line in lines:
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        # A ROW WITH TWO CELLS IS STILL A ROW: an id and a verdict with no evidence is a row a reader can judge, and
        # dropping it here would make a ledger of short rows look empty rather than thin.
        if len(cells) < 2:
            continue
        rid, verdict = cells[0], cells[1]
        if rid.lower() in HEADER_CELLS or verdict.lower() in HEADER_CELLS:
            continue
        if set(rid) <= set("-: "):
            continue
        out.append((rid, verdict.upper(), cells[2] if len(cells) > 2 else ""))
    return out


def check(path):
    """(rows, unique ids, duplicates {id: count}, classification {bucket: n}, nosignal count)."""
    rows = rows_of(path)
    ids = collections.Counter(r[0] for r in rows)
    dup = {k: v for k, v in ids.items() if v > 1}
    nosignal = [r for r in rows if "NO-SIGNAL" in r[1]]
    # A NO-SIGNAL ROW WITH NO REASON IS A ROW IN NO BUCKET, and it is what OTHER is for: the row says it could not be
    # measured and does not say why, so nothing downstream can group it or act on it.
    buckets = collections.Counter((r[2][:28].strip() or "OTHER") for r in nosignal)
    return rows, len(ids), dup, buckets, len(nosignal)


def report(path, rows, uniq, dup, buckets, nosignal):
    print("%s: rows %d . unique_ids %d . dup %d" % (path, len(rows), uniq, sum(v - 1 for v in dup.values())))
    for k in sorted(dup):
        print("  DUPLICATE-ID %-40s x%d" % (k, dup[k]))
    if buckets:
        print("  no-signal %d in %d bucket(s)" % (nosignal, len(buckets)))
        for b in sorted(buckets, key=lambda k: -buckets[k]):
            print("    %-30s %d" % (b or "(empty reason)", buckets[b]))
    bad = 0
    if dup:
        bad = 1
    if buckets.get("OTHER"):
        print("  UNCLASSIFIED: %d NO-SIGNAL row(s) carry no reason, so they sit in no bucket"
              % buckets["OTHER"])
        bad = 1
    return bad


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", nargs="+", help="ledger files, or globs")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    if not a.check:
        print("row_ids_check: name the ledgers to read with --check (a glob is fine); with nothing to read this has "
              "measured nothing", file=sys.stderr)
        return 2
    files = []
    for pat in a.check:
        files.extend(sorted(glob.glob(pat)))
    files = [f for f in dict.fromkeys(files) if os.path.isfile(f)]
    if not files:
        print("row_ids_check: no ledger matched %s - a run that read nothing is not a run with no duplicates"
              % " ".join(a.check), file=sys.stderr)
        return 2
    bad = 0
    total = 0
    for f in files:
        rc = report(f, *check(f))
        bad += rc
        total += rc
    print("row ids: %d ledger(s), %d problem(s)" % (len(files), total))
    return 1 if bad else 0


def self_test():
    cases = []

    def fixture(name, body):
        d = tempfile.mkdtemp()
        p = os.path.join(d, name)
        open(p, "w").write(body)
        return p

    ok = fixture("ok.md", "| Step | Result | Evidence |\n| --- | --- | --- |\n"
                          "| A-1 | PASS | x |\n| A-2 | NO-SIGNAL: the dump was not written | y |\n")
    rows, uniq, dup, buckets, nosig = check(ok)
    cases.append(("a clean ledger has one row per id and every NO-SIGNAL in a bucket",
                  (2, 2, {}, 1, 1) == (len(rows), uniq, dup, len(buckets), nosig)))
    dupf = fixture("dup.md", "| Step | Result | Evidence |\n| --- | --- | --- |\n"
                             "| RFILE-FOCUS-c.ts | PASS | x |\n| RFILE-FOCUS-c.ts | FAIL | y |\n")
    rows, uniq, dup, buckets, nosig = check(dupf)
    cases.append(("two rows under one id are a duplicate, and the id is named",
                  (2, 1, {"RFILE-FOCUS-c.ts": 2}) == (len(rows), uniq, dup)))
    cases.append(("and the ledger reds", 1 == report(dupf, *check(dupf))))
    hdr = fixture("hdr.md", "| Step | Result | Evidence |\n| --- | --- | --- |\n| A-1 | PASS | x |\n")
    cases.append(("the header and the separator are not rows", 1 == len(rows_of(hdr))))
    cases.append(("a ledger that does not exist has no rows, and the caller says so rather than reporting zero",
                  [] == rows_of("/nonexistent/ledger.md")))
    other = fixture("other.md", "| Step | Result | Evidence |\n| --- | --- | --- |\n| A-1 | NO-SIGNAL |\n")
    _, _, _, b, _ = check(other)
    cases.append(("a NO-SIGNAL row with no reason lands in OTHER, and the ledger reds",
                  (1, True) == (b.get("OTHER", 0), 1 == report(other, *check(other)))))
    bad = 0
    for name, okk in cases:
        print("  %s  %s" % ("ok  " if okk else "FAIL", name))
        bad += 0 if okk else 1
    print("row ids self-test: %d passed, %d failed" % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
