#!/usr/bin/env python3
"""Judges the tightened verified rows, and proves each one can go red.

These are the five rows that carry the audited verified percentage. Each of them used to pass on a
value that a broken build also produces:

  F05 :330  the dump was taken before Enter, and the completion popup itself renders the candidate,
            so "os.getcwd" in the dump proved only that the popup opened.
  F19 :415  the fixture's own bytes contain 0xE9 and never contain c3 a9, so a build that never
            saved the file passed.
  F15 :365  "for n in xs" is exactly the characters the user typed; the ':' and the pass line that
            only the snippet body supplies were not asserted.
  F15 :368  the same assertion through a different injection path: it tests the harness, not the
            product, so it is marked harness-only rather than tightened.
  F15 :228  asserts markdown preview, so it is repointed to F16.
  R09 :457  cmp before vs undo passes when the replace did nothing; the tightened row first requires
            that the replace changed the file.

Each row has a twin that must produce the opposite result: f05_control presses Esc instead of Enter,
f15_control types the same keys against a prefix with no snippet. The self-test feeds every row its
own evidence and the degenerate evidence, and fails if the row does not separate them.

  tools/qa/verified_rows.py --self-test
  tools/qa/verified_rows.py --row f05_insert --dump out/f05.xml
  tools/qa/verified_rows.py --row f19_1252 --hex out/cp-hex.txt --before out/cp-before.txt --after out/cp-after.txt
  tools/qa/verified_rows.py --row r09_undo --before out/f-before.txt --after out/f-after.txt --undo out/f-undo.txt
"""
import argparse
import re
import sys

COL = re.compile(r"Col (\d+)")


def col_of(dump):
    m = COL.search(dump)
    return int(m.group(1)) if m else None


def hex_bytes(s):
    """Byte tokens from `od -An -tx1` output."""
    return re.findall(r"[0-9a-f]{2}", s.lower())


def row_f05_insert(ev):
    dump = ev.get("dump", "")
    col = col_of(dump)
    if "os.getcwd" not in dump:
        return False, "buffer has no os.getcwd after Enter"
    if col == 7:
        return False, "status still Col 7: Enter closed the popup without inserting"
    return True, "os.getcwd in the buffer, caret moved (Col %s)" % col


def row_f05_control(ev):
    dump = ev.get("dump", "")
    col = col_of(dump)
    if "os.getcwd" in dump:
        return False, "Esc left os.getcwd on screen: the assertion is satisfied by the popup, not by an insert"
    if col != 7:
        return False, "Esc changed the caret to Col %s: the control did not hold still" % col
    return True, "os.getcwd absent and caret still Col 7 after Esc"


def row_f19_1252(ev):
    toks = hex_bytes(ev.get("hex", ""))
    joined = " ".join(toks)
    if "c3 a9" in joined:
        return False, "file holds c3 a9: saved as UTF-8, not windows-1252"
    if "e9" not in toks:
        return False, "file lost the e9 byte"
    if "78" not in toks:
        return False, "file has no 0x78: the typed x never reached the disk, so a no-op save passes"
    before, after = ev.get("before"), ev.get("after")
    if before is not None and after is not None:
        if len(after) != len(before) + 1:
            return False, "file is %d bytes, expected %d (one byte longer)" % (len(after), len(before) + 1)
    return True, "e9 kept, 0x78 written, no c3 a9, %d bytes" % len(ev.get("after") or b"")


def row_f15_snippet(ev):
    dump = ev.get("dump", "")
    if "for n in xs:" not in dump:
        return False, "no 'for n in xs:' - the colon only the snippet body supplies is missing"
    if not re.search(r"\bpass\b", dump):
        return False, "no pass line: the body was not inserted"
    return True, "snippet body present: 'for n in xs:' and the pass line"


def row_f15_control(ev):
    dump = ev.get("dump", "")
    if "for n in xs:" in dump:
        return False, "the snippet text appeared for a prefix with no snippet"
    return True, "no snippet text for the no-snippet prefix"


