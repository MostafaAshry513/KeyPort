#!/usr/bin/env python3
"""How long the app took to handle a key, read from the device clock and the app's own log.

WHY THIS EXISTS
  ANR-INDUCE has to measure how long a key waited, because that is the quantity "Input dispatching timed out ...
  Waited 5000ms for KeyEvent" is about. Two other instruments were tried and both were wrong on a real run. Frame
  statistics (run 48851744194) report the gap between two presents and were read across every pid, so a SystemUI gap of
  92157ms was reported as this app's block while the app's own longest gap was 909ms - and a dump taken inside that
  interval showed the app's main thread idle in __epoll_pwait, so the gap was not a block at all. The duration of
  `input keyevent` (run 48866677683) read 26ms on an idle app: the app logged both actions of that key 6ms apart, so the
  call returns when the event is queued, not when the app handled it, and every rung's "wait" was adb latency.

  What is left is the measurement the defect is made of: from the device clock reading taken in the same shell that
  injects the key, to the app's own "dpad-key code=N action=0" line. This file is that subtraction, kept out of the row
  script so it can be tested on its own.

WHAT IT PRINTS
  "<ms>|<the app's own line, verbatim>"  the first action=0 line for that key code, on one of the app's pids, at or
                                        after the reference.
  "none|<the reason>"                   no such line. That is a reading that could not be made, never a zero: the reason
                                        names the key code, the reference and the pid(s) it looked at.

USAGE
  python3 tools/qa/anr_keyline.py --log FILE --ref "MM-DD HH:MM:SS.mmm" --key 20 --pids "31284 31285"
  python3 tools/qa/anr_keyline.py --self-test
"""
import argparse
import datetime
import os
import re
import sys
import tempfile

STAMP = r'(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d\d\d)'
REF = re.compile(r'^' + STAMP + r'$')


def to_ms(groups):
    # A REAL CALENDAR, SO A RUN THAT CROSSES MIDNIGHT OR A MONTH BOUNDARY IS NOT A NEGATIVE WAIT. logcat prints no year, so a
    # leap year is used and the year rollover is folded back in below.
    mon, day, h, mi, s, msec = (int(x) for x in groups)
    return int(datetime.datetime(2000, mon, day, h, mi, s, msec * 1000).timestamp() * 1000)


YEAR_MS = 366 * 24 * 3600 * 1000


def waited(start, t):
    """ms from the reference to the app's line, or None when the line came before it."""
    d = t - start
    if d < -12 * 3600 * 1000:
        d += YEAR_MS     # the log's year rolled over inside our fixed year
    return None if d < 0 else d


def read(log, ref, key, pids):
    m = REF.match((ref or '').strip())
    if not m:
        return 'none|the device reference could not be read (got %r)' % (ref,)
    start = to_ms(m.groups())
    app = set(pids.split())
    line_pat = re.compile('^' + STAMP + r'\s+(\d+)\s+(\d+)\s+\w\s+KeyPort\s*:\s*dpad-key code=' + re.escape(key) + r' action=0\b')
    try:
        with open(log, errors='replace') as f:
            for line in f:
                mm = line_pat.match(line)
                if not mm or mm.group(7) not in app:
                    continue
                d = waited(start, to_ms(mm.groups()[:6]))
                if d is None:
                    continue
                return '%d|%s' % (d, line.strip())
    except OSError as e:
        return 'none|the log could not be read (%s)' % e
    return 'none|the app logged no dpad-key line for key code %s action=0 after the reference %s on pid(s) %s' % (
        key, (ref or '').strip(), ' '.join(sorted(app)) or 'none')


