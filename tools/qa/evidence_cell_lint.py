#!/usr/bin/env python3
"""Reject a row whose evidence cell is empty or a bare "-", because that cell is the row's only claim to have measured.

WHY THIS EXISTS
  SET3 was the worst of them: evidence was a bare "-", and the verdict then took a second live adb call instead of
  judging the capture the row had already taken - so the row both cited nothing and measured something else. EF08 is a
  MANUAL row whose cell is a bare "-" while its text says the judgement lives in EF08u, which PASSes in the same run
  with e8u.xml and e8r.xml: the subject was measured and the cell cites nothing. A dash is not a citation, and an empty
  cell is not a smaller citation.

  The evidence slot is the LAST argument of every emitter in this tree (res/resm/resq read $4, resn/resnc read $3), so
  the check is a property of the call site, not of the row's text. A call that is short of its emitter's arity is
  already red in emitter_args_check and is not judged twice here: its last argument is not in the evidence slot.

BASELINE
  tools/qa/evidence_cell_baseline.txt, one entry per line: "<file> <row-id>". The lint reds on a violation that is not
  listed and on a listed entry that no longer exists, so the list can only shrink. Keying on the row id rather than the
  line keeps an entry meaningful when the file moves around it.

USAGE
  evidence_cell_lint.py [--root .] [--list] [--self-test]
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import emitter_args_check as eac

BASELINE = os.path.join(HERE, "evidence_cell_baseline.txt")
EMITTERS = ("res", "resn", "resm", "resnc", "resq")
EMPTY = ("", "-", "--", '""', "''")


def scan(root):
    qa = os.path.join(root, "tools", "qa")
    found = []
    # THE ARITY IS RESOLVED THE WAY THE SHELL RESOLVES IT, through the includes and the runner that sources the file -
    # the same hole kp-163 closed in emitter_args_check: a script that inherits its emitter has no definition of its own,
    # and reading only its own text would leave its evidence cells unjudged while the summary read as full coverage.
    cache = {}
    inc = eac.includers(qa, cache)
    for path in eac.scripts(qa):
        try:
            src = open(path, errors="replace").read()
        except OSError:
            continue
        for line, name, argc, row_id, args in eac.call_sites(src):
            if name not in EMITTERS:
                continue
            arity = eac.arity_resolved(path, src, name, inc, cache)
            if arity is None or argc != arity:
                continue      # a short or over-long call is emitter_args_check's subject, not this one
            ev = (args[-1] or "").strip()
            # THE ARGUMENT ARRIVES AS WRITTEN, QUOTES AND ALL: "-" is a dash in a cell, and stripping the quotes first
            # is what makes that comparable to the empty string it means.
            if len(ev) >= 2 and ev[0] == ev[-1] and ev[0] in "\"'":
                ev = ev[1:-1]
            if ev in EMPTY:
                found.append((os.path.relpath(path, qa), line, row_id, ev))
    return found


def load_baseline(path=BASELINE):
    entries = set()
    if not os.path.isfile(path):
        return entries
    for line in open(path, errors="replace"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 1)
        if len(parts) == 2:
            entries.add((parts[0], parts[1]))
    return entries


def run(root, baseline_path=BASELINE, list_only=False):
    found = scan(root)
    base = load_baseline(baseline_path)
    new = [f for f in found if (f[0], f[2]) not in base]
    stale = sorted(base - {(f[0], f[2]) for f in found})
    if list_only:
        for f, n, rid, ev in found:
            print("%s:%d  %s  evidence=%s" % (f, n, rid, ev or '""'))
        return 0
    for f, n, rid, ev in new:
        print("::error file=tools/qa/%s,line=%d::row %s writes %s in its evidence cell - the cell is the row's only "
              "claim to have measured something, so an empty one or a dash cites nothing"
              % (f, n, rid, 'an empty cell' if not ev else '"%s"' % ev))
    for f, rid in stale:
        print("::error file=tools/qa/%s::the baseline lists %s but that row now cites something - remove the entry, so "
              "the list keeps meaning something" % (f, rid))
    if new or stale:
        print("evidence cells: %d row(s) citing nothing and not in the baseline, %d stale baseline entry(s), %d known"
              % (len(new), len(stale), len(found) - len(new)))
        return 1
    print("evidence cells: %d row(s) cite nothing, every one a named entry in the baseline; no new one" % len(found))
    return 0


def self_test():
    ok = True
    import tempfile
    sample = (
        'res() { echo "| $1 | $2 | $3 | $4 |"; }\n'
        'resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |"; }\n'
        'res OK1 "cites a dump" 1 "s1.xml 3 nodes"\n'
        'res BARE1 "cites a dash" 1 "-"\n'
        'resn BARE2 "cites nothing" ""\n'
        'res SHORT1 "short call, not this check" "went into the ok slot"\n'
    )
    with tempfile.TemporaryDirectory() as d:
        qa = os.path.join(d, "tools", "qa")
        os.makedirs(qa)
        open(os.path.join(qa, "rows.sh"), "w").write(sample)
        got = {f[2] for f in scan(d)}
        if got == {"BARE1", "BARE2"}:
            print("PASS the dash and the empty cell are found, the citing row and the short call are not")
        else:
            print("FAIL expected BARE1 and BARE2, got %s" % sorted(got))
            ok = False
        b = os.path.join(d, "baseline.txt")
        open(b, "w").write("# named debt, not a silence\nrows.sh BARE1\nrows.sh BARE2\n")
        if run(d, b) == 0:
            print("PASS both violations, listed in the baseline, are green")
        else:
            print("FAIL a baseline entry did not turn a violation green")
            ok = False
        open(os.path.join(qa, "rows.sh"), "w").write('res() { echo "| $1 | $2 | $3 | $4 |"; }\nres OK1 "cites" 1 "s1.xml"\n')
        if run(d, b) == 1:
            print("PASS a baseline entry whose row now cites something is red, so the list can only shrink")
        else:
            print("FAIL a stale baseline entry was accepted")
            ok = False
    print("self-test: PASS" if ok else "self-test: FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    ap.add_argument("--baseline", default=BASELINE)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    return run(a.root, a.baseline, a.list)


if __name__ == "__main__":
    sys.exit(main())