def row_f16_markdown(ev):
    dump = ev.get("dump", "")
    if not re.search(r'text="Title Heading"', dump):
        return False, "no node reading exactly 'Title Heading'"
    return True, "rendered heading node present"


def row_r09_undo(ev):
    before, after, undo = ev.get("before"), ev.get("after"), ev.get("undo")
    if before is None or after is None or undo is None:
        return False, "missing one of before/after/undo"
    if after == before:
        return False, "the replace changed nothing, so the undo comparison proves nothing"
    if undo != before:
        return False, "undo did not restore the file byte for byte"
    return True, "replace changed the file and one undo restored it exactly"


ROWS = {
    "f05_insert": row_f05_insert,
    "f05_control": row_f05_control,
    "f19_1252": row_f19_1252,
    "f15_snippet": row_f15_snippet,
    "f15_control": row_f15_control,
    "f16_markdown": row_f16_markdown,
    "r09_undo": row_r09_undo,
}

# evidence that shows the row's result, and evidence a broken build would produce
SELF = {
    "f05_insert": (
        {"dump": '<node text="os.getcwd" /><node text="Ln 1, Col 10" />'},
        {"dump": '<node text="os.getcwd" /><node text="Ln 1, Col 7" />'},
    ),
    "f05_control": (
        {"dump": '<node text="os.getc" /><node text="Ln 1, Col 7" />'},
        {"dump": '<node text="os.getcwd" /><node text="Ln 1, Col 7" />'},
    ),
    "f19_1252": (
        {"hex": "63 61 66 e9 78 0a", "before": b"caf\xe9\n", "after": b"caf\xe9x\n"},
        {"hex": "63 61 66 e9 0a", "before": b"caf\xe9\n", "after": b"caf\xe9\n"},
    ),
    "f15_snippet": (
        {"dump": '<node text="for n in xs:" /><node text="pass" />'},
        {"dump": '<node text="for n in xs" />'},
    ),
    "f15_control": (
        {"dump": '<node text="qqnxs" />'},
        {"dump": '<node text="for n in xs:" />'},
    ),
    "f16_markdown": (
        {"dump": '<node text="Title Heading" /><node text="- item one" />'},
        {"dump": '<node text="# Title Heading" />'},
    ),
    "r09_undo": (
        {"before": b"hello\n", "after": b"HOLA\n", "undo": b"hello\n"},
        {"before": b"hello\n", "after": b"hello\n", "undo": b"hello\n"},
    ),
}


def self_test():
    bad = 0
    for row in sorted(SELF):
        good, wrong = SELF[row]
        gp, ge = ROWS[row](good)
        bp, be = ROWS[row](wrong)
        if not gp:
            print("SELFTEST FAIL %s should pass on its own evidence: %s" % (row, ge))
            bad += 1
        if bp:
            print("SELFTEST FAIL %s should fail on the degenerate evidence: %s" % (row, be))
            bad += 1
        print("%-15s own:%-5s %-70s degenerate:%-5s %s" % (row, "PASS" if gp else "FAIL", ge, "FAIL" if not bp else "PASS", be))
    print("self-test: %d rows, %d wrong" % (len(SELF), bad))
    return 1 if bad else 0


def read(p):
    if p is None:
        return None
    try:
        return open(p, "rb").read()
    except OSError as e:
        print("cannot read %s: %s" % (p, e))
        sys.exit(2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--row", choices=sorted(ROWS))
    ap.add_argument("--dump")
    ap.add_argument("--hex")
    ap.add_argument("--before")
    ap.add_argument("--after")
    ap.add_argument("--undo")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.row:
        ap.error("--row is required unless --self-test")
    ev = {}
    if a.dump:
        ev["dump"] = read(a.dump).decode("utf-8", "ignore")
    if a.hex:
        ev["hex"] = read(a.hex).decode("utf-8", "ignore")
    for k in ("before", "after", "undo"):
        v = getattr(a, k)
        if v:
            ev[k] = read(v)
    ok, why = ROWS[a.row](ev)
    print("%s %s %s" % (a.row, "PASS" if ok else "FAIL", why))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
