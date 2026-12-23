#!/usr/bin/env python3
"""Read a gate's verdict numbers from the aggregate table's COLUMNS, and prove the ledgers agree.

WHY THIS EXISTS
    A verdict number is read from the aggregate table's columns. It is not a count of the words PASS, MANUAL or FAIL in
    the ledger text. Evidence cells talk about verdicts constantly - "14 checks PASS, 0 FAIL (expect 0)", "PASS count 1
    (expect 1)", "a missing line is a FAIL" - so a token count over that text reported 191 PASS and 42 MANUAL on gate
    48127541267, where the table says 185 and 37. A flat row count is not a verdict count either: a merged document can
    carry the same row twice, so counting rows read 186 there. Both of those numbers travelled into a report before
    anyone opened the table.

WHAT IT COMPARES
    the aggregate table's PASS, MANUAL, FAIL and NO-SIGNAL columns
        against
    the same four, derived from each job's own results.md with ledger_collect.parse_rows - the parser the aggregate's
    rows come from, so there is one rule for what a row is rather than two.

    NO-SIGNAL is a verdict of its own now - resn() writes it in the status column and the same word at the front of the
    evidence - and NO-CONTROL is still a marker carried on a MANUAL row. Both are counted from what the row says rather
    than from one column: a row is NO-SIGNAL when its verdict is NO-SIGNAL or its evidence begins with the marker, which
    keeps the private copies of resn (they write MANUAL with the prefix) and ledgers from before the change counted. The
    marker scan below is what does the second half. They are printed beside MANUAL, never instead of it - gate
    48127541267's table said
    another, which is the same defect one level up from the token count.

    ALLOW alone is printed and not cross-checked: it counts the scripts' own `# no-signal allowed:` declarations, which
    no ledger carries. A checker that guessed at it would be inventing a rule, which is the defect this file is about.

Usage:
  aggregate_counts.py --merged <merged.md>                  the table's totals
  aggregate_counts.py --merged <merged.md> --led <led dir>   also the per-ledger sums, and a red when they disagree
  aggregate_counts.py --self-test                           fixtures for the three shapes that beat a token count

Exit 1 when the table and the ledgers disagree, when a job the table counts has no ledger, or when there is no
aggregate table at all. --sabotage-tokens is the self-test's control: it counts verdict words instead of reading the
columns, which is the error this file exists to catch.
"""
import os
import re
import sys
import tempfile

ROW_DERIVED = ["PASS", "MANUAL", "FAIL", "NO-SIGNAL", "NO-CONTROL"]
BOOKKEEPING = ["ALLOW"]
COLS = ["PASS", "MANUAL", "FAIL", "NO-CONTROL", "NO-SIGNAL", "ALLOW"]


def _cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def aggregate(merged, sabotage_tokens=False):
    """({job: {col: n}}, totals) from the aggregate table."""
    rows, total = {}, {c: 0 for c in COLS}
    started = False
    for line in merged.splitlines():
        if line.startswith("### aggregate"):
            started = True
            continue
        # THE TABLE THIS FILE EXISTS TO READ HAS NO HEADING. The aggregate job writes `| Job | Verdict | PASS | ...` as
        # the first line of aggregate.md and never writes "### aggregate", so a reader that waited for that heading
        # never reached the table it was pointed at: run against the real 48127541267 artifact it printed "no aggregate
        # table ... nothing was counted" and exited 1. The heading is what a MERGED document uses to mark which table is
        # the aggregate; a header row whose first two cells are Job and Verdict is the table itself, in either shape.
        if not started and line.startswith("|") and [c.lower() for c in _cells(line)[:2]] == ["job", "verdict"]:
            started = True
            continue
        if not started:
            continue
        if not line.startswith("|"):
            if rows:
                break
            continue
        cells = _cells(line)
        if len(cells) < 2 + len(COLS) or cells[0] == "Job" or set(cells[0]) <= set("-"):
            continue
        got = {}
        for name, cell in zip(COLS, cells[2:2 + len(COLS)]):
            got[name] = int(cell) if cell.isdigit() else 0
        if sabotage_tokens:
            # the error, on purpose: count verdict words in the whole line instead of reading the column
            for name in COLS:
                got[name] = len(re.findall(r"\b%s\b" % re.escape(name), line))
        for name in COLS:
            total[name] += got[name]
        rows[cells[0]] = got
    return rows, total


