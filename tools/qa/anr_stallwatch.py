#!/usr/bin/env python3
"""Fire on the app's own stall report, so a dump is taken while the main thread is slow instead of at four guessed moments.

WHY THIS EXISTS
  ANR-SAMPLE takes four dumps at four wall-clock points of the replayed stream, which is a lottery against a block that
  lasts a second or two: run 48914267329 dumped four times and every dump landed on an idle main thread, while the same
  run's log carries the app reporting 100, 84, 101, 102, 88 and 30 skipped frames. The app says when its main thread is
  in trouble - Choreographer prints "Skipped N frames!" from the thread that missed them - and the framework says it in
  "Input dispatching timed out". This file turns those two lines into a trigger, and the row takes the dump then.

  It is a filter, so it can be wrong in both directions and is tested on both: it must fire on the app's own stall at or
  over the threshold, and it must not fire on another process's stall, on a stall under the threshold, on a line before
  the row's mark, or twice on the same line. Run 48851744194 is why the pid filter exists: a SystemUI gap of 92157ms was
  read as this app's block because the reader did not check whose thread reported it.

WHAT IT PRINTS
  one JSON object per line on stdout:
    {"trigger":"choreographer"|"framework","at":"MM-DD HH:MM:SS.mmm","pid":"N","frames":N,"ms":N,"line":"<verbatim>"}
      ms is DERIVED from the frame count at 16.7ms a frame and is labelled as derived wherever it is printed. The
      verbatim line is what the cell quotes, because N is a frame count and never a duration.
    {"end":true,...}  always last, even when nothing fired: it carries how long it watched, how many lines it read, the
      app's pids, and the LARGEST app stall it saw with its frames and pid. A quiet trigger with no end record would
      read the same as a watcher that never ran.

USAGE
  python3 tools/qa/anr_stallwatch.py --log FILE --from N --frames 150 --pkg app.keyport.ide [--pid P] [--max-fires 3]
                                    [--timeout 240] [--poll 0.2]
  python3 tools/qa/anr_stallwatch.py --self-test
"""
import argparse
import json
import os
import re
import signal
import sys
import tempfile
import time

# 16.7ms is one frame at 60Hz, the rate the whole suite quotes. The product's number is the frame count; this constant
# exists so a cell can say "about N x 16.7ms" without inventing a precision the log does not carry.
FRAME_MS = 16.7

CHOR = re.compile(r'^(?P<at>\d\d-\d\d \d\d:\d\d:\d\d\.\d\d\d)\s+(?P<pid>\d+)\s+\d+\s+[VDIWEF] Choreographer: Skipped (?P<n>\d+) frames')
START = re.compile(r'Start proc (?P<pid>\d+):(?P<pkg>[^/ ]+)/')
TIMEOUT = re.compile(r'^(?P<at>\d\d-\d\d \d\d:\d\d:\d\d\.\d\d\d)\s+(?P<pid>\d+)\s+\d+\s+[VDIWEF] ')


