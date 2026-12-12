#!/usr/bin/env python3
"""A verdict expression must not run a command substitution as a command.

WHY THIS EXISTS
  qa_touch.sh wrote the MB3 verdict as

    $([ "$MBOK" = 1 ] && $(term_menu_ok "$H0" "$H1" "$T1P" && echo 1 || echo 0) || echo 0)

  A command substitution yields TEXT, and text in command position is run as a command: the shell tried to run
  the program `1`, wrote "1: command not found" to stderr, took that non-zero status, and fell through to
  `echo 0`. The row was 0 - a FAIL - whatever its predicate said, and it printed every one of its own facts as
  satisfied beside the red (gate 47794249745, row MB3: "Terminal 1/1 ... Terminal 2/2 ... menu opened=1 | FAIL").

  Nothing else in this tree can see that shape. The predicate's own self-test passed, because the predicate was
  fine; the row was written, so no row was missing; and the count was one FAIL among the others, which reads as
  a product red. It stayed latent for as long as the row was MANUAL/NO-SIGNAL: the guard that reaches the
  expression only came true on the run that broke.

  The check is static because the defect is static: `&& $(` and `|| $(` always mean the same thing.

WHAT IT CHECKS
  No line of a script under --scripts puts a command substitution in command position - `&& $(` or `|| $(`.
  The count prints with its population, "N of M script(s), K line(s)", so a check that read one file cannot
  look like a check that read ninety-nine.

USAGE
  python3 tools/qa/verdict_expr_check.py
  python3 tools/qa/verdict_expr_check.py --self-test   prove it can go red
"""
import argparse
import glob
import os
import re
import sys
import tempfile

# A command substitution in command position. `&& $(cmd)` and `|| $(cmd)` run cmd's OUTPUT as a program; there
# is no use of that shape in a QA script, and the one that existed was a verdict that could never be 1.
BAD = re.compile(r'(?:&&|\|\|)\s*\$\(')

# The line this check was written for, kept verbatim as the self-test's red case.
HISTORIC = ('res MB3 "menu opened=$MBOK" $([ "$MBOK" = 1 ] && '
            '$(term_menu_ok "$H0" "$H1" "$T1P" && echo 1 || echo 0) || echo 0) "mb3e.xml"\n')
FIXED = ('res MB3 "menu opened=$MBOK" '
         '$(term_menu_ok "$H0" "$H1" "$T1P" "$MBOK" && echo 1 || echo 0) "mb3e.xml"\n')


def scan(path):
    """(line number, line) for every line of path that runs a substitution in command position."""
    hits = []
    with open(path, errors='ignore') as f:
        for n, line in enumerate(f, 1):
            if line.lstrip().startswith('#'):
                continue
            if BAD.search(line):
                hits.append((n, line.rstrip()))
    return hits


def enter_tree():
    """Make this script's own tree the working directory, so every path in this file means the same thing wherever the
    check is run from.

    WHY. Every default here was relative to the current directory, so a run from tools/qa - which is where every other
    self-test in that directory is run from - globbed tools/qa/tools/qa, found nothing, and printed "scanned 0 scripts
    ... 0 new" with exit status 0: an empty population and a clean one printed the same sentence, in the same words,
    with the same exit status. Run from anywhere else it judged whatever tree the caller happened to be standing in -
    a copy of tools/qa left under /tmp made one run read 124 scripts of a tree that is not this one and call it clean.

    tools/qa/apply_patch.sh compares a patched tree against a base tree by running these checks from two directories,
    and it compares their printed paths, so the answer has to be this script's tree AND the paths have to be written
    the way they were written before: relative to the tree root. Changing the working directory does both; rewriting
    the paths to absolute ones would have made every base-tree defect look new and refused every landing.
    """
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    if os.getcwd() != root:
        os.chdir(root)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()

    if a.self_test:
        d = tempfile.mkdtemp()
        bad = os.path.join(d, 'historic.sh')
        good = os.path.join(d, 'fixed.sh')
        open(bad, 'w').write(HISTORIC)
        open(good, 'w').write(FIXED)
        cases = [
            ('the historic MB3 line is a defect', 1, len(scan(bad))),
            ('the fixed line is clean', 0, len(scan(good))),
        ]
        # A check that cannot red is not a check: sabotage the pattern and require the historic line to pass.
        global BAD
        keep = BAD
        BAD = re.compile(r'^$')
        cases.append(('sabotaged pattern lets the historic line through', 0, len(scan(bad))))
        BAD = keep
        p = f = 0
        for name, want, got in cases:
            if want == got:
                p += 1
                print(f'  ok   {name}')
            else:
                f += 1
                print(f'  FAIL {name} (want {want}, got {got})')
        print(f'verdict_expr_check self-test: {p + f} cases, {f} failed')
        return 0 if f == 0 else 1

    enter_tree()
    files = sorted(glob.glob(os.path.join(a.scripts, '*.sh')))
    if not files:
        print(f'verdict_expr_check: no scripts under {a.scripts}', file=sys.stderr)
        return 2
    total = 0
    for path in files:
        for n, line in scan(path):
            total += 1
            print(f'{path}:{n}: command substitution in command position - its output is run as a program, '
                  f'so the verdict is 0 whatever the predicate says')
            print(f'    {line.strip()[:200]}')
    print(f'verdict_expr_check: {len(files)} script(s), {total} line(s) with a command substitution in '
          f'command position')
    return 0 if total == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