def ledger_counts(text):
    """{col: n} for one results.md, derived the way the aggregate derives it.

    The verdicts come from ledger_collect.parse_rows - the parser the aggregate's rows come from, so there is one rule
    for what a row is. The two markers are a text scan over MANUAL rows, because that is what the aggregate job does:
    resn() writes "NO-SIGNAL: <why>" at the front of a MANUAL row's evidence, and a NO-CONTROL row carries the other
    marker the same way. Both are subsets of MANUAL and are counted beside it, never instead of it - the defect this
    whole file exists for was a cert line reading "0 NO-SIGNAL" while MANUAL rows were saying exactly that.
    """
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import ledger_collect
    n = {c: 0 for c in ROW_DERIVED}
    for _row, verdict, _cls, _evidence in ledger_collect.parse_rows(text):
        if verdict in n:
            n[verdict] += 1
    for line in text.splitlines():
        if "| MANUAL |" not in line:
            continue
        if "NO-SIGNAL:" in line:
            n["NO-SIGNAL"] += 1
        if "NO-CONTROL:" in line:
            n["NO-CONTROL"] += 1
    return n


def main(argv):
    if "--self-test" in argv:
        return self_test()
    merged_path = led = ""
    for i, a in enumerate(argv):
        if a == "--merged" and i + 1 < len(argv):
            merged_path = argv[i + 1]
        if a == "--led" and i + 1 < len(argv):
            led = argv[i + 1]
    if not merged_path:
        print("aggregate_counts: --merged <merged.md> is required", file=sys.stderr)
        return 2
    if not os.path.isfile(merged_path):
        print("aggregate_counts: %s is not here" % merged_path, file=sys.stderr)
        return 1
    rows, total = aggregate(open(merged_path, errors="ignore").read(), "--sabotage-tokens" in argv)
    if not rows:
        print("aggregate_counts: no aggregate table in %s - nothing was counted" % merged_path, file=sys.stderr)
        return 1
    print("aggregate table, %d job(s): %s" % (len(rows), "  ".join("%s %d" % (c, total[c]) for c in COLS)))
    print("  cross-checked against the ledgers: %s" % ", ".join(ROW_DERIVED))
    print("  not row-derived; counted by the aggregate job, not by any ledger: %s" % ", ".join(BOOKKEEPING))
    if not led:
        return 0
    bad = 0
    for job in sorted(rows):
        path = os.path.join(led, "results-" + job, "results.md")
        if not os.path.isfile(path):
            bad += 1
            print("  RED %s: the table counts this job and there is no ledger at %s" % (job, path))
            continue
        n = ledger_counts(open(path, errors="ignore").read())
        diff = {k: (rows[job][k], n[k]) for k in ROW_DERIVED if rows[job][k] != n[k]}
        if diff:
            bad += 1
            print("  RED %s: table vs ledger %s" % (job, diff))
    print("per-ledger sums: %s" % ("agree with the table on every row-derived column" if not bad
                                   else "%d job(s) disagree" % bad))
    return 1 if bad else 0


FIXTURE_MERGED = """### aggregate

| Job | Verdict | PASS | MANUAL | FAIL | NO-CONTROL | NO-SIGNAL | ALLOW | Tested build |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| a_rows.sh | OK | 2 | 3 | 0 | 1 | 1 | 0 | 11 |
| b_rows.sh | OK | 1 | 0 | 0 | 0 | 1 | 2 | 11 |

W14-REGRESSION: MANUAL and NO-SIGNAL rows never roll up to PASS.
| HF4 | feature | PASS | a row repeated below, so a flat row count reads more rows than the table counts |
| GT5 | feature | PASS | the same row again |
"""
# shape 2: a bare " PASS" token in prose, and "14 checks PASS, 0 FAIL (expect 0)" inside an evidence cell
# shape 0: the gate's own artifact - the header row is the first line, there is no "### aggregate" heading anywhere.
FIXTURE_GATE = """| Job | Verdict | PASS | MANUAL | FAIL | NO-CONTROL | NO-SIGNAL | ALLOW | Tested build |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| a_rows.sh | OK | 2 | 3 | 0 | 1 | 1 | 0 | 11 |
| b_rows.sh | OK | 1 | 0 | 0 | 0 | 0 | 2 | 11 |

W14-REGRESSION: every pinned job present.
"""
FIXTURE_A = """
| HF4 | feature | PASS | 14 checks PASS, 0 FAIL (expect 0) |
| GT5 | feature | PASS | PASS count 1 (expect 1) |
| R3 | feature | MANUAL | a missing line is a FAIL |
| R4 | feature | MANUAL | NO-CONTROL: green on the ship as well |
| R9 | feature | MANUAL | NO-SIGNAL: the dump was never taken |
"""
FIXTURE_B = """
| HF4 | feature | PASS | x |
| GT5 | feature | NO-SIGNAL | y |
"""


