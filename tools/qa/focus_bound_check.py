#!/usr/bin/env python3
"""PTY0f's bound must stay strictly below the app's own focus-claim window.

The two numbers mean different things and that is why they differ: the row holds the product
to what a person accepts before their first keystroke, while the pane keeps claiming past
that so a slow device still ends up with a working terminal. Comments say so in both places,
and comments drift - nothing reds when they do. This check makes the relationship a fact of
the tree instead: read the app's total window (FOCUS_CLAIM_STEP_MS * FOCUS_CLAIM_TRIES in
TerminalPane.kt) and the row's threshold (the `-le N` in PTY0f's verdict in pty_rows.sh) and
refuse a tree where the row's bound has caught up with or passed the app's window.

Usage: focus_bound_check.py [--app FILE] [--rows FILE] [--self-test]
Exit 0 when the bound is strictly below the window, 1 when it is not or a number is missing.
"""
import argparse
import os
import re
import sys
import tempfile

APP = 'app/src/main/kotlin/app/keyport/ide/TerminalPane.kt'
ROWS = 'tools/qa/pty_rows.sh'

STEP = re.compile(r'FOCUS_CLAIM_STEP_MS\s*=\s*(\d+)')
TRIES = re.compile(r'FOCUS_CLAIM_TRIES\s*=\s*(\d+)')
ROW = re.compile(r'res PTY0f\b.*?-le (\d+)', re.S)


def read_window(app_path):
    """The app's total claim window in ms, or (None, why)."""
    try:
        text = open(app_path, encoding='utf-8', errors='replace').read()
    except OSError as e:
        return None, 'cannot read %s: %s' % (app_path, e)
    step, tries = STEP.search(text), TRIES.search(text)
    if not step:
        return None, '%s declares no FOCUS_CLAIM_STEP_MS' % app_path
    if not tries:
        return None, '%s declares no FOCUS_CLAIM_TRIES' % app_path
    return int(step.group(1)) * int(tries.group(1)), 'FOCUS_CLAIM_STEP_MS %s x FOCUS_CLAIM_TRIES %s' % (step.group(1), tries.group(1))


def read_bound(rows_path):
    """PTY0f's threshold in ms, or (None, why)."""
    try:
        text = open(rows_path, encoding='utf-8', errors='replace').read()
    except OSError as e:
        return None, 'cannot read %s: %s' % (rows_path, e)
    m = ROW.search(text)
    if not m:
        return None, '%s declares no PTY0f row with a -le bound' % rows_path
    return int(m.group(1)), 'PTY0f -le %s' % m.group(1)


def run(app_path, rows_path):
    window, why_w = read_window(app_path)
    bound, why_b = read_bound(rows_path)
    if window is None:
        print('focus bound: %s' % why_w)
        return 1
    if bound is None:
        print('focus bound: %s' % why_b)
        return 1
    print('focus bound: app window %d ms (%s), row bound %d ms (%s)' % (window, why_w, bound, why_b))
    if bound >= window:
        print('focus bound: FAIL - the row bound %d is not strictly below the app window %d. The two numbers mean '
              'different things; making them match deletes one of the meanings.' % (bound, window))
        return 1
    print('focus bound: ok - the row demands %d ms, the app keeps trying for %d ms' % (bound, window))
    return 0


def selftest():
    cases = []
    with tempfile.TemporaryDirectory() as d:
        app = os.path.join(d, 'TerminalPane.kt')
        rows = os.path.join(d, 'pty_rows.sh')

        def write(step, tries, bound):
            open(app, 'w').write('private const val FOCUS_CLAIM_STEP_MS = %dL\nprivate const val FOCUS_CLAIM_TRIES = %d\n' % (step, tries))
            open(rows, 'w').write('res PTY0f "the terminal takes real Android focus ($F -> ${FD:-no} ms)" $([ -n "$FD" ] && [ "$FD" -le %d ] && echo 1 || echo 0) "x"\n' % bound)

        write(50, 200, 3000)
        cases.append(('a bound below the window is green', run(app, rows) == 0))

        write(50, 60, 3000)                      # window 3000, bound 3000
        cases.append(('a bound equal to the window is red', run(app, rows) == 1))

        write(50, 40, 3000)                      # window 2000, bound above it
        cases.append(('a bound above the window is red', run(app, rows) == 1))

        open(app, 'w').write('// no constants here\n')
        open(rows, 'w').write('res PTY0f "x" 1 "y"\n')
        cases.append(('a missing constant is red, not skipped', run(app, rows) == 1))

        open(app, 'w').write('private const val FOCUS_CLAIM_STEP_MS = 50L\nprivate const val FOCUS_CLAIM_TRIES = 200\n')
        open(rows, 'w').write('res PTY0b "no bound here" 1 "y"\n')
        cases.append(('a missing row bound is red', run(app, rows) == 1))

    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('focus bound self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--app', default=APP)
    ap.add_argument('--rows', default=ROWS)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    return selftest() if a.self_test else run(a.app, a.rows)


if __name__ == '__main__':
    sys.exit(main())
