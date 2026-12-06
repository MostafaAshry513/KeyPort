#!/usr/bin/env python3
"""Judges one multi-caret row from a uiautomator dump, and proves it can go red.

Why this exists: four of the six R07 rows in run_f01_f22.sh assert things like "M > 0" or
"one nodes > 0 and four nodes > 0", and every one of those passes on an editor with a single
caret. A row that cannot fail is not evidence. Each row here names markers that must be present
and markers that must be absent, and each multi-caret row is paired with a single-caret control
row that runs the same action with one caret: the control must show the one-caret result, and
the feature row must show the many-caret result. If the control does not show the one-caret
result the row fails too, because then the action never reached the editor and the feature
result would mean nothing.

Markers are chosen so no marker is a substring of another line's text: the fixture lines are
AAA, BBB, CCC, DDD rather than one/two/three/four, so "xAAA" cannot be confused with "AAA".

  tools/qa/multicaret_rows.py --dump out/s70.xml --row multi
  tools/qa/multicaret_rows.py --self-test        # every row must fail on its single-caret dump
"""
import argparse
import sys

# row -> (must appear at least once, must not appear at all)
ROWS = {
    # one caret, type x: only the first line is touched
    "control": (["xAAA"], ["xBBB", "xCCC", "xDDD"]),
    # four carets, type x: every line is touched
    "multi": (["xAAA", "xBBB", "xCCC", "xDDD"], []),
    # one Ctrl+Z: all four insertions go in one step and the document is whole again
    "undo": (["AAA", "BBB", "CCC", "DDD"], ["xAAA", "xBBB", "xCCC", "xDDD"]),
    # one caret, backspace at column 2: only the first line loses its digit
    "bksp_control": (["AZ"], ["BZ", "CZ", "DZ"]),
    # four carets, backspace at column 2: every line loses its own digit, none keeps it
    "bksp": (["AZ", "BZ", "CZ", "DZ"], ["A1Z", "B2Z", "C3Z", "D4Z"]),
    # Esc leaves multi-cursor: the next keystroke edits one place only
    "esc": (["zAAA"], ["zBBB", "zCCC", "zDDD"]),
    # Ctrl+D x3 selects the three occurrences, typing replaces all three
    "ctrld": (["q bar q baz q"], []),
    # one Ctrl+Z restores the original line
    "ctrld_undo": (["foo bar foo baz foo"], ["q bar q baz q"]),
}

FIXTURES = {
    # a dump from an editor with one caret: the control row's expected result, and the wrong
    # answer for every multi-caret row
    "single": 'xAAA\nBBB\nCCC\nDDD',
    "single_bksp": 'AZ\nB2Z\nC3Z\nD4Z',
    # a dump from a real multi-caret editor
    "multi": 'xAAA\nxBBB\nxCCC\nxDDD',
    "multi_bksp": 'AZ\nBZ\nCZ\nDZ',
    "undo": 'AAA\nBBB\nCCC\nDDD',
    "esc": 'zAAA\nBBB\nCCC\nDDD',
    "esc_wrong": 'zAAA\nzBBB\nzCCC\nzDDD',
    "ctrld": 'q bar q baz q',
    "ctrld_undo": 'foo bar foo baz foo',
}


def judge(row, dump):
    """(pass, evidence) for one row against one dump's text."""
    want, banned = ROWS[row]
    missing = [m for m in want if m not in dump]
    present = [m for m in banned if m in dump]
    ok = not missing and not present
    parts = []
    if missing:
        parts.append("missing " + ",".join(missing))
    if present:
        parts.append("unexpected " + ",".join(present))
    if ok:
        parts.append("want " + ",".join(want) + ("; absent " + ",".join(banned) if banned else ""))
    return ok, "; ".join(parts)


def self_test():
    """Every row must pass on the dump that shows its result and fail on the one-caret dump."""
    checks = [
        # (row, passing fixture, failing fixture)
        ("control", "single", "multi"),
        ("multi", "multi", "single"),
        ("undo", "undo", "multi"),
        ("bksp_control", "single_bksp", "multi_bksp"),
        ("bksp", "multi_bksp", "single_bksp"),
        ("esc", "esc", "esc_wrong"),
        ("ctrld", "ctrld", "ctrld_undo"),
        ("ctrld_undo", "ctrld_undo", "ctrld"),
    ]
    bad = 0
    for row, good, wrong in checks:
        gp, ge = judge(row, FIXTURES[good])
        bp, be = judge(row, FIXTURES[wrong])
        if not gp:
            print("SELFTEST FAIL %s should pass on %s but: %s" % (row, good, ge))
            bad += 1
        if bp:
            print("SELFTEST FAIL %s should fail on %s but passed" % (row, wrong))
            bad += 1
        print("%-14s pass-on-%-12s %s | fail-on-%-12s %s" % (row, good, "PASS" if gp else "FAIL", wrong, "FAIL" if not bp else "PASS"))
    print("self-test: %d rows, %d wrong" % (len(checks), bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dump")
    ap.add_argument("--row", choices=sorted(ROWS))
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.dump or not a.row:
        ap.error("--dump and --row are both required unless --self-test")
    try:
        text = open(a.dump, encoding="utf-8", errors="ignore").read()
    except OSError as e:
        print("%s FAIL cannot read dump: %s" % (a.row, e))
        return 2
    ok, evidence = judge(a.row, text)
    print("%s %s %s" % (a.row, "PASS" if ok else "FAIL", evidence))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
