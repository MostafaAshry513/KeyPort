#!/usr/bin/env python3
"""A tap used as a precondition that never looks at the screen afterwards.

WHY THIS EXISTS
    tapt() returns 0 when the node it matched was on screen and the press was sent. It cannot see whether anything
    happened. On 2026-12-27 f16_preview_rows' open_md tapped a node that was there, tapt returned 0, and the screen never
    moved: ed.xml and tree.xml carried the same md5 twenty-five seconds apart, and the row wrote "did not open as a
    markdown buffer" - the product blamed for the tool. Fifteen of seventeen rows in that leg were judged that way.

    lib/screen.inc.sh now carries tapt_effect(), which dumps before, taps, dumps after and compares: 0 changed, 1 did not,
    2 a read failed. This names the call sites that still tap without it.

WHAT IT CANNOT DO, SAID PLAINLY
    It cannot tell a precondition tap from a tap that IS the measurement. gap_rows.sh taps "Wait" to dismiss an ANR, the
    picker's "ALLOW" to grant a folder, and a tree row to open a project; the first two are dismissals whose effect the row
    reads later, the third is a precondition the row depends on. Deciding between them needs the row's intent, which is not
    in the text. So the number is every tapt call site, and it is a ratchet rather than a judgement: a site converted to
    tapt_effect lowers it, and nothing here says the rest are wrong.

THE THREE NUMBERS. A ceiling alone says nothing about how much of it can ever move: some taps are dismissals whose effect
the row reads later, and they will never be converted. So the check prints ceiling, classified (the sites an exception line
claims, with the verdict that reads them) and to convert (ceiling minus classified). The item is done when to convert is
zero, not when the ceiling is - a ceiling of zero is impossible while dismissals exist.

USAGE
    python3 tools/qa/tapt_effect_check.py
    python3 tools/qa/tapt_effect_check.py --ratchet tools/qa/tapt_effect_ceiling.txt
    python3 tools/qa/tapt_effect_check.py --self-test
"""
import glob
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# a tapt call in command position, not a tapt_effect call and not a word in a comment
# AN INDENTED CALL IS STILL A CALL. `^` alone matched only a tapt at column zero, so every call inside a function body -
# the majority in this tree - was invisible: pty_rows.sh:210's dismissal was counted by no rule until this was fixed.
CALL = re.compile(r'(?:^[ \t]*|[;&|({]\s*|\bthen\s+|\bdo\s+|\belse\s+|\|\|\s*|&&\s*)tapt\s')


def scan(files):
    out = []
    for f in files:
        try:
            lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if line.lstrip().startswith('#'):
                continue
            for _ in CALL.finditer(line):
                out.append((os.path.basename(f), n))
    return out


def exceptions(path):
    """<regex> :: <reason> - a site whose tap IS the measured action, and what reads it."""
    out = []
    if not path or not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8', errors='ignore'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        if ' :: ' not in line:
            continue
        pat, why = line.split(' :: ', 1)
        # A SUBSTRING, NOT A REGEX: the site text carries ^ and $ of its own (`tapt anr0 '^Wait$'`), and a pattern language
        # on top of that made one line claim fifty-nine sites. What the file names is the call as it is written.
        out.append((pat.strip(), why.strip()))
    return out


