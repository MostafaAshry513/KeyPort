#!/usr/bin/env python3
"""Rewrite the Weight column in ROADMAP.md from tools/effort.csv (run from repo root).

Usage: weights.py [--self-test]

TWO TABLES, ONE POPULATION. ROADMAP.md carries a detail table (Days, Risk, Test, Effort, Weight, Why) and a status
table (Name, Weight, Built, Verified), and both are written from tools/effort.csv. Until now each pass had its own
regex, so the writer and the checker disagreed about which rows existed: the detail pattern demanded integer days, and
F06 is 9.5 and F06b 0.5, so the checker reported both missing from a table that held them and summed the table to 94.3
while printing 100.0 from the file. The status writer demanded a single-token Built cell, and R13's carries a sentence,
so its stale 2.7 survived every run while the heading two hundred lines below was rewritten to 2.8. Both are the same
defect - a reader whose population is narrower than what it claims to check - so both patterns live here once, and the
writer and the checker use them.
"""
import csv, re, sys

DAYS = r'\d+(?:\.\d+)?'
STATUS_ROW = re.compile(r'^\| ((?:[FR]\d+[a-z]?|UX\d+)) \| ([^|]*) \| ([\d.]+) \| ([^|]*) \| ([^|]*) \|$', re.M)
DETAIL_ROW = re.compile(r'^\| ((?:[FR]\d+[a-z]?|UX\d+)) \| (' + DAYS + r') \| (\d+) \| (\d+) \| ([\d.]+) \| ([\d.]+) \| ([^|]*) \|$',
                        re.M)
POINTS = re.compile(r'^### ((?:[FR]\d+[a-z]?|UX\d+)) (.*) \([\d.]+ points\)$', re.M)
TOTAL = re.compile(r'^Total weighted effort: [\d.]+ units\.$', re.M)


def effort(row):
    return float(row["impl_days"]) * (1 + 0.2 * (int(row["risk"]) - 1)) * (1 + 0.1 * (int(row["test"]) - 1))


def weights(rows):
    """{id: weight} for the effort table, the largest step taking the rounding remainder so the column sums to 100.

    THE REMAINDER IS ANNOUNCED, NOT SILENTLY PLACED. One row carries the rounding difference between the column of
    rounded shares and 100, and it is the largest step by share. That row is therefore the one place where "every row
    moves by the same factor" is not literally true, and a rule that quietly picks a winner is worse than the rule.
    remainder(rows) names it and the amount, and the writer prints it.
    """
    eff = {r["id"]: effort(r) for r in rows}
    tot = sum(eff.values())
    w = {i: round(e * 100 / tot, 1) for i, e in eff.items()}
    big = max(w, key=w.get)
    w[big] = round(w[big] + 100 - sum(w.values()), 1)
    return w, tot


def remainder(rows):
    """(step id, points) the row that carries the rounding remainder, and how much it moved."""
    eff = {r["id"]: effort(r) for r in rows}
    tot = sum(eff.values())
    raw = {i: round(e * 100 / tot, 1) for i, e in eff.items()}
    big = max(raw, key=raw.get)
    return big, round(100 - sum(raw.values()), 1)


def read_tables(text):
    """({id: weight} for each table, {id: weight} detail) as the file actually reads."""
    status = {m[1]: float(m[3]) for m in STATUS_ROW.finditer(text)}
    detail = {m[1]: float(m[6]) for m in DETAIL_ROW.finditer(text)}
    return status, detail


def write_tables(text, rows, w, tot):
    """ROADMAP.md with both weight columns and the effort total rewritten from effort.csv."""
    def status(m):
        return '| %s | %s | %s | %s | %s |' % (m[1], m[2], w[m[1]], m[4], m[5])

    def detail(m):
        r = next((x for x in rows if x["id"] == m[1]), None)
        if r is None:
            return m[0]
        return '| %s | %s | %s | %s | %.1f | %s | %s |' % (
            r["id"], r["impl_days"], r["risk"], r["test"], effort(r), w[r["id"]], r["reason"])

    text = STATUS_ROW.sub(status, text)
    text = DETAIL_ROW.sub(detail, text)
    text = POINTS.sub(lambda m: '### %s %s (%s points)' % (m[1], m[2], w[m[1]]), text)
    return TOTAL.sub(lambda m: 'Total weighted effort: %.1f units.' % tot, text)


