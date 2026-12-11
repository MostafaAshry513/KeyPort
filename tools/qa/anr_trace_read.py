#!/usr/bin/env python3
"""Read the ANR trace Android wrote: which process, which moment, and where its main thread was.

WHY THIS EXISTS
  ANR-TRACE counted files. `captured 4 file(s) from /data/anr` was its whole reading, so a green ANR row has meant "a
  file landed in the artifact" since the day it was written, and every green ANR row in this repo's history says only
  that. Run 48192680555's ANR was an input-dispatch timeout with a 12 MB tab open; whether the trace showed a main thread
  spinning in a render or blocked on a lock was never read by anything.

WHAT IT READS
  A trace file is a sequence of process sections, each opened by a line "----- pid <pid> at <date> -----" and closed by
  "----- end <pid> -----". Inside the section the app's threads are blocks that begin with a quoted thread name, and the
  one that matters is "main". This prints, for the section that belongs to the package (matched on its "Cmd line:" line,
  or on a pid the caller names):

    the file, the pid, and the moment Android wrote it
    the main thread's state line ("main" prio=5 tid=1 Blocked, Runnable, Native ...)
    its frames, outermost last, up to --frames
    every "waiting to lock" / "waiting on" line with the holder named in the same trace, which is what a deadlock looks
    like and what an overload does not

WHAT IT CANNOT SAY, and the row's evidence repeats it
  The trace is written WHEN THE TIMEOUT IS DECLARED, five seconds after the input arrived. It shows where the main thread
  was at that moment. It does not contain the dispatch that hung, the key code, or the five seconds - those are the logcat
  line the run already reads. A reader that let a green row imply otherwise would be worse than the file count.

USAGE
  anr_trace_read.py --dir DIR --pkg app.keyport.ide [--pid N] [--frames 12]
  anr_trace_read.py --self-test
"""
import argparse
import os
import re
import sys

SECTION = re.compile(r'^----- pid (\d+) at (.+?) -----\s*$')
END = re.compile(r'^----- end (\d+) -----')
CMDLINE = re.compile(r'^Cmd line: (\S+)')
THREAD = re.compile(r'^"([^"]+)"')
LOCK = re.compile(r'(waiting to lock|waiting on|held by|held mutator lock|locked <)')


def read_sections(path):
    """[{pid, at, lines, cmd}] for every process section in one trace file."""
    try:
        lines = open(path, errors='replace').read().splitlines()
    except OSError:
        return []
    out, cur = [], None
    for line in lines:
        m = SECTION.match(line)
        if m:
            cur = {'pid': m.group(1), 'at': m.group(2), 'lines': [], 'cmd': ''}
            out.append(cur)
            continue
        if cur is None:
            continue
        if END.match(line):
            cur = None
            continue
        if not cur['cmd']:
            c = CMDLINE.match(line)
            if c:
                cur['cmd'] = c.group(1)
        cur['lines'].append(line)
    return out


def main_block(section):
    """The main thread's state line and frames."""
    lines = section['lines']
    start = None
    for i, line in enumerate(lines):
        t = THREAD.match(line)
        if t and t.group(1) == 'main':
            start = i
            break
    if start is None:
        return None, []
    frames = []
    for line in lines[start + 1:]:
        if THREAD.match(line):
            break
        if line.strip().startswith('at ') or line.strip().startswith('native:'):
            frames.append(line.strip())
    return lines[start].strip(), frames


def locks(section):
    return [l.strip() for l in section['lines'] if LOCK.search(l)]


def pick(sections, pkg, pid=None):
    for s in sections:
        if pid and s['pid'] == str(pid):
            return s
        if not pid and s['cmd'] == pkg:
            return s
    return None


