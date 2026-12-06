#!/usr/bin/env python3
"""Judges the rows that became possible once the terminal's hint line reached the accessibility tree.

Before kp-term-hint the hint was drawn on the canvas, so the search result, the no-match message and the
reconnect prompt were invisible to every dump-based row: R05's search and reconnect bullets could only be
screenshot judgements. The pane now mirrors the hint into its contentDescription and announces changes.

Each row here asserts on that node, and each has a control that proves the node is load-bearing rather
than decorative: a dump from a build without the change carries no such text, and the row must fail on it.

  tools/qa/terminal_hint_rows.py --self-test
  tools/qa/terminal_hint_rows.py --row search_match --dump out/s.xml
"""
import argparse
import re
import sys

MATCH = re.compile(r"match (\d+) of (\d+) at line (\d+)")


def row_search_match(ev):
    d = ev.get("dump") or ""
    m = MATCH.search(d)
    if not m:
        return False, "no 'match N of M at line L' node: the search result is not in the accessibility tree"
    ordinal, total = int(m.group(1)), int(m.group(2))
    if ordinal != 1:
        return False, "first search reported ordinal %d, expected 1" % ordinal
    if total < 3:
        return False, "the scrollback holds 3 echoes but the node reports %d matches" % total
    return True, "node says '%s'" % m.group(0)


def row_search_none(ev):
    d = ev.get("dump") or ""
    if 'no match for' not in d:
        return False, "no 'no match' node: a miss is silent in the accessibility tree"
    if "ZZZNOPE" not in d:
        return False, "the no-match node does not name the needle it failed on"
    return True, "node carries the no-match message and the needle"


def row_reconnect(ev):
    d = ev.get("dump") or ""
    if "Press Enter to reconnect" not in d:
        return False, "no reconnect prompt in the accessibility tree after the drop"
    return True, "node carries the reconnect prompt"


def row_reconnect_control(ev):
    """While the connection is up the prompt must not be there, or the row above proves nothing."""
    d = ev.get("dump") or ""
    if "Press Enter to reconnect" in d:
        return False, "the reconnect prompt is on screen while connected: the prompt does not mark a drop"
    return True, "no reconnect prompt while connected"


ROWS = {
    "search_match": row_search_match,
    "search_none": row_search_none,
    "reconnect": row_reconnect,
    "reconnect_control": row_reconnect_control,
}

SELF = {
    "search_match": (
        {"dump": 'content-desc="match 1 of 6 at line 42   n next  N prev  Esc exit"'},
        {"dump": '<node text="ash-1.36$" />'},
    ),
    "search_none": (
        {"dump": 'content-desc="no match for &quot;ZZZNOPE&quot;"'},
        {"dump": '<node text="ash-1.36$" />'},
    ),
    "reconnect": (
        {"dump": 'content-desc="Disconnected. Press Enter to reconnect to qa@10.0.2.2:22"'},
        {"dump": '<node text="Connected." />'},
    ),
    "reconnect_control": (
        {"dump": 'content-desc="Connected."'},
        {"dump": 'content-desc="Disconnected. Press Enter to reconnect to qa@10.0.2.2:22"'},
    ),
}


def self_test():
    bad = 0
    for row in sorted(SELF):
        good, wrong = SELF[row]
        gp, ge = ROWS[row](good)
        bp, be = ROWS[row](wrong)
        if not gp:
            print("SELFTEST FAIL %s should pass on its own evidence: %s" % (row, ge)); bad += 1
        if bp:
            print("SELFTEST FAIL %s should fail on the degenerate evidence: %s" % (row, be)); bad += 1
        print("%-18s own:%-5s %-58s degenerate:%-5s %s" % (row, "PASS" if gp else "FAIL", ge, "FAIL" if not bp else "PASS", be))
    print("self-test: %d rows, %d wrong" % (len(SELF), bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--row", choices=sorted(ROWS))
    ap.add_argument("--dump")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.row or not a.dump:
        ap.error("--row and --dump are required unless --self-test")
    try:
        d = open(a.dump, encoding="utf-8", errors="ignore").read()
    except OSError as e:
        print("%s FAIL cannot read dump: %s" % (a.row, e)); return 2
    ok, why = ROWS[a.row]({"dump": d})
    print("%s %s %s" % (a.row, "PASS" if ok else "FAIL", why))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