def problems_for(text, rows, w):
    """Every disagreement between the file and effort.csv, each as a sentence naming the table."""
    ids = {r["id"] for r in rows}
    status, detail = read_tables(text)
    out = []
    for name, tab in (("status", status), ("detail", detail)):
        if set(tab) != ids:
            out.append("%s table ids differ from effort.csv: missing %s, extra %s"
                       % (name, sorted(ids - set(tab)), sorted(set(tab) - ids)))
        stale = ['%s %s should be %s' % (i, tab[i], w[i]) for i in sorted(tab) if i in w and abs(tab[i] - w[i]) > 0.001]
        if stale:
            out.append("%s table weights are stale: %s" % (name, ', '.join(stale)))
        if abs(sum(tab.values()) - 100.0) > 0.05:
            out.append("%s table sums to %.1f, not 100.0" % (name, sum(tab.values())))
    return out


def self_test():
    """The two shapes that were invisible: a fractional day count and a Built cell holding a sentence."""
    cases = []
    rows = [{"id": "F01", "impl_days": "6", "risk": "3", "test": "3", "reason": "a"},
            {"id": "F06", "impl_days": "9.5", "risk": "3", "test": "3", "reason": "b"},
            {"id": "F06b", "impl_days": "0.5", "risk": "1", "test": "1", "reason": "c"}]
    w, tot = weights(rows)
    text = ('| F01 | 6 | 3 | 3 | 10.1 | %s | a |\n| F06 | 9.5 | 3 | 3 | 16.0 | %s | b |\n'
            '| F06b | 0.5 | 1 | 1 | 0.5 | %s | c |\n'
            '| F01 | one | %s | v1 | - |\n| F06 | six | %s | v2 | - |\n| F06b | six-b | %s | v3 | - |\n'
            'Total weighted effort: 1.0 units.\n' % (w["F01"], w["F06"], w["F06b"], w["F01"], w["F06"], w["F06b"]))
    status, detail = read_tables(text)
    cases.append(('a fractional day count is read from the detail table', (3, 3), (len(detail), len(status))))
    cases.append(('the tables agree with effort.csv', ([],), (problems_for(text, rows, w),)))
    stale = text.replace('| %s | c |' % w["F06b"], '| 0.1 | c |')
    cases.append(('a stale weight is reported, not summed away',
                  (True,), (any('stale' in p for p in problems_for(stale, rows, w)),)))
    written = write_tables(text.replace('Total weighted effort: 1.0 units.', 'Total weighted effort: 9.9 units.'), rows, w, tot)
    cases.append(('the total is rewritten from the table', (True,), ('Total weighted effort: %.1f units.' % tot in written,)))
    flat = [{"id": i, "impl_days": "1", "risk": "1", "test": "1", "reason": "x"} for i in ("F01", "F02", "F03")]
    cases.append(('the remainder names the row that carries it and its size, on a table that drifts',
                  ('F01', 0.1), remainder(flat)))
    cases.append(('a table whose rounded shares already sum to 100 reports no remainder',
                  ('F06', 0.0), remainder(rows)))
    # A STEP ID WHOSE SUFFIX IS PAST b. F06c is declared in QA_MATRIX and was invisible to every reader here, because
    # the id pattern accepted only [ab]?. The writer said so loudly (a table missing F06c is reported); progress.py,
    # which sums weights with the same shape of pattern, dropped the row silently while the file still claimed 100.
    c_rows = rows + [{"id": "F06c", "impl_days": "1.5", "risk": "2", "test": "3", "reason": "c-suffix"}]
    wc, _totc = weights(c_rows)
    ctext = ('| F06c | 1.5 | 2 | 3 | %.1f | %s | c-suffix |\n| F06c | six-c | %s | v1 | - |\n'
             % (effort(c_rows[-1]), wc["F06c"], wc["F06c"]))
    cstat, cdet = read_tables(ctext)
    cases.append(('a step id with a suffix past b is read from the detail table', ('F06c',), tuple(cdet)))
    cases.append(('and from the status table', ('F06c',), tuple(cstat)))
    cases.append(('a table that lost it is named, not summed away', (True,),
                  (any('F06c' in p for p in
                       problems_for(ctext.replace('| F06c | six-c |', '| F06x | six-c |'), c_rows, wc)),)))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('weights self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    rows = list(csv.DictReader(open("tools/effort.csv", encoding="utf-8")))
    w, tot = weights(rows)
    text = open("ROADMAP.md", encoding="utf-8").read()
    open("ROADMAP.md", "w", encoding="utf-8").write(write_tables(text, rows, w, tot))
    print("total", round(sum(w.values()), 1))
    rid, rpts = remainder(rows)
    print("remainder %s %+.1f point(s): the largest step carries the rounding difference, so it is the one row whose "
          "move is not the shared factor alone" % (rid, rpts))
    text = open("ROADMAP.md", encoding="utf-8").read()
    problems = problems_for(text, rows, w)
    for line in problems:
        print("MISMATCH: " + line, file=sys.stderr)
    sys.exit(1 if problems else 0)