def summarise(directory, pkg, pid=None, frames=12):
    files = sorted(f for f in os.listdir(directory) if not f.startswith('.')) if os.path.isdir(directory) else []
    seen_pids, chosen, scanned = [], None, []
    for f in files:
        path = os.path.join(directory, f)
        secs = read_sections(path)
        scanned.append((f, [s['pid'] for s in secs]))
        for s in secs:
            if s['pid'] not in seen_pids:
                seen_pids.append(s['pid'])
        got = pick(secs, pkg, pid)
        if got:
            chosen = (f, got)
            break
    if chosen is None:
        return 2, ('no trace section for %s in %d file(s); pids present: %s'
                   % (pid and 'pid %s' % pid or pkg, len(files),
                      ', '.join('%s(%s)' % (f, ' '.join(p) or '-') for f, p in scanned) or 'none')), None
    f, sec = chosen
    state, fr = main_block(sec)
    if state is None:
        return 1, ('the section for pid %s in %s has no "main" thread block' % (sec['pid'], f)), None
    lk = locks(sec)
    head = 'pid %s, written %s, from %s' % (sec['pid'], sec['at'], f)
    detail = 'main: %s' % state
    if fr:
        detail += ' | frames: ' + ' <- '.join(fr[:frames])
    if lk:
        detail += ' | locks: ' + '; '.join(lk[:4])
    return 0, head, detail


def self_test():
    import tempfile
    d = tempfile.mkdtemp()
    good = ('----- pid 4242 at 2026-12-11 00:55:14 -----\n'
            'Cmd line: app.keyport.ide\n'
            '"main" prio=5 tid=1 Runnable\n'
            '  | group="main" sCount=0 dsCount=0\n'
            '  | held mutator lock exclusive owner tid=1\n'
            '  at android.view.View.measure(View.java:26000)\n'
            '  at android.view.ViewGroup.measureChild(ViewGroup.java:7000)\n'
            '  at com.keyport.editor.EditorView.onDraw(EditorView.kt:412)\n'
            '"Signal Catcher" prio=5 tid=3 Waiting\n'
            '----- end 4242 -----\n')
    other = ('----- pid 999 at 2026-12-10 21:00:00 -----\n'
             'Cmd line: com.other.app\n'
             '"main" prio=5 tid=1 Sleeping\n'
             '----- end 999 -----\n')
    cases = []
    open(os.path.join(d, 'a.txt'), 'w').write(other + good)
    rc, head, detail = summarise(d, 'app.keyport.ide')
    cases.append((rc == 0 and 'pid 4242' in head, 'the app section is found past another process (%s)' % head))
    cases.append(('EditorView.onDraw' in (detail or ''), 'the main thread frames are read (%s)' % (detail or '')[:80]))
    cases.append(('held mutator lock' in (detail or ''), 'the lock lines are read'))

    d2 = tempfile.mkdtemp()
    open(os.path.join(d2, 'b.txt'), 'w').write(other)
    rc, why, _ = summarise(d2, 'app.keyport.ide')
    cases.append((rc == 2 and 'pids present' in why, 'no section for the app is NO-SIGNAL naming what was there (%s)' % why))

    d3 = tempfile.mkdtemp()
    open(os.path.join(d3, 'c.txt'), 'w').write('----- pid 7 at 2026-12-11 00:00:00 -----\nCmd line: app.keyport.ide\n'
                                               '"Signal Catcher" prio=5 tid=3 Waiting\n----- end 7 -----\n')
    rc, why, _ = summarise(d3, 'app.keyport.ide')
    cases.append((rc == 1, 'a section with no main block is its own answer (%s)' % why))

    rc, why, _ = summarise(tempfile.mkdtemp(), 'app.keyport.ide')
    cases.append((rc == 2 and 'none' in why, 'an empty directory says so (%s)' % why))

    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('anr_trace_read self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir')
    ap.add_argument('--pkg')
    ap.add_argument('--pid')
    ap.add_argument('--frames', type=int, default=12)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.dir or not a.pkg:
        ap.error('--dir and --pkg are required')
    rc, head, detail = summarise(a.dir, a.pkg, a.pid, a.frames)
    if rc == 0:
        print('%s; %s' % (head, detail))
    else:
        print(head, file=sys.stderr if rc == 1 else sys.stdout)
    return rc


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
