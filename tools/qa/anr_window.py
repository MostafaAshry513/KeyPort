#!/usr/bin/env python3
"""What the frame source saw INSIDE the window a leg opened, and whether the leg's own hold is accounted for.

WHY THIS EXISTS
  Run 48949309334 froze the app for 3000ms, the freeze landed (the app's own log has a 3.035s gap), and the row still
  reported "largest stall 58 frames (about 969ms)" - because that number was the pre-freeze startup jank, the largest
  stall in the WHOLE watch, printed as the stall the hold produced. Two defects in one cell: a number from a window the
  leg did not open, and no check that the number corresponds to the hold the leg applied.

  So the leg's reading is computed here, from the records the watcher wrote with their log line numbers, restricted to
  [freeze_start, resume]. And the leg is made to account for its own hold: the app's log gap across the freeze is a
  frame-independent witness of how long the process was actually stopped, so a hold of 3000ms that reads as 0 frames in
  the window says so in words instead of printing a smaller stall as if it were the answer.

  THIS IS NOT A VERDICT. It prints shell assignments; the row decides what they mean.

USAGE
  python3 tools/qa/anr_window.py --logcat FILE --raw RAW.jsonl --pid P --hold-ms N --mark0 N --mark1 N
                                 [--tolerance-ms N]
  Output (eval'd by the caller):
    WIN_STALLS=0 WIN_MAXF= WIN_MAXMS= WIN_MAXAT= WIN_GAP_MS=3035 WIN_SELFCHECK=ok
    WIN_SELFCHECK='held 3000ms, the app log gap read 3035ms, the watcher read 0 frame(s) in the window'
"""
import argparse
import json
import re
import sys

LINE = re.compile(r'^(?P<at>\d\d-\d\d \d\d:\d\d:\d\d\.\d\d\d)\s+(?P<pid>\d+)\s')
TS = re.compile(r'^(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d\d\d)$')


def ts_ms(at):
    m = TS.match(at or '')
    if not m:
        return None
    mo, d, h, mi, s, ms = (int(x) for x in m.groups())
    return ((((mo * 31 + d) * 24 + h) * 60 + mi) * 60 + s) * 1000 + ms


def q(v):
    return "'" + str(v).replace("'", "'\\''") + "'"


def self_test():
    """The cases that matter: a stall outside the window is not the window's, and a hold that is not witnessed is said."""
    import os
    import tempfile
    d = tempfile.mkdtemp()
    raw = os.path.join(d, 'raw.jsonl')
    with open(raw, 'w') as f:
        f.write(json.dumps({'stall': True, 'n': 5, 'at': 'a', 'pid': '1', 'frames': 200, 'ms': 3340}) + '\n')
        f.write(json.dumps({'stall': True, 'n': 20, 'at': 'b', 'pid': '1', 'frames': 58, 'ms': 969}) + '\n')
        f.write(json.dumps({'trigger': 'choreographer', 'n': 21, 'at': 'b', 'pid': '1', 'frames': 58}) + '\n')
        f.write(json.dumps({'stall': True, 'n': 90, 'at': 'c', 'pid': '1', 'frames': 300, 'ms': 5010}) + '\n')
    log = os.path.join(d, 'logcat.txt')
    with open(log, 'w') as f:
        f.write('12-12 08:47:36.663 31932 31932 I KeyPort : before\n')
        f.write('12-12 08:47:39.698 31932 31932 I KeyPort : after\n')
        f.write('12-12 08:47:39.699 999 999 I Other: not this app\n')
    cases = []

    def run(args):
        import subprocess
        out = subprocess.run([sys.executable, os.path.abspath(__file__)] + args, capture_output=True, text=True).stdout
        import shlex
        return dict(kv.split('=', 1) for kv in shlex.split(out.strip()))

    r = run(['--raw', raw, '--hold-ms', '0', '--mark0', '10', '--mark1', '40'])
    cases.append(('a stall before the window is not counted', r['WIN_STALLS'] == '1'))
    cases.append(('the largest stall inside the window is the reading', r['WIN_MAXF'].strip("'") == '58'))
    r = run(['--raw', raw, '--hold-ms', '0', '--mark0', '0', '--mark1', '100'])
    cases.append(('a wider window sees the stall outside the narrow one', r['WIN_MAXF'].strip("'") == '300'))
    r = run(['--raw', raw, '--logcat', log, '--pid', '31932', '--hold-ms', '3000', '--mark0', '1', '--mark1', '1'])
    cases.append(('the app log gap witnesses a 3000ms hold', r['WIN_GAP_MS'].strip("'") == '3035'))
    cases.append(('a witnessed hold passes the self-check', r['WIN_SELFCHECK'].strip("'") == 'ok'))
    r = run(['--raw', raw, '--logcat', log, '--pid', '31932', '--hold-ms', '3000', '--mark0', '1', '--mark1', '1',
             '--tolerance-ms', '10'])
    cases.append(('an unwitnessed hold says so instead of printing a number',
                  'held 3000ms' in r['WIN_SELFCHECK'] and '3035ms' in r['WIN_SELFCHECK']))
    r = run(['--raw', raw, '--logcat', log, '--pid', '777', '--hold-ms', '3000', '--mark0', '1', '--mark1', '1'])
    cases.append(('a pid with no lines has no witness at all', 'no witness' in r['WIN_SELFCHECK']))
    bad = 0
    for name, ok in cases:
        print(('ok   ' if ok else 'FAIL ') + name)
        bad += 0 if ok else 1
    print('%d case(s), %d failed' % (len(cases), bad))
    return 1 if bad else 0


