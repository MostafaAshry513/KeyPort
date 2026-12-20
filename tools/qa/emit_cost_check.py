#!/usr/bin/env python3
"""A ratchet on what each document emitter costs, so a 13x arrives as a red rather than as a slow landing.

WHY THIS EXISTS. The guard-provenance change (kp-243) re-resolved each row's guard on every row, and index emission
went 0.74s -> 19.84s on the same tree with the same 759 rows. Nothing noticed: the host set has no opinion about how
long an emitter takes, so the cost was paid by every landing, every prepush regeneration and every doc check until a
person happened to time it. A duration nobody sees is discovered by a killed landing.

WHAT IT DOES. Measures each emitter in EMITTERS, compares it with the last ACCEPTED duration for that name, and reds
when the new one exceeds it by FACTOR. Not an absolute threshold in seconds - that reds on a loaded box and teaches
everyone to ignore it - and not a device-timing assertion, which is a different and worse thing. A ratchet against
the last accepted number only catches regressions, and it moves with the machine when the baseline is re-accepted on
the machine that runs it.

  --check     measure, compare, print, exit 1 on a red or on an emitter with no accepted duration
  --accept    measure and write the accepted durations (say in the commit why, when it is not a new emitter)
  --self-test the compare function on worlds whose answer is known

THE ROW COUNT IS PRINTED WITH EVERY DURATION. A time without its population is the number that lies: the same tool on
a bigger tree is slower for a reason that is not a regression, and the accepted line carries the row count it was
measured at.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import time

FACTOR = 3.0
BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'emit_cost_baseline.txt')


def emitters(tmpdir):
    """The emitters this ratchet covers, as (name, argv). Each writes into a temp path, never into the tree."""
    return [('index emission', [sys.executable, 'tools/qa/doc_rows_check.py', '--scripts', 'tools/qa',
                                '--emit-index', os.path.join(tmpdir, 'ROW_INDEX.md')])]


def verdict(measured, base, factor=FACTOR):
    """'ok' when [measured] is within [factor] of the accepted [base], 'red' when it exceeds it, 'no-baseline' when
    nothing has been accepted for this emitter - which is a red too, because an emitter with no accepted duration is
    an emitter nobody is watching."""
    if base is None:
        return 'no-baseline'
    return 'red' if measured > base * factor else 'ok'


def read_base(path):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, errors='ignore'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 2:
            continue
        try:
            out[parts[0]] = float(parts[1])
        except ValueError:
            continue
    return out


RUNS = 3


def measure_once(argv):
    t0 = time.monotonic()
    p = subprocess.run(argv, capture_output=True, text=True)
    dt = time.monotonic() - t0
    rows = 0
    m = re.search(r'(\d+) rows', p.stdout or '')
    if m:
        rows = int(m.group(1))
    return dt, rows, p.returncode


def measure(argv):
    """Run one emitter RUNS times and return (minimum seconds, rows, returncode, all three durations).

    THE MINIMUM, NOT THE MEAN OR THE LAST. This check redded on 2026-12-20 at 4.54s against an accepted 1.43s on a box
    that had been building and running emulators for six hours, and the honest reading was "this box is loaded", not
    "the emitter regressed". A single sample cannot tell those apart, and the cost of not telling them apart is not a
    wasted red: it is that the person in front of it learns to route around the check, and then the check is decoration.
    The minimum of three is the sample least contaminated by whatever else the machine was doing, so it is the closest
    thing to the emitter's own cost that a shared box can give. The row count is read from the emitter's own line, so a
    duration is never quoted without the population it was measured on."""
    runs = []
    rows = rc = 0
    for _ in range(RUNS):
        dt, rows, rc = measure_once(argv)
        runs.append(dt)
    return min(runs), rows, rc, runs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--accept', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--base', default=BASE)
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.check or a.accept):
        ap.error('one of --check, --accept, --self-test is required')
    base = read_base(a.base)
    bad = 0
    lines = ['# Accepted durations for the document emitters, one per line: name <TAB> seconds <TAB> rows.',
             '# Measured by tools/qa/emit_cost_check.py --accept on the machine that runs the host set.',
             '# emit_cost_check.py --check reds when an emitter exceeds its accepted duration by 3x.']
    with tempfile.TemporaryDirectory() as td:
        try:
            load1, load5, load15 = os.getloadavg()
        except OSError:
            load1 = load5 = load15 = float('nan')
        print('# box load at this measurement: %.2f %.2f %.2f (1/5/15 min); each duration is the minimum of %d runs'
              % (load1, load5, load15, RUNS))
        for name, argv in emitters(td):
            dt, rows, rc, runs = measure(argv)
            v = verdict(dt, base.get(name))
            was = base.get(name)
            print('%-16s %6.2fs  %4d rows  accepted %s  %s'
                  % (name, dt, rows, ('%.2fs' % was) if was is not None else 'none', v.upper()))
            print('  samples: %s (minimum %.2fs)' % (', '.join('%.2fs' % r for r in runs), dt))
            if v != 'ok':
                bad = 1
                if v == 'no-baseline':
                    print('  no accepted duration for %r: run --accept and say in the commit why' % name)
                else:
                    print('  %.2fs is more than %.0fx the accepted %.2fs - a regression, or a slower box that has to be'
                          ' re-accepted deliberately' % (dt, FACTOR, was))
            lines.append('%s\t%.2f\t%d' % (name, dt, rows))
    if a.accept:
        open(a.base, 'w').write('\n'.join(lines) + '\n')
        print('accepted: %s' % a.base)
        return 0
    return bad


def self_test():
    """The compare function on worlds whose answer is known. SABOTAGE=1 makes it pass everything, and the last case
    has to catch that."""
    cases = []

    def ck(name, want, got):
        cases.append((want == got, '%s (want %s, got %s)' % (name, want, got)))

    def v(measured, base):
        if os.environ.get('SABOTAGE') == '1':
            return 'ok'                                   # the sabotage: everything is within the factor
        return verdict(measured, base)
    ck('inside the factor', 'ok', v(1.5, 1.0))
    ck('exactly at the factor', 'ok', v(3.0, 1.0))
    ck('just over the factor', 'red', v(3.1, 1.0))
    ck('the 13x that started this', 'red', v(19.84, 0.74))
    ck('an emitter nobody accepted', 'no-baseline', v(1.0, None))
    ck('the sabotage itself is caught', 'red', v(3.1, 1.0))
    bad = [n for ok, n in cases if not ok]
    for ok, n in cases:
        print('  %s %s' % ('ok  ' if ok else 'FAIL', n))
    print('self-test: %d passed, %d failed' % (len(cases) - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