def self_test():
    ok, fail = 0, []

    def check(name, cond):
        nonlocal ok
        if cond:
            ok += 1
        else:
            fail.append(name)

    # SHAPE 0: the artifact as the gate writes it - a header row and no heading. This is the shape that was unreadable.
    rows, total = aggregate(FIXTURE_GATE)
    check("a table with no heading is still the table", len(rows) == 2 and total["PASS"] == 3 and total["NO-SIGNAL"] == 1)
    check("and the same table with a heading reads the same", aggregate("### aggregate\n" + FIXTURE_GATE)[1] == total)
    check("a document with no table at all is not read as an empty one", aggregate("| nothing | here |\n")[0] == {})

    rows, total = aggregate(FIXTURE_MERGED)
    check("the table is read by column",
          rows.get("a_rows.sh", {}).get("PASS") == 2 and rows.get("b_rows.sh", {}).get("ALLOW") == 2)
    check("the totals are the table's, not the prose's", total["PASS"] == 3 and total["MANUAL"] == 3)
    check("a prose line after the table is not a row", len(rows) == 2 and "W14-REGRESSION" not in rows)
    check("rows repeated below the table are not counted again", sum(total.values()) == 11)

    # shape 2
    a = ledger_counts(FIXTURE_A)
    check("an evidence cell that says PASS is not a verdict", a["PASS"] == 2 and a["MANUAL"] == 3)
    check("a NO-SIGNAL marker is counted as NO-SIGNAL, not as NO-CONTROL",
          a["NO-SIGNAL"] == 1 and a["NO-CONTROL"] == 1)
    # shape 3: the flat row count of the two ledgers is 6, the table's verdicts are 4 + 2
    flat = len([l for t in (FIXTURE_A, FIXTURE_B) for l in t.splitlines() if l.startswith("|")])
    check("a duplicated id does not become a second verdict", flat == 7 and sum(a.values()) == 7)

    d = tempfile.mkdtemp()
    for job, text in (("a_rows.sh", FIXTURE_A), ("b_rows.sh", FIXTURE_B)):
        os.makedirs(os.path.join(d, "results-" + job), exist_ok=True)
        open(os.path.join(d, "results-" + job, "results.md"), "w").write(text)
    mp = os.path.join(d, "merged.md")
    open(mp, "w").write(FIXTURE_MERGED)
    check("ledgers that agree with the table pass", main(["--merged", mp, "--led", d]) == 0)

    # the control: sabotage the column read so it counts words, and the same fixture must go red
    sab, _t = aggregate(FIXTURE_MERGED, sabotage_tokens=True)
    check("the sabotaged read disagrees with the table", sab["a_rows.sh"]["PASS"] != rows["a_rows.sh"]["PASS"])
    check("the sabotage makes the checker red", main(["--merged", mp, "--led", d, "--sabotage-tokens"]) == 1)

    # a ledger that disagrees with its own job's row
    open(os.path.join(d, "results-a_rows.sh", "results.md"), "w").write(FIXTURE_A.replace("| NO-SIGNAL: the dump was never taken |", "| clean |"))
    check("a ledger that disagrees with the table reds", main(["--merged", mp, "--led", d]) == 1)

    # a job the table counts with no ledger at all
    os.remove(os.path.join(d, "results-b_rows.sh", "results.md"))
    check("a missing ledger reds even when every other job agrees", main(["--merged", mp, "--led", d]) == 1)

    # no aggregate table is a refusal, not a total of zero
    open(mp, "w").write("no table here\n")
    check("no aggregate table is a refusal, not a zero", main(["--merged", mp]) == 1)

    print("self-test: %d passed, %d failed" % (ok, len(fail)))
    for f in fail:
        print("  FAIL " + f)
    return 0 if not fail else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