class Watch:
    """The filter, with no clock and no file: feed it lines, it hands back what should be dumped."""

    def __init__(self, pkg, frames, pids=(), max_fires=3, emit_stalls=False):
        self.pkg = pkg
        self.threshold = int(frames)
        self.app = set(str(p) for p in pids if str(p).strip())
        self.max_fires = int(max_fires)
        # A STALL RECORD IS NOT A FIRE. With --stalls every app stall the watcher sees is printed with the log line
        # number it came from, so a caller can ask what happened INSIDE a window it opened (a freeze, a scroll, a row)
        # instead of only what the largest stall in the whole watch was - the number that made run 48949309334 report a
        # pre-freeze startup jank as the stall its 3000ms SIGSTOP produced.
        self.emit_stalls = bool(emit_stalls)
        self.fires = 0
        self.lines = 0
        self.stalls = 0
        self.best = None          # the largest app stall seen, fired or not
        self._fired = set()       # (timestamp, pid, frames) already fired on, so one stall is one dump
        self._n = 0

    def _stall(self, at, pid, n):
        self.stalls += 1
        if self.best is None or n > self.best['frames']:
            self.best = {'at': at, 'pid': pid, 'frames': n, 'ms': int(round(n * FRAME_MS))}
        return {'stall': True, 'n': self._n, 'at': at, 'pid': pid, 'frames': n,
                'ms': int(round(n * FRAME_MS))}

    def feed(self, line):
        """One logcat line in, one trigger record out (or None)."""
        self._n += 1
        self.lines += 1
        m = START.search(line)
        if m:
            if m.group('pkg') == self.pkg:
                self.app.add(m.group('pid'))
            return None
        m = CHOR.match(line)
        if m:
            pid = m.group('pid')
            if pid not in self.app:
                return None            # another process's stall: not this app's number, ever
            n = int(m.group('n'))
            srec = self._stall(m.group('at'), pid, n)
            # DEDUP ON THE STALL, NOT ON THE LINE NUMBER. A reprinted line (logcat buffer handoff) is the same stall and
            # must not cost a second dump; keying on the line index made every reprint look new.
            key = (m.group('at'), pid, n)
            if n < self.threshold or key in self._fired or self.fires >= self.max_fires:
                return srec if self.emit_stalls else None
            self._fired.add(key)
            self.fires += 1
            return {'trigger': 'choreographer', 'n': self._n, 'at': m.group('at'), 'pid': pid, 'frames': n,
                    'ms': int(round(n * FRAME_MS)), 'line': line.rstrip('\n')}
        if 'Input dispatching timed out' in line:
            pid = ''
            tm = TIMEOUT.match(line)
            if tm:
                pid = tm.group('pid')
            if self.pkg not in line and pid not in self.app:
                return None
            key = ('fw', (tm.group('at') if tm else ''), pid, line[:120])
            if key in self._fired or self.fires >= self.max_fires:
                return None
            self._fired.add(key)
            self.fires += 1
            return {'trigger': 'framework', 'at': (tm.group('at') if tm else ''), 'pid': pid,
                    'frames': None, 'ms': None, 'line': line.rstrip('\n')}
        return None

    def end(self, watched_s):
        return {'end': True, 'watched_s': int(watched_s), 'lines': self.lines, 'app_pids': sorted(self.app),
                'fires': self.fires, 'stalls': self.stalls, 'trigger_frames': self.threshold,
                'trigger_ms': int(round(self.threshold * FRAME_MS)),
                'max_frames': (self.best['frames'] if self.best else None),
                'max_ms': (self.best['ms'] if self.best else None),
                'max_pid': (self.best['pid'] if self.best else None),
                'max_at': (self.best['at'] if self.best else None)}


