#!/usr/bin/env python3
"""A fixture a row script pushes into /sdcard/Download is still there for the next run to select.

WHY THIS EXISTS
    /sdcard/Download is where the platform folder picker opens, so anything sitting there is a candidate for USE THIS
    FOLDER. Seventeen scripts push fixtures into it. Eight remove what they pushed; the rest leave it, and the next run -
    or the next person - meets a file that a script planted and nothing claims.

    It is not tidiness. A leftover fixture is how a picker returned result=path:primary:Download/kp_saf_split on three
    consecutive attempts while the app opened a project that was not the one the row had made, and how a stale
    logcat-full.txt gets read as a fresh one. The measurement is not "how many files accumulated" - a push overwrites its
    own name, so the count does not grow - it is which names are present between runs that no script removes.

WHAT IT COUNTS
    For every *.sh under tools/qa: each `adb push SRC /sdcard/Download/NAME` where NAME is a literal, and whether the
    same script removes that name - `rm -f/-rf /sdcard/Download/NAME`, or a `rmf NAME...` call, whose arguments count.
    A glob removal (`rm -f /sdcard/Download/0-filler-*.txt`) covers the names it matches. A NAME built from a variable is
    not counted: this cannot know what it will be, and a guess is what the rest of the suite refuses.

USAGE
    python3 tools/qa/download_fixture_check.py
    python3 tools/qa/download_fixture_check.py --ratchet tools/qa/download_fixture_ceiling.txt
    python3 tools/qa/download_fixture_check.py --self-test
"""
import fnmatch
import glob
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PUSH = re.compile(r'(?:adb|\$ADB|\$\{ADB\})\s+push\s+\S+\s+"?/sdcard/Download/([^"\s]+)"?')
RM = re.compile(r'rm\s+-[rf]+\s+"?/sdcard/Download/([^"\s]+)"?')
RMF = re.compile(r'\brmf\s+([^;\n]+)')


def names(script_text):
    pushed, removed = [], []
    for name in PUSH.findall(script_text):
        if '$' in name:
            continue                      # a name built at run time is not a name this can judge
        pushed.append(name)
    removed += RM.findall(script_text)
    for args in RMF.findall(script_text):
        for a in args.split():
            a = a.strip('"\'')
            if a and '$' not in a:
                removed.append(a)
    return pushed, removed


def scan(files):
    out = []
    for f in files:
        try:
            text = open(f, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        pushed, removed = names(text)
        for name in sorted(set(pushed)):
            if any(name == r or fnmatch.fnmatch(name, r) for r in removed):
                continue
            out.append((os.path.basename(f), name))
    return out


def run(root=HERE, ratchet=None):
    files = sorted(glob.glob(os.path.join(root, '*.sh')))
    findings = scan(files)
    for f, name in findings:
        print('DOWNLOAD FIXTURE: %s pushes %s into /sdcard/Download and never removes it - the picker opens there, so the '
              'next run meets a file nothing claims' % (f, name))
    print('download fixture: %d script(s) read, %d pushed name(s) left behind' % (len(files), len(findings)))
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
            print('DOWNLOAD FIXTURE: %s needs ceiling= and measurement=' % ratchet)
            return 1
        print('download fixture: %d against ceiling %d (measurement: %s)' % (len(findings), ceiling, measurement))
        # A RATCHET PASSES AT ITS CEILING. `rc` above is "are there findings at all", which is right for the bare
        # listing and wrong for a gate: this ratchet sits at 11 while eleven sites are still to convert, so it red on
        # every run of every tree, and a gate that is always red is a gate nobody reads. Measured on origin/main
        # 6fe4fbfb on 2026-12-28: `11 against ceiling 11`, exit 1. The ratchet owns the exit code.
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
        left = w('left.sh', 'adb push /tmp/x.txt /sdcard/Download/x.txt\n')
        clean = w('clean.sh', 'adb push /tmp/y.txt /sdcard/Download/y.txt\nadb shell rm -f /sdcard/Download/y.txt\n')
        globbed = w('glob.sh', 'adb push /tmp/f1.txt /sdcard/Download/f1.txt\nadb shell rm -f "/sdcard/Download/f*.txt"\n')
        var = w('var.sh', 'adb push /tmp/z.txt "/sdcard/Download/$NAME"\n')
        rmf = w('rmf.sh', 'adb push /tmp/q.txt /sdcard/Download/q.txt\nrmf q.txt\n')
        got = scan([left, clean, globbed, var, rmf])
        cases.append(('a fixture left in Download is named', ('left.sh', 'x.txt') in got))
        cases.append(('a fixture the script removes is not', not any(f == 'clean.sh' for f, _ in got)))
        cases.append(('a glob removal covers the name it matches', not any(f == 'glob.sh' for f, _ in got)))
        cases.append(('a name built at run time is not judged', not any(f == 'var.sh' for f, _ in got)))
        cases.append(('an rmf argument counts as a removal', not any(f == 'rmf.sh' for f, _ in got)))
        import io
        import contextlib
        c = os.path.join(d, 'ceiling.txt')
        open(c, 'w').write('ceiling=0\nmeasurement=1 (self-test)\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet reds when the count rises above the ceiling', rc == 1))
        # and it must be GREEN at its ceiling, or the gate is red until the item is finished and nobody reads it
        open(c, 'w').write('ceiling=%d\nmeasurement=1 (self-test)\n' % len(got))
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet passes at its ceiling, findings and all', rc == 0))
        open(c, 'w').write('ceiling=%d\nmeasurement=1 (self-test)\n' % (len(got) - 1))
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('a count over the ceiling still reds', rc == 1))
    # THE FLAG ITSELF IS A GUARD, SO IT IS TESTED LIKE ONE: with no path it must exit 2 and say what it wants, never die
    # inside this file with a traceback. Measured by running the checker the way a reader would.
    rc = subprocess.run([sys.executable, __file__, '--ratchet'], capture_output=True).returncode
    cases.append(('--ratchet with no path exits 2, not a traceback', rc == 2))
    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('download fixture self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


def ceiling_path(argv, name, flag='--ratchet'):
    """The ceiling file the flag names, or exit 2 with a sentence a reader can act on.

    A GATE THAT DIES WITH A TRACEBACK IS A GATE THE READER CANNOT ACT ON. `--ratchet` with nothing after it raised
    IndexError at the argv line, and `--ratchet 5` raised FileNotFoundError from open(): both name a line inside this
    checker and neither says that the flag wants a path. The device box hit exactly that and had to read the source to
    find out. So the argument is checked where it is read, and the sentence names the file the check ships with.
    """
    if flag not in argv:
        return None
    i = argv.index(flag)
    if i + 1 >= len(argv) or argv[i + 1].startswith('-'):
        sys.stderr.write('%s: %s needs the path to a ceiling file, not a bare flag (this check ships with %s)\n'
                         % (name, flag, 'tools/qa/' + name.replace(' ', '_') + '_ceiling.txt'))
        sys.exit(2)
    path = argv[i + 1]
    if not os.path.exists(path):
        sys.stderr.write('%s: %s names %s, which does not exist - it wants the path to a ceiling file, not a number\n'
                         % (name, flag, path))
        sys.exit(2)
    return path


if __name__ == '__main__':
    argv = sys.argv[1:]
    if '--self-test' in argv:
        sys.exit(selftest())
    r = ceiling_path(argv, 'download fixture')
    sys.exit(run(HERE, r))
