#!/usr/bin/env python3
"""A logcat read that filters on a tag set written at the call site drops every tag it does not name.

WHY THIS EXISTS
    lib/logcount.inc.sh:18 already holds the one answer: KP_LOGCAT_TAGS="KeyPort:V KpPerf:V KeyPortLsp:V AndroidRuntime:E
    *:S". Twenty scripts write their own filter instead - `adb logcat -d -s KeyPort` and `-s KeyPort AndroidRuntime:E` -
    and the difference is silent: a row asking for a KpPerf line (the quickopen/gitmarks/drawmarks perf lines,
    MainActivity.kt:4703, :7178, KpEditor.kt:1009) reads a buffer that never carried it and reports no-signal about a
    thing that happened.

WHAT IT DOES
    Reads every *.sh under tools/qa and names each logcat invocation that carries a tag filter of its own. A read that
    goes through $KP_LOGCAT_TAGS is green because it uses the source, not because it is on a list; a read with no tag
    filter at all is green because it drops nothing.

WHAT IT DOES NOT DO
    It does not judge what a row does with what it read - only which tags could have reached it.
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# A logcat read that names tags itself: -s, or a bare tag spec after the buffer flags.
FILTER = re.compile(r'\blogcat\b[^|;\n]*?\s(-s\s|--pid\b)')
USES_SOURCE = re.compile(r'\$(?:\{)?KP_LOGCAT_TAGS')
TAGS_AFTER_S = re.compile(r'\s-s\s+([^|;\n]+)')


def scan(files):
    """[(file, line number, the tag set it wrote)] - one entry per filtered read that does not use the source."""
    out = []
    for f in files:
        try:
            lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if line.lstrip().startswith('#'):
                continue
            if 'logcat' not in line:
                continue
            if USES_SOURCE.search(line):
                continue
            m = FILTER.search(line)
            if not m:
                continue
            t = TAGS_AFTER_S.search(line)
            tags = (t.group(1) if t else line[m.start():]).split('>')[0].split('2>&1')[0].strip()
            out.append((os.path.basename(f), n, tags[:70]))
    return out


def scripts(root):
    return sorted(glob.glob(os.path.join(root, '*.sh')))


def run(root='.', ratchet=None):
    files = scripts(root)
    findings = scan(files)
    for f, n, tags in findings:
        print('LOGCAT TAGS: %s:%d filters on its own tag set (%s) - KP_LOGCAT_TAGS in lib/logcount.inc.sh already '
              'names the tags, so a tag missing here is dropped in silence' % (f, n, tags))
    print('logcat tags: %d script(s) read, %d filtered read(s) not using KP_LOGCAT_TAGS' % (len(files), len(findings)))
    rc = 1 if findings else 0
    if ratchet:
        ceiling = measurement = None
        for line in open(ratchet):
            line = line.strip()
            if line.startswith('ceiling='):
                ceiling = int(line.split('=', 1)[1].split()[0])
            elif line.startswith('measurement='):
                measurement = line.split('=', 1)[1].strip()
        if ceiling is None or not measurement:
            print('LOGCAT TAGS: %s needs ceiling= and measurement=' % ratchet)
            return 1
        print('logcat tags: %d against ceiling %d (measurement: %s)' % (len(findings), ceiling, measurement))
        # A RATCHET PASSES AT ITS CEILING. `rc` above is "are there findings at all", which is right for the bare
        # listing and wrong for a gate: this ratchet sits at its ceiling while sites are still to convert, so it red on
        # every run of every tree, and a gate that is always red is a gate nobody reads. Measured on origin/main
        # 6fe4fbfb on 2026-12-28: 17 against a ceiling of 18, exit 1 for the count and again for the finding.
        rc = 0 if len(findings) == ceiling else 1
        if len(findings) != ceiling:
            print('  RED %d != %d - the ceiling may only fall, and only in the commit that lowers it'
                  % (len(findings), ceiling))
    return rc


def selftest():
    import tempfile
    cases = []
    with tempfile.TemporaryDirectory() as d:
        def w(name, body):
            p = os.path.join(d, name)
            open(p, 'w').write(body)
            return p
        own = w('own.sh', 'adb logcat -d -s KeyPort 2>/dev/null | grep x\n')
        src = w('src.sh', 'adb logcat -d -s "$KP_LOGCAT_TAGS" > "$OUT/l.txt"\n')
        unfiltered = w('all.sh', 'adb logcat -v threadtime > "$OUT/logcat-full.txt" &\n')
        tail = w('tail.sh', 'tail -n +$M "$OUT/logcat-full.txt" | grep KpPerf\n')
        comment = w('note.sh', '# a row that wrote -s KeyPort here\n')
        got = [f for f, _, _ in scan([own, src, unfiltered, tail, comment])]
        cases.append(('a read that writes its own tag set is named', got == ['own.sh']))
        cases.append(('a read through $KP_LOGCAT_TAGS is green because it uses the source', 'src.sh' not in got))
        cases.append(('an unfiltered capture drops nothing', 'all.sh' not in got))
        cases.append(('reading the captured file is not a filter', 'tail.sh' not in got))
        cases.append(('a comment is documentation', got == ['own.sh']))
        c = os.path.join(d, 'ceiling.txt')
        open(c, 'w').write('ceiling=%d\nmeasurement=1 (self-test)\n' % (len(got) + 1))
        import io
        import contextlib
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet reds when the count falls without the ceiling moving', rc == 1))
        # and it must be GREEN at its ceiling, or the gate is red until the item is finished and nobody reads it
        open(c, 'w').write('ceiling=%d\nmeasurement=1 (self-test)\n' % len(got))
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet passes at its ceiling, findings and all', rc == 0))
    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('logcat tags self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    argv = sys.argv[1:]
    if '--self-test' in argv:
        sys.exit(selftest())
    r = None
    if '--ratchet' in argv:
        r = argv[argv.index('--ratchet') + 1]
    sys.exit(run(HERE, r))