def watch_file(path, start, w, timeout, poll, emit):
    """Read the file from line `start`, feeding new whole lines, until `timeout` seconds or the caller stops us."""
    t0 = time.time()
    off = 0
    buf = ''
    # The mark is a LINE COUNT, so the file is read from its beginning once and the first `start` lines are dropped: a
    # byte offset cannot be derived from a line count, and guessing one would silently start mid-line.
    skipped = 0
    try:
        f = open(path, 'r', errors='replace')
    except OSError:
        emit(w.end(time.time() - t0))
        return
    with f:
        while time.time() - t0 < timeout:
            chunk = f.read()
            if chunk:
                buf += chunk
                *whole, buf = buf.split('\n')
                for line in whole:
                    if skipped < start:
                        skipped += 1
                        continue
                    rec = w.feed(line)
                    if rec:
                        emit(rec)
            else:
                time.sleep(poll)
    emit(w.end(time.time() - t0))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--log')
    ap.add_argument('--from', dest='start', type=int, default=0)
    ap.add_argument('--frames', type=int, default=150)
    ap.add_argument('--pkg', default='app.keyport.ide')
    ap.add_argument('--pid', action='append', default=[])
    ap.add_argument('--max-fires', type=int, default=3)
    ap.add_argument('--timeout', type=int, default=240)
    ap.add_argument('--poll', type=float, default=0.2)
    ap.add_argument('--stalls', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.log:
        print('--log is required', file=sys.stderr)
        return 2
    w = Watch(a.pkg, a.frames, a.pid, a.max_fires, emit_stalls=a.stalls)
    started = time.time()

    def emit(rec):
        sys.stdout.write(json.dumps(rec) + '\n')
        sys.stdout.flush()

    def stop(*_):
        # THE ELAPSED TIME IS THE READING, NOT A PLACEHOLDER. This said end(0) until run 48923376838 printed
        # "0 fire(s) in 0s" for two legs that had watched for twenty seconds each - a zero beside a real reading.
        emit(w.end(time.time() - started))
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    watch_file(a.log, a.start, w, a.timeout, a.poll, emit)
    return 0


APP = 'app.keyport.ide'


FW_SHELL = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'anr_fw_selftest.sh')
FW_VARS = {'owned.txt': 'ANR_FW_OWNED', 'other.txt': 'ANR_FW_OTHER'}


def fw_fixture(name):
    """One framework-timeout line, taken from the shell reader's own payload in anr_fw_selftest.sh.

    The pair is deliberately shared: the Python watcher and the shell reader decide the same question about the same
    line, and a second hand-written copy is how the two answers drift. A synthetic payload may not live as a file under
    fixtures/ - that directory is for bytes a device produced - so the one copy lives beside the shell reader and this
    function reads it out of there. A missing or empty line is a hard failure, not a skip: a self-test that reads
    nothing and passes is the same defect as a check nobody runs.
    """
    var = FW_VARS[name]
    with open(FW_SHELL, encoding='utf-8') as f:
        text = f.read()
    m = re.search(r"^%s='(.*)'$" % var, text, re.M)
    if not m or not m.group(1).strip():
        raise SystemExit('anr_stallwatch: %s carries no %s payload line, so the pair the two readers share is gone '
                         'and this self-test measured nothing' % (os.path.basename(FW_SHELL), var))
    return m.group(1)