def _parser():
    ap = argparse.ArgumentParser()
    ap.add_argument('--logcat')
    ap.add_argument('--raw')
    ap.add_argument('--pid', default='')
    ap.add_argument('--hold-ms', type=int, default=0)
    ap.add_argument('--mark0', type=int, default=-1)
    ap.add_argument('--mark1', type=int, default=-1)
    ap.add_argument('--tolerance-ms', type=int, default=1000)
    ap.add_argument('--self-test', action='store_true')
    return ap


def window_report(a):
    """The arithmetic, with the arguments already parsed: returns the values the caller prints.

    It is a function rather than the body of main so the mutation operator can break it and require the self-test to red -
    a subject that declares a target which does not exist is the ceremony this table exists to prevent.
    """
    stalls = 0
    maxf = ''
    maxms = ''
    maxat = ''
    try:
        with open(a.raw, errors='replace') as f:
            for line in f:
                try:
                    rec = json.loads(line)
                except ValueError:
                    continue
                if not rec.get('stall'):
                    continue
                n = rec.get('n')
                if a.mark0 >= 0 and (n is None or n < a.mark0):
                    continue
                if a.mark1 >= 0 and (n is None or n > a.mark1):
                    continue
                stalls += 1
                fr = rec.get('frames')
                if fr is not None and (maxf == '' or fr > maxf):
                    maxf, maxms, maxat = fr, rec.get('ms'), rec.get('at')
    except OSError:
        pass

    # THE HOLD'S OWN WITNESS. The app's log gap across the freeze says how long the process was stopped, and it does
    # not depend on the app drawing anything - which is exactly what a SIGSTOPped process cannot do.
    gap = ''
    if a.logcat and a.pid:
        prev = None
        first_after = None
        idx = 0
        try:
            with open(a.logcat, errors='replace') as f:
                for line in f:
                    idx += 1
                    m = LINE.match(line)
                    if not m or m.group('pid') != a.pid:
                        continue
                    t = ts_ms(m.group('at'))
                    if t is None:
                        continue
                    if a.mark0 < 0 or idx <= a.mark0:
                        prev = t
                    elif first_after is None:
                        first_after = t
        except OSError:
            pass
        if prev is not None and first_after is not None and first_after >= prev:
            gap = first_after - prev

    if a.hold_ms and gap == '':
        check = ('the app logged nothing before or after the freeze, so this leg has no witness of its own hold and its '
                 'frame reading is not attributable to it')
    elif a.hold_ms and abs(gap - a.hold_ms) > a.tolerance_ms:
        check = ('held %dms, the app log gap read %dms, the watcher read %s frame(s) in the window'
                 % (a.hold_ms, gap, maxf if maxf != '' else 0))
    else:
        check = 'ok'

    return {'WIN_STALLS': stalls, 'WIN_MAXF': q(maxf), 'WIN_MAXMS': q(maxms), 'WIN_MAXAT': q(maxat),
            'WIN_GAP_MS': q(gap), 'WIN_SELFCHECK': q(check)}


def main():
    ap = _parser()
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.logcat and not a.raw:
        print('--raw is required', file=sys.stderr)
        return 2
    vals = window_report(a)
    print(' '.join('%s=%s' % (k, v) for k, v in vals.items()))
    return 0


if __name__ == '__main__':
    sys.exit(main())
