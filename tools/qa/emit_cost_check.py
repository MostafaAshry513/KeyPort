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


# THE CONTROL: A FIXED WORKLOAD MEASURED ON THE SAME BOX AT THE SAME MOMENT. Without it this check cannot tell slow
# code from a slow machine, and on 2026-12-25 it could not: it redded at 3.75s against an accepted 1.25s on this box and
# at 3.79s on a clean worktree of a commit nobody had touched. A red that fires on every box that is not the box which
# accepted the number is a red people route around, and then the check is decoration. The control is arithmetic and
# string work with no I/O and no subprocess, so it measures the interpreter and the CPU the emitter will also be paying
# for; the emitter's cost is then read relative to the machine rather than as an absolute claim about it.
CONTROL_WORK = 400000


def control_once():
    t0 = time.monotonic()
    s = ''.join('| row %d | %d |\n' % (i, (i * 7919) % 100003) for i in range(CONTROL_WORK))
    n = len(re.findall(r'\| (\d+) \|', s))
    return time.monotonic() - t0, n


def measure_control(runs=None):
    """The minimum of RUNS control passes - the same rule as the emitter, so the two are comparable."""
    runs = RUNS if runs is None else runs
    best = None
    for _ in range(runs):
        dt, _n = control_once()
        best = dt if best is None else min(best, dt)
    return best


def scaled_budget(base, control_now, control_base):
    """The accepted duration, widened by how much slower this box is than the box that accepted it.

    NEVER TIGHTENED. A faster box does not make the budget smaller than what was accepted, because the accepted number is
    a promise about the code made on a known machine: tightening it on a quicker box reds code nobody changed, which is
    the same noise in the other direction. What this fixes is the case that actually happens - a loaded or slower box -
    and it says in the line which factor it applied, so a reader can tell a regression from the weather.
    """
    if base is None:
        return None
    if not control_base or control_base <= 0 or not control_now:
        return base
    return base * max(1.0, control_now / control_base)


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
        ctrl = measure_control()
        ctrl_base = base.get('control')
        scale = (max(1.0, ctrl / ctrl_base) if (ctrl_base and ctrl_base > 0 and ctrl) else 1.0)
        print('control: %.3fs  accepted %s  factor x%.2f%s'
              % (ctrl, ('%.3fs' % ctrl_base) if ctrl_base else 'none', scale,
                 '' if ctrl_base else ' - NO CONTROL ACCEPTED, so every duration below is unscaled and cannot tell slow '
                                      'code from a slow box'))
        if not ctrl_base:
            bad = 1
        for name, argv in emitters(td):
            dt, rows, rc, runs = measure(argv)
            was = base.get(name)
            budget = scaled_budget(was, ctrl, ctrl_base)
            v = verdict(dt, budget)
            print('%-16s %6.2fs  %4d rows  accepted %s  budget %s  %s'
                  % (name, dt, rows, ('%.2fs' % was) if was is not None else 'none',
                     ('%.2fs' % budget) if budget is not None else 'none', v.upper()))
            print('  samples: %s (minimum %.2fs)' % (', '.join('%.2fs' % r for r in runs), dt))
            if v != 'ok':
                bad = 1
                if v == 'no-baseline':
                    print('  no accepted duration for %r: run --accept and say in the commit why' % name)
                else:
                    print('  %.2fs is more than %.0fx the accepted %.2fs scaled to this box (%.2fs at control x%.2f) - a'
                          ' regression, not a slower box: the control is what says which' % (dt, FACTOR, was, budget, scale))
            lines.append('%s\t%.2f\t%d' % (name, dt, rows))
    if a.accept:
        lines.append('control\t%.3f\t0' % ctrl)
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
    # THE SCALING, ON WORLDS WHOSE ANSWER IS KNOWN. A control that makes the box twice as slow doubles the budget; a
    # FASTER box does not tighten it, because a faster box reding unchanged code is the same noise in the other
    # direction. This is the sixth instance of rule 26's family: without it the red cannot be told apart from the weather.
    ck('a box twice as slow gets twice the budget', 2.50, round(scaled_budget(1.25, 0.80, 0.40), 2))
    ck('a faster box keeps the accepted budget', 1.25, scaled_budget(1.25, 0.20, 0.40))
    ck('no accepted control leaves the budget unscaled', 1.25, scaled_budget(1.25, 0.40, None))
    ck('no accepted duration has no budget', None, scaled_budget(None, 0.40, 0.40))
    ck('the scaled budget turns a 3x reading green on a 3x box', 'ok', verdict(3.0, scaled_budget(1.25, 1.20, 0.40)))
    ck('and a reading over the factor red on the box that accepted it', 'red', verdict(3.9, scaled_budget(1.25, 0.40, 0.40)))
    bad = [n for ok, n in cases if not ok]
    for ok, n in cases:
        print('  %s %s' % ('ok  ' if ok else 'FAIL', n))
    print('self-test: %d passed, %d failed' % (len(cases) - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