def self_test():
    """Every case here is a way this filter can be wrong, including the two that would make it useless."""
    cases = []
    fails = []

    def chk(name, cond):
        cases.append(name)
        if not cond:
            fails.append(name)

    line = lambda ts, pid, n: '12-12 02:34:57.730 %s %s I Choreographer: Skipped %d frames!  The application may be doing too much work on its main thread.' % (pid, pid, n)

    # 1 fires on the app's own stall at exactly the threshold
    w = Watch(APP, 150, ['32237'])
    r = w.feed(line('x', 32237, 150))
    chk('fires at exactly the threshold', r and r['trigger'] == 'choreographer' and r['frames'] == 150)

    # 2 does not fire one frame under it
    w = Watch(APP, 150, ['32237'])
    chk('quiet one frame under the threshold', w.feed(line('x', 32237, 149)) is None)

    # 3 another process's stall is never this app's - the 48851744194 failure
    w = Watch(APP, 150, ['32237'])
    chk('ignores a foreign pid', w.feed(line('x', 4418, 280)) is None)
    chk('a foreign stall is not counted as the app\'s', w.end(1)['max_frames'] is None)

    # 4 the app's pid learned from a Start proc line, after a restart
    w = Watch(APP, 150, ['31659'])
    w.feed('12-12 02:34:00.000  900  900 I ActivityManager: Start proc 32237:app.keyport.ide/u0a123 for activity')
    r = w.feed(line('x', 32237, 180))
    chk('learns the app pid from Start proc', r and r['pid'] == '32237')

    # 5 a Start proc for another package does not enroll it
    w = Watch(APP, 150, [])
    w.feed('12-12 02:34:00.000  900  900 I ActivityManager: Start proc 5000:com.other.app/u0a9 for activity')
    chk('does not enroll another package', w.feed(line('x', 5000, 300)) is None)

    # 6 the framework line naming the package fires
    # THE TWO FRAMEWORK LINES COME FROM fixtures/anr_fw/, THE SAME FILES lib/anr.inc.sh's shell reader is proved against.
    # They were written inline here, and the monolith's anr_fw_line grew a second, unattributed reading of the same line
    # that could PASS a row on another process's timeout. One pair of lines, two readers, so they cannot drift apart again.
    w = Watch(APP, 150, ['32237'])
    r = w.feed(fw_fixture('owned.txt'))
    chk('fires on the framework timeout naming the package', r and r['trigger'] == 'framework')

    # 7 the framework line naming another package does not
    w = Watch(APP, 150, ['32237'])
    chk('ignores a framework timeout for another package', w.feed(fw_fixture('other.txt')) is None)

    # 8 one stall is one dump
    w = Watch(APP, 150, ['32237'])
    w.feed(line('x', 32237, 200))
    chk('does not fire twice on the same line', w.feed(line('x', 32237, 200)) is None)

    # 9 the cap holds, and the largest stall is still recorded past it
    w = Watch(APP, 150, ['32237'], max_fires=2)
    for n in (160, 170, 190):
        w.feed(line('x', 32237, n))
    e = w.end(3)
    chk('honours the fire cap', e['fires'] == 2)
    chk('still records the largest stall past the cap', e['max_frames'] == 190)

    # 10 the end record always carries a reading, even when nothing fired
    w = Watch(APP, 150, ['32237'])
    w.feed(line('x', 32237, 102))
    e = w.end(9)
    chk('end record carries the largest app stall', e['max_frames'] == 102 and e['max_pid'] == '32237')
    chk('end record says the trigger it used', e['trigger_frames'] == 150 and e['trigger_ms'] == 2505)

    # 11 ms is derived from frames, and the verbatim line is carried
    w = Watch(APP, 150, ['32237'])
    r = w.feed(line('x', 32237, 150))
    chk('derives ms from frames', r['ms'] == 2505)
    chk('carries the verbatim line', r['line'].startswith('12-12 02:34:57.730 32237 32237 I Choreographer:'))

    # 12 the line filter reads a real file from a line mark, and skips what is before it
    fd, path = tempfile.mkstemp()
    try:
        with os.fdopen(fd, 'w') as fh:
            fh.write(line('x', 32237, 300) + '\n')       # line 1, before the mark
            fh.write('12-12 02:34:58.000  1  1 I Unrelated: nothing\n')  # line 2, the mark
        got = []
        watch_file(path, 2, Watch(APP, 150, ['32237']), 1, 0.05, got.append)
        chk('a stall before the mark is not a trigger', not [g for g in got if g.get('trigger')])
        chk('the end record is emitted on a real file', got and got[-1].get('end') is True)
        got = []
        watch_file(path, 0, Watch(APP, 150, ['32237']), 1, 0.05, got.append)
        chk('a stall after the mark is a trigger', [g for g in got if g.get('trigger')])
    finally:
        os.unlink(path)

    # THE LABEL AND THE EXIT COME FROM ONE VALUE, AND THE LABEL IS NOT ITS OWN COMPARISON. This loop used to print
    # "ok" or "FAIL" from `c not in fails`, which the mutation harness inverts like any other comparison: the flipped
    # copy printed FAIL for every case and still exited 0, because the flip changed the label and not the verdict. A
    # self-test whose report and whose exit can disagree is the defect this file exists to catch, one level up.
    for c in cases:
        print('%s %s' % ('FAIL' if fails.count(c) else 'ok  ', c))
    print('%d case(s), %d failed' % (len(cases), len(fails)))
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())