def run(root=HERE, ratchet=None, excfile=None):
    files = sorted(glob.glob(os.path.join(root, '*_rows.sh')))
    findings = scan(files)
    exc = exceptions(excfile or os.path.join(root, 'tapt_effect_exceptions.txt'))
    classified = 0
    if exc:
        for f in files:
            try:
                lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
            except OSError:
                continue
            for line in lines:
                if line.lstrip().startswith('#') or not CALL.search(line):
                    continue
                if any(p in line for p, _ in exc):
                    classified += 1
    per = {}
    for f, _ in findings:
        per[f] = per.get(f, 0) + 1
    for f in sorted(per, key=lambda k: -per[k]):
        print('TAPT EFFECT: %-34s %d tap(s) with no look at the screen afterwards' % (f, per[f]))
    print('tapt effect: %d row script(s) read, %d tapt call site(s), %d script(s) holding them'
          % (len(files), len(findings), len(per)))
    print('tapt effect: ceiling %d . classified %d . to convert %d'
          % (len(findings), classified, len(findings) - classified))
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
            print('TAPT EFFECT: %s needs ceiling= and measurement=' % ratchet)
            return 1
        print('tapt effect: %d against ceiling %d (measurement: %s)' % (len(findings), ceiling, measurement))
        # A RATCHET PASSES AT ITS CEILING. `rc` above is "are there findings at all", which is the right answer for the
        # bare listing and the wrong one for a gate: a ratchet sits at 231 while 230 sites are still to convert, so a gate
        # that reds on any finding is red every run until the item is finished, and a gate that is always red is a gate
        # nobody reads. On 2026-12-28 this shipped red at 231 == 231 and the exit code, not the three numbers, was the
        # thing that said so - so the ratchet owns the exit code.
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
        plain = w('a_rows.sh', 'tapt tree "^x$"\n')
        effect = w('b_rows.sh', 'tapt_effect tree "^x$"\n')
        comment = w('c_rows.sh', '# tapt tree "^x$" is what this replaced\n')
        chained = w('d_rows.sh', 'if true; then tapt a "^y$"; fi\nother || tapt b "^z$"\n')
        notrows = w('e_selftest.sh', 'tapt tree "^x$"\n')
        got = scan([plain, effect, comment, chained, notrows])
        names = [f for f, _ in got]
        cases.append(('a plain tapt call is counted', 'a_rows.sh' in names))
        cases.append(('a tapt_effect call is not', 'b_rows.sh' not in names))
        cases.append(('a comment is documentation', 'c_rows.sh' not in names))
        cases.append(('a call after then, and one after ||, are both counted', names.count('d_rows.sh') == 2))
        import io
        import contextlib
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            run(d)
        # the population is *_rows.sh: e_selftest.sh carries a tapt call and must not be counted in it
        cases.append(('only *_rows.sh is the population', '4 row script(s) read' in buf.getvalue()
                      and 'e_selftest.sh' not in buf.getvalue()))
        c = os.path.join(d, 'ceiling.txt')
        open(c, 'w').write('ceiling=1\nmeasurement=1 (self-test)\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet reds when the count differs from the ceiling', rc == 1))
        # and it must be GREEN at its ceiling, or the gate is red until the item is finished and nobody reads it
        open(c, 'w').write('ceiling=3\nmeasurement=1 (self-test)\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('the ratchet passes at its ceiling, findings and all', rc == 0))
        open(c, 'w').write('ceiling=2\nmeasurement=1 (self-test)\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, c)
        cases.append(('a count over the ceiling still reds', rc == 1))
        # an exception line claims a site, and the three numbers must show it
        ex = os.path.join(d, 'exc.txt')
        open(ex, 'w').write('tapt a "^y$" :: the tap is the measured action; the verdict reads its own dump\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            run(d, None, ex)
        out = buf.getvalue()
        cases.append(('an exception line moves a site from to-convert to classified',
                      'classified 1 . to convert 2' in out))
    # THE FLAG ITSELF IS A GUARD, SO IT IS TESTED LIKE ONE: with no path it must exit 2 and say what it wants, never die
    # inside this file with a traceback. Measured by running the checker the way a reader would.
    rc = subprocess.run([sys.executable, __file__, '--ratchet'], capture_output=True).returncode
    cases.append(('--ratchet with no path exits 2, not a traceback', rc == 2))
    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('tapt effect self-test: %d passed, %d failed' % (len(cases) - bad, bad))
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
    r = ceiling_path(argv, 'tapt effect')
    e = argv[argv.index('--exceptions') + 1] if '--exceptions' in argv else None
    sys.exit(run(HERE, r, e))
