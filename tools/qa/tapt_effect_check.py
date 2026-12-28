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
    A TAP WHOSE RC IS CONSUMED IS NOT A BLIND PRESS, AND THAT IS A DECISION, NOT AN OVERSIGHT. The call reader below
    matches `tapt` in command position - start of line, or after ; | ( { && || then do else. `if tapt ...` and
    `elif tapt ...` are therefore not counted: the row branches on whether the node was found, so the press is not
    made blind. Anyone reading that regex sees a pattern, not a rule; the rule is this paragraph.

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


# THE SECOND MEASUREMENT, BESIDE THE FIRST AND NOT INSTEAD OF IT. The finding says "no look at the screen afterwards" while
# the reader only sees the call form: a `tapt` followed on the next line by `WB1=$(wnodes wr-b1)` is reported as blind and it
# is not. But "a read within five lines" is a proxy for "this row saw the effect", and those are not the same claim - the row
# may have read something that happened for another reason. So both numbers print, the ceiling stays on the call-shape one,
# and neither replaces the other until the definition is decided (todo-01MAXKS4C09BDSHJMK49M6MH6M).
#
# WHAT COUNTS AS A READ: a command that reads the screen - a dump, a texts, a node list, the top activity - in command
# position. A `sleep` is a wait, not a look: a lookahead a sleep satisfies is a lookahead that closes the gate instead of
# measuring it, and there is a case for that in the self-test.
READ = re.compile(r'(?:^|[;&|({]|\$\()\s*(dump|dump_to|texts|wnodes|topact|dcnt|shot|screencap|text_attrs_read|picker_labels|saf_row_tap)\s')
WINDOWS = (5, 2)


def reads_within(lines, n, end, window):
    """The first line number at or after `end` on line n, within `window` lines, that reads the screen; None otherwise."""
    for k in range(n - 1, min(n - 1 + window, len(lines))):
        text = lines[k][end:] if k == n - 1 else lines[k]
        if text.lstrip().startswith('#'):
            continue
        if READ.search(text):
            return k + 1
    return None


def scan_window(files, window):
    """The same population as scan(), read through the screen instead of the call form."""
    out = []
    for f in files:
        try:
            lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if line.lstrip().startswith('#'):
                continue
            masked = mask(line)
            for m in CALL.finditer(masked):
                if reads_within(lines, n, m.end(), window) is None:
                    out.append((os.path.basename(f), n))
    return out


# A CALL INSIDE A QUOTED STRING IS NOT A CALL. r11a_newfile_rows.sh writes a row's evidence as a message that contains
# "; tapt found and tapped a node", and this reader counted it as a press - two sites in the population that are prose. The
# masking is on double quotes only: the tap patterns in this tree are single-quoted, so a `tapt wr-b0 "Don't show this
# again"` keeps its call word and loses only the pattern text.
DQ = re.compile(r'"(?:[^"\\]|\\.)*"')


def mask(line):
    return DQ.sub('""', line)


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
            for _ in CALL.finditer(mask(line)):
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


# WHAT A BLIND PRESS IS PRESSING. The ratchet counts sites; it does not say whether the press lands inside the app or on a
# dialog the system or the app put over it, and those are different jobs: a system dialog is dismissal-shaped - one library
# call with a read-back replaces a press copied into many scripts - while an in-app press needs the row to say what should
# change on screen, per site. The rule is the pattern the call carries, because that is the only thing at the call site
# that names what is being pressed; a site whose pattern names neither is counted as in-app, which is the conservative side
# (an in-app press needs a per-site answer, so nothing is excused by this split).
SPLIT = (
    ('saf-picker',    re.compile(r'USE THIS FOLDER|Use this folder')),
    ('saf-allow',     re.compile(r'^\^?ALLOW|^\^?Allow|ALLOW\$|Allow\$')),
    ('app-prompt',    re.compile(r'Allow all files access|NOT NOW|Not now|Don.t show this again|Dismiss')),
    ('system-dialog', re.compile(r'^\^?(OK|Wait|Deny|DENY|Continue)\$?|^\^?OK\$')),
)


def _pattern_of(line, end):
    """The pattern argument of the tapt call that ends at `end` on this line, or '' when it carries none.

    ONE LINE CAN CARRY MORE THAN ONE CALL - `tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'` is one line and two
    presses - and the ratchet counts the calls, not the lines. Counting lines here made the buckets add up to 131 of a
    population of 230, which is the kind of number that reads as a split and is really a coverage gap.
    """
    rest = line[end:]
    m = re.match(r'\s*(\S+)\s+(.+)$', rest)
    return m.group(2).strip() if m else ''


def split(root=HERE):
    files = sorted(glob.glob(os.path.join(root, '*_rows.sh')))
    buckets = {}
    for f in files:
        try:
            lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if line.lstrip().startswith('#') or not CALL.search(line):
                continue
            ends = [x.start() for x in CALL.finditer(mask(line))]
            for m in CALL.finditer(mask(line)):
                nxt = next((e for e in ends if e > m.end()), len(line))
                pat = _pattern_of(line[:nxt], m.end())
                which = 'in-app'
                for name, rx in SPLIT:
                    if rx.search(pat):
                        which = name
                        break
                buckets.setdefault(which, []).append((os.path.basename(f), n))
    return buckets


def run(root=HERE, ratchet=None, excfile=None):
    files = sorted(glob.glob(os.path.join(root, '*_rows.sh')))
    findings = scan(files)
    exc = exceptions(excfile or os.path.join(root, 'tapt_effect_exceptions.txt'))
    classified = 0
    matched = set()
    if exc:
        for f in files:
            try:
                lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
            except OSError:
                continue
            for line in lines:
                if line.lstrip().startswith('#') or not CALL.search(line):
                    continue
                hits = [p for p, _ in exc if p in line]
                if hits:
                    # COUNT SITES, NOT LINES. scan() counts every call on a line, so a line holding two taps is two
                    # findings; counting one classified for it left `to convert` stuck at 2 for two lines that were
                    # already claimed (md_link:245 and restore_enc:591). The two numbers are subtracted from each other,
                    # so they have to be counted by one rule.
                    classified += len(list(CALL.finditer(mask(line))))
                    matched.update(hits)
    # AN EXCEPTION LINE THAT MATCHES NOTHING IS A CLAIM THAT IS NOT TRUE. This file is a ledger of decisions, and the one
    # thing a ledger may not hold is a line whose subject is not in the tree: it reads as "classified" to every person who
    # opens it while the counter never counts it, so the claim and the fact are never connected. The check is the count,
    # and it does not ask the matcher to understand more - only to say when it found nothing.
    dead = [(p, why) for p, why in exc if p not in matched]
    per = {}
    for f, _ in findings:
        per[f] = per.get(f, 0) + 1
    for f in sorted(per, key=lambda k: -per[k]):
        print('TAPT EFFECT: %-34s %d tap(s) with no look at the screen afterwards' % (f, per[f]))
    print('tapt effect: %d row script(s) read, %d tapt call site(s), %d script(s) holding them'
          % (len(files), len(findings), len(per)))
    print('tapt effect: ceiling %d . classified %d . to convert %d'
          % (len(findings), classified, len(findings) - classified))
    if dead:
        print('TAPT EFFECT: %d exception line(s) match no site - the ledger claims a site this tree does not have:'
              % len(dead))
        for p, _ in dead:
            print('  DEAD %s' % p)
    # THE TWO READINGS, NAMED, WITH THE CEILING STILL ON THE FIRST. A reader who compares them is comparing two claims about
    # the same tree, not two versions of one number.
    print('tapt effect: call-shape %d . %s . ceiling %d'
          % (len(findings), ' . '.join('read-window-%d %d' % (w, len(scan_window(files, w))) for w in WINDOWS),
             len(findings)))
    if '--split' in sys.argv:
        # THE THREE NUMBERS ABOVE ARE ONE RULE; THIS IS ANOTHER, AND IT SAYS SO. The buckets are the pattern each call
        # carries, not a judgement about the screen, so the counts are of what the call site names.
        b = split(root)
        print('tapt split: ' + ' . '.join('%s %d' % (k, len(b.get(k, []))) for k, _ in
                                          (('saf-picker', 0), ('saf-allow', 0), ('app-prompt', 0),
                                           ('system-dialog', 0), ('in-app', 0))))
        for k in ('saf-picker', 'saf-allow', 'app-prompt', 'system-dialog'):
            for f, n in sorted(b.get(k, []))[:40]:
                print('  %-13s %s:%d' % (k, f, n))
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
    if dead:                             # a dead line is not a ratchet question: it is a claim with nothing under it
        rc = 1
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
        # THE TWO READINGS, AND THE ONE THAT MUST NOT MOVE THEM. A sleep after a press is a wait, not a look: a lookahead a
        # sleep satisfies closes the gate rather than measuring it, so `tapt` then `sleep 2` has to stay blind in both
        # windows. A real read on the next line is not blind, and a read four lines later is blind at 2 and not at 5 - which
        # is the whole difference between the two numbers a reader is being asked to compare.
        w = tempfile.mkdtemp()
        open(os.path.join(w, 's_rows.sh'), 'w').write('tapt a "^x$"; sleep 2\n')
        open(os.path.join(w, 'r_rows.sh'), 'w').write('tapt b "^y$"\ndump after >/dev/null 2>&1\n')
        open(os.path.join(w, 'f_rows.sh'), 'w').write('tapt c "^z$"\nsleep 1\nsleep 1\ndump late >/dev/null 2>&1\n')
        wf = sorted(glob.glob(os.path.join(w, '*_rows.sh')))
        for win in WINDOWS:
            got = [os.path.basename(f) for f, _ in scan_window(wf, win)]
            cases.append(('a sleep after a press is not a look (window %d)' % win,
                          's_rows.sh' in got and 'r_rows.sh' not in got))
        cases.append(('a read four lines later is blind at two and not at five',
                      (True, False) == ('f_rows.sh' in [os.path.basename(f) for f, _ in scan_window(wf, 2)],
                                        'f_rows.sh' in [os.path.basename(f) for f, _ in scan_window(wf, 5)])))
        # THE SPLIT COUNTS CALLS, NOT LINES, AND EACH CALL'S OWN PATTERN. Two presses on one line are two sites, and the
        # pattern of the first is not the rest of the line: reading it that way put 74 saf-picker presses in a tree that
        # carries 33, because every call chained after a USE THIS FOLDER on the same line inherited its name.
        # IN ITS OWN DIRECTORY: the cases around this one count the sites in `d`, and a fixture added there changes their
        # numbers - a test that breaks its neighbours is a test that reports on the wrong subject.
        d2 = tempfile.mkdtemp()
        open(os.path.join(d2, 'f_rows.sh'), 'w').write(
            "tapt a '^Documents$'; sleep 2; tapt b 'USE THIS FOLDER'; sleep 1; tapt c '^ALLOW$'\n"
            "tapt d '^Editor$'\n")
        b = split(d2)
        cases.append(('the split counts calls, and each one by its own pattern',
                      (1, 1, 2) == (len(b.get('saf-picker', [])), len(b.get('saf-allow', [])),
                                    len(b.get('in-app', [])))))
        cases.append(('and the buckets add up to the population the ratchet counts',
                      len(scan(sorted(glob.glob(os.path.join(d2, '*_rows.sh'))))) == sum(len(v) for v in b.values())))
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
        # AN EXCEPTION LINE THAT MATCHES NOTHING MUST BE LOUD. The ledger reads as a decision to every person who opens it,
        # so a line whose subject is not in the tree is a claim with nothing under it - and the count is the only thing
        # that can say so. Passing case: the line above matched. Refusing case: one that names no site.
        open(ex, 'w').write('tapt a "^y$" :: matched\ntapt zz_no_such_site :: a claim with nothing under it\n')
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = run(d, None, ex)
        out = buf.getvalue()
        cases.append(('an exception line that matches no site reds, and is named',
                      rc == 1 and 'DEAD tapt zz_no_such_site' in out))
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
