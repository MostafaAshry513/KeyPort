#!/usr/bin/env python3
"""Reject a row whose evidence cell is empty or a bare "-", because that cell is the row's only claim to have measured.

WHY THIS EXISTS
  SET3 was the worst of them: evidence was a bare "-", and the verdict then took a second live adb call instead of
  judging the capture the row had already taken - so the row both cited nothing and measured something else. EF08 is a
  MANUAL row whose cell is a bare "-" while its text says the judgement lives in EF08u, which PASSes in the same run
  with e8u.xml and e8r.xml: the subject was measured and the cell cites nothing. A dash is not a citation, and an empty
  cell is not a smaller citation.

  The evidence slot is the LAST argument the call actually passes (res/resm/resq read $4, resn/resnc read $3), so the
  check is a property of the call site, not of the row's text. A call that is short of its emitter's arity is already
  red in emitter_args_check and is not judged twice here.

  AND A CALL THAT IS SHORT OF THE FULL ARITY CAN STILL HAVE ITS EVIDENCE IN THE LAST SLOT IT GIVES. The shared emitter
  shifts: `[ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"` puts the caller's THIRD argument into $4, so `resn ID FEATURE
  REASON` is a call whose last given argument is the evidence - that is where the reason lands. So a site is judged
  when its count is inside the range its emitter accepts, from the lowest the dispatch allows to the full arity, and
  the argument judged is always args[-1]. Judging only the exact full arity is what made this check blind: with
  arity_resolved returning a pair, `argc != arity` compared an int to a tuple, every site was skipped, and the summary
  read "0 row(s) cite nothing" - a pass shape over a scan that looked at nothing.

BASELINE
  tools/qa/evidence_cell_baseline.txt, one entry per line: "<file> <row-id>". The lint reds on a violation that is not
  listed and on a listed entry that no longer exists, so the list can only shrink. Keying on the row id rather than the
  line keeps an entry meaningful when the file moves around it.

SHAPES CONSIDERED AND REFUSED, WITH THEIR POPULATIONS
  Three widenings of this file were proposed and all three were refused on measurement before any of them shipped. They
  are written down so nobody derives them again from first principles and arrives at the same place a week later:
  - "the feature cell must carry a measurement" (a $ or a digit): 581 of 1440 row sites, 40%, across 67 files. Most are
    legitimate - presence rows, rows whose number is in the status argument, rows whose subject is a frame.
  - "the evidence cell must name a non-image artifact": 271 of 1466 sites, 18%, and the population is mostly the suite's
    frame-judged rows (accept_rows.sh, diff_frames.sh) where the frame IS the subject.
  - the conjunction of the two (no value in the feature text AND images-only evidence): 57 of 1466, 4%. Reading those 57
    showed the same frame idiom, so the narrow number was not a narrow defect.
  The hole all three aimed at is real - a FAIL whose ledger line a reader cannot check, which is how AB2 read on the
  2026-12-23 run before that row was rewritten - but none of these shapes is the hole, and a lint that reds on the
  suite's own idiom teaches people to ignore the lint. A future proposal should bring a population count with it.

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
    """(violations, judged) - the sites that cite nothing, and how many sites this pass actually looked at.

    THE SECOND NUMBER IS NOT DECORATION. This check's failure mode tonight was not a wrong finding but no findings
    over a scan that judged nothing, which prints exactly like a clean tree. A caller that cannot say how many call
    sites it judged cannot claim coverage, so the count travels with the result.
    """
    qa = os.path.join(root, "tools", "qa")
    found = []
    judged = 0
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
            res = eac.arity_resolved(path, src, name, inc, cache)
            if res is None:
                continue      # the emitter is supplied at run time, so this site has no arity to judge it by
            declared, lowest = res
            if argc > declared or argc < lowest:
                continue      # a genuinely short or over-long call is emitter_args_check's subject, not this one
            judged += 1
            ev = (args[-1] or "").strip()
            # THE ARGUMENT ARRIVES AS WRITTEN, QUOTES AND ALL: "-" is a dash in a cell, and stripping the quotes first
            # is what makes that comparable to the empty string it means.
            if len(ev) >= 2 and ev[0] == ev[-1] and ev[0] in "\"'":
                ev = ev[1:-1]
            if ev in EMPTY:
                found.append((os.path.relpath(path, qa), line, row_id, ev))
    return found, judged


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


def _annotate(where):
    """The GitHub annotation prefix, or nothing when this run is a fixture rather than the tree.

    A SELF-TEST THAT PROVES A REFUSAL MUST NOT ANNOTATE THE RUN. This lint proves it refuses a stale baseline entry by
    driving one, and the proof printed `::error file=tools/qa/rows.sh::...` - so a green self-test put error annotations
    on every host run that read as stale entries in the tree. On 21 Dec that cost a cycle chasing three entries that do
    not exist: two from this fixture and one from dump_anchor_lint's, on a green tree. A fixture's refusal belongs in the
    log, not in the run's annotation stream.
    """
    return "::error " + where if where else ""


def run(root, baseline_path=BASELINE, list_only=False, annotate=True):
    found, judged = scan(root)
    base = load_baseline(baseline_path)
    new = [f for f in found if (f[0], f[2]) not in base]
    stale = sorted(base - {(f[0], f[2]) for f in found})
    if list_only:
        for f, n, rid, ev in found:
            print("%s:%d  %s  evidence=%s" % (f, n, rid, ev or '""'))
        return 0
    for f, n, rid, ev in new:
        print(_annotate("file=tools/qa/%s,line=%d::" % (f, n) if annotate else "") +
              "row %s writes %s in its evidence cell - the cell is the row's only claim to have measured something, so "
              "an empty one or a dash cites nothing" % (rid, 'an empty cell' if not ev else '"%s"' % ev))
    for f, rid in stale:
        print(_annotate("file=tools/qa/%s::" % f if annotate else "") +
              "the baseline lists %s but that row now cites something - remove the entry, so the list keeps meaning "
              "something" % rid)
    if judged == 0:
        print("evidence cells: 0 call site(s) judged - a scan that looked at nothing is not a clean tree, so this is "
              "a red and not a pass")
        return 1
    if new or stale:
        print("evidence cells: %d call site(s) judged, %d row(s) citing nothing and not in the baseline, %d stale "
              "baseline entry(s), %d known" % (judged, len(new), len(stale), len(found) - len(new)))
        return 1
    print("evidence cells: %d call site(s) judged, %d row(s) cite nothing, every one a named entry in the baseline; "
          "no new one" % (judged, len(found)))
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
        got = {f[2] for f in scan(d)[0]}
        if got == {"BARE1", "BARE2"}:
            print("PASS the dash and the empty cell are found, the citing row and the short call are not")
        else:
            print("FAIL expected BARE1 and BARE2, got %s" % sorted(got))
            ok = False
        # THE SHIFTING EMITTER, WHICH IS THE CASE THAT WAS BLIND IN THE TREE. A three-argument call to an emitter that
        # opens with `[ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"` passes its evidence in the LAST argument it gives, because
        # the shift puts the third one into $4. Judged only at the exact full arity, every one of those sites is skipped
        # and a scan that looked at nothing prints like a clean tree.
        open(os.path.join(qa, "shift.sh"), "w").write(
            'resn() { local r=MANUAL\n'
            '  [ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"\n'
            '  echo "| $1 | $2 | $r | NO-SIGNAL: $4 |"; }\n'
            'resn SHIFT-EMPTY "a reason that is empty" ""\n'
            'resn SHIFT-CITES "a reason that cites a dump" "d1.xml 3 nodes"\n')
        shift_got = {f[2] for f in scan(d)[0] if f[0].endswith("shift.sh")}
        if shift_got == {"SHIFT-EMPTY"}:
            print("PASS a three-argument call to the shifting emitter is judged, and its last argument is the cell")
        else:
            print("FAIL the shifting emitter: expected only SHIFT-EMPTY, got %s" % sorted(shift_got))
            ok = False
        os.remove(os.path.join(qa, "shift.sh"))
        b = os.path.join(d, "baseline.txt")
        open(b, "w").write("# named debt, not a silence\nrows.sh BARE1\nrows.sh BARE2\n")
        if run(d, b, annotate=False) == 0:
            print("PASS both violations, listed in the baseline, are green")
        else:
            print("FAIL a baseline entry did not turn a violation green")
            ok = False
        open(os.path.join(qa, "rows.sh"), "w").write('res() { echo "| $1 | $2 | $3 | $4 |"; }\nres OK1 "cites" 1 "s1.xml"\n')
        if run(d, b, annotate=False) == 1:
            print("PASS a baseline entry whose row now cites something is red, so the list can only shrink")
        else:
            print("FAIL a stale baseline entry was accepted")
            ok = False
    # THE REAL TREE, NOT ONLY THE FIXTURE. Every case above runs on a sample this file writes, so a scan that judges
    # nothing passes all of them - which is exactly what happened: arity_resolved started returning a pair, the
    # comparison against it was always true, and the fixture agreed because the fixture's scan found nothing either.
    # This case runs the same scan over the repository the file lives in and refuses a count of zero.
    repo = os.path.dirname(os.path.dirname(HERE))   # scan() takes the repo root, and HERE is <repo>/tools/qa
    _rf, rjudged = scan(repo)
    if rjudged > 0:
        print("PASS the scan of the real tree judges %d call site(s) - a scan that judges none cannot be a pass" % rjudged)
    else:
        print("FAIL the scan of the real tree judged no call site at all: this check is blind, not clean")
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