def self_test():
    tmp = tempfile.mkdtemp()
    log = os.path.join(tmp, 'logcat.txt')
    with open(log, 'w') as f:
        f.write('12-11 21:08:29.000 31284 31284 I KeyPort : dpad-key code=20 action=0 focus=PANEL edFocus=true primary=true\n')
        f.write('12-11 21:08:29.850 31284 31284 I KeyPort : dpad-key code=20 action=0 focus=EDITOR edFocus=true primary=true\n')
        f.write('12-11 21:08:29.856 31284 31284 I KeyPort : dpad-key code=20 action=1 focus=EDITOR edFocus=true primary=true\n')
        f.write('12-11 21:08:30.100 99999 99999 I KeyPort : dpad-key code=20 action=0 focus=EDITOR edFocus=true primary=true\n')
        f.write('12-11 21:08:30.200 31284 31284 I KeyPort : dpad-key code=19 action=0 focus=EDITOR edFocus=true primary=true\n')
        f.write('12-11 23:59:59.900 31284 31284 I KeyPort : dpad-key code=21 action=0 focus=EDITOR edFocus=true primary=true\n')
        f.write('12-12 00:00:00.400 31284 31284 I KeyPort : dpad-key code=21 action=0 focus=EDITOR edFocus=true primary=true\n')
    ok = fail = 0

    def check(name, got, want):
        nonlocal ok, fail
        if got == want:
            ok += 1
            print('  ok   %s' % name)
        else:
            fail += 1
            print('  FAIL %s\n         got  %r\n         want %r' % (name, got, want))

    # THE LINE AFTER THE REFERENCE, AND ITS TEXT, NOT ONLY THE NUMBER: the cell prints the line so a reader can check the
    # subtraction, so the subtraction has to hand back the same line it measured.
    got = read(log, '12-11 21:08:29.800', '20', '31284')
    check('a reference 50ms before the app line reads 50 and the line itself',
          got, '50|12-11 21:08:29.850 31284 31284 I KeyPort : dpad-key code=20 action=0 focus=EDITOR edFocus=true primary=true')
    # A LINE BEFORE THE REFERENCE IS ANOTHER ROW'S KEY, and must not be measured.
    check('the first line at or after the reference is the one measured, not a later one',
          read(log, '12-11 21:08:29.000', '20', '31284').split('|')[0], '0')
    check('a key handled before the reference is not measured',
          read(log, '12-11 21:08:29.860', '20', '31284').split('|')[0], 'none')
    # NO LINE AT ALL IS A READING THAT COULD NOT BE MADE, and the reason names the key code and the reference.
    got = read(log, '12-11 23:00:00.000', '20', '31284')
    check('no line after the reference says so and names the key code and the reference',
          got, 'none|the app logged no dpad-key line for key code 20 action=0 after the reference 12-11 23:00:00.000 on pid(s) 31284')
    # THE PID FILTER IS THE POINT: another process logging the same key must not be read as the app's.
    check('a line from a pid that is not the app is not measured',
          read(log, '12-11 21:08:30.050', '20', '31284').split('|')[0], 'none')
    check('and the same window with that pid included measures it',
          read(log, '12-11 21:08:30.050', '20', '31284 99999').split('|')[0], '50')
    # ACTION=1 ALONE IS NOT THE APP HANDLING THE KEY: the row measures the down event.
    check('an action=1 line alone is not a reading',
          read(log, '12-11 21:08:29.852', '20', '31284').split('|')[0], 'none')
    # A DIFFERENT KEY CODE IS NOT THIS KEY.
    check('a different key code is not measured',
          read(log, '12-11 21:08:30.150', '20', '31284').split('|')[0], 'none')
    # MIDNIGHT IS NOT A NEGATIVE WAIT.
    check('a key handled after midnight is measured across the day',
          read(log, '12-11 23:59:59.950', '21', '31284').split('|')[0], '450')
    # AN UNREADABLE REFERENCE IS ITS OWN SENTENCE.
    check('an unreadable reference says so',
          read(log, '', '20', '31284').split('|')[0], 'none')
    check('a missing log says so instead of no line',
          read(os.path.join(tmp, 'absent.txt'), '12-11 21:08:28.850', '20', '31284').startswith('none|the log could not be read'), True)
    print('anr_keyline self-test: %d passed, %d failed' % (ok, fail))
    return 0 if fail == 0 else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--log')
    ap.add_argument('--ref')
    ap.add_argument('--key')
    ap.add_argument('--pids')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.log and a.ref and a.key):
        print('anr_keyline: --log, --ref and --key are required', file=sys.stderr)
        return 2
    print(read(a.log, a.ref, a.key, a.pids or ''))
    return 0


if __name__ == '__main__':
    sys.exit(main())
