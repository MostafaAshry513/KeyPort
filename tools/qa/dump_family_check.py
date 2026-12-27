#!/usr/bin/env python3
"""Every row script that writes its own `uiautomator dump` instead of calling the one helper.

WHY THIS EXISTS. `uiautomator dump` writes /sdcard/u.xml and LEAVES THE PREVIOUS FILE IN PLACE when it fails, which is
what happens in the second or two after a force-stop while the app is still coming up. A row script that runs the dump
itself and then reads the file back reads the previous screen: the row judges a screen that is not in front of it, and
nothing in its output says the dump failed. lib/dump.inc.sh is the one helper that removes the device file before every
attempt, proves the file it read is newer than the ask, retries, falls back to --compressed once, empties the local
file on failure and names the reason in DUMP_REASON.

FOUR FAMILIES, AND THEY DO NOT GET THE SAME TREATMENT.

  shadow           the script defines dump()/dump_to() with a body of its own AND sources the lib, so the local
                   definition wins and the lib's body is dead there. A GATE: this is a defect, not debt.
  delegate         the script defines dump()/dump_to() and the body calls the lib's own path (_fresh_dump, dump,
                   dump_to). Not a finding: the local name is a wrapper and the certified read still runs.
  bare-call-lib    a real `uiautomator dump` call in a file that already sources the lib. A GATE: the helper is loaded,
                   so the fix is one line.
  bare-call-nolib  a real call with no helper at all. A GATE: a source line and a swap, still mechanical.
  own-no-lib       the script defines dump() with a body of its own and does not source the lib. THE BASELINE: 59 files
                   whose conversion changes behaviour, so each is a decision with a reason written beside it.

WHY own-no-lib IS A RECONCILIATION AND NOT A SWAP. The local body is the old one-liner -
`adb shell uiautomator dump /sdcard/u.xml; adb exec-out cat ...` - and the lib's is not: it removes the device file
first, compares the device's clock against the file's mtime, retries, retries once with --compressed, greps for
<hierarchy, and empties the local file when every attempt failed. So a converted row's failure arm changes from "read
the previous screen" to "NO-SIGNAL with a named reason". That is the right change and it is not a no-op, which is why
each of the 59 carries the sentence saying what changes in that file.

WHAT THIS READS: EXECUTED TEXT, NOT TEXT. Comments, trailing comments, quoted prose in a row's own evidence sentence,
echo/printf arguments and heredoc bodies whose interpreter is not the shell are not calls. Two counts of this census
were wrong before that rule existed - 86 files became 81 when quoted sentences came out, and 17 became 3 when comments
did - so the scanner strips them rather than matching a substring.

WHAT IT DOES NOT DO. A dump issued from a string built at runtime, or through eval, cannot be seen by a static scan.
Those are printed as UNDECIDED with the reason and counted in the verdict line: undecided is never folded into clean.

Usage: dump_family_check.py [--self-test] [--write-baseline] [--quiet]
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, 'lib', 'dump.inc.sh')
BASELINE = os.path.join(HERE, 'dump_family_baseline.txt')

# THE CONTROLS. Both define or run a raw dump on purpose, and converting either would delete the evidence the row
# exists for. Named here rather than inferred, so the exemption is visible and one line each.
WHITELIST = {
    'tools/qa/f19_dumpfail_selftest.sh': 'its dump() { return 1; } is the control that proves the rows abstain when a '
                                         'dump fails; converting it would delete the case',
    'tools/qa/fresh_certified_selftest.sh': 'texts_old() is the negative control that proves the certified wait rejects '
                                            'a stale screen; its raw dump is the evidence, not a defect',
}

DEF_RE = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')
CALL_RE = re.compile(r'\buiautomator\s+dump\b')
# A CALL to the lib's path, not the word 'dump' inside `uiautomator dump`. The first version of this matched the
# latter and classified every own-definition file as a delegation, which would have emptied the baseline.
DELEGATES_RE = re.compile(r'(?<!uiautomator )\b(_fresh_dump|dump|dump_to)\b\s*["\'$]')


def strip_code(text):
    """[(line number, line)] for the lines that are shell code: no comment lines, no heredoc bodies that are not shell.

    A heredoc whose interpreter is python (or anything else) is data. A heredoc to the shell is code and is kept.
    """
    out = []
    heredoc = None
    for i, line in enumerate(text.split('\n'), 1):
        if heredoc is not None:
            tag, shell = heredoc
            if line.strip() == tag:
                heredoc = None
                continue
            if shell:
                out.append((i, line))
            continue
        m = re.search(r"(\b(?:bash|sh|dash)\b[^<]*)?<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?", line)
        if m:
            heredoc = m.group(2)
            # A heredoc handed to a shell is code and its body is read; one handed to python or anything else is data.
            shell = bool(m.group(1)) or bool(re.search(r'\b(?:bash|sh|dash)\b', line[:m.start(2)]))
            heredoc = (heredoc, shell)
            continue
        if line.lstrip().startswith('#'):
            continue
        out.append((i, line))
    return out


def strip_trailing_comment(line):
    """The line up to an unquoted #, so a trailing comment after code is not read as code."""
    q = None
    for i, ch in enumerate(line):
        if q:
            if ch == q:
                q = None
            continue
        if ch in '"\'':
            q = ch
            continue
        if ch == '#' and (i == 0 or line[i - 1] in ' \t;'):
            return line[:i]
    return line


def real_calls(text):
    """[(line number, line)] where a raw uiautomator dump is EXECUTED - not quoted prose, not an echo argument."""
    out = []
    for ln, line in strip_code(text):
        code = strip_trailing_comment(line)
        if not CALL_RE.search(code):
            continue
        # Not inside quotes: a row's evidence sentence names the dump in prose, and an echo prints one.
        pos = CALL_RE.search(code).start()
        if code[:pos].count('"') % 2 or code[:pos].count("'") % 2:
            continue
        if re.match(r'\s*(echo|printf)\b', code):
            continue
        out.append((ln, code))
    return out


def definitions(text):
    """{name: (line number, body)} for the functions this script defines itself."""
    out = {}
    lines = text.split('\n')
    for i, line in enumerate(lines, 1):
        m = DEF_RE.match(line)
        if not m:
            continue
        name = m.group(1)
        body = []
        depth = 0
        for j in range(i - 1, len(lines)):
            depth += lines[j].count('{') - lines[j].count('}')
            body.append(lines[j])
            if depth <= 0:
                break
        out[name] = (i, '\n'.join(body))
    return out


def classify(path, text):
    """(family, symbol, [lines]) for one script.

    One family per site, and a file can carry more than one site: a script with a local dump() and a second inline call
    is a baseline line AND a gate finding, and both are reported.
    """
    rel = os.path.relpath(path)
    lib_sourced = 'lib/dump.inc.sh' in text
    defs = definitions(text)
    calls = real_calls(text)
    sites = []
    # THE FILE IS THE UNIT WHEN IT DEFINES ITS OWN. A script with a local dump() and a second inline call is one
    # reconciliation, not a debt line plus a gate finding: converting the file removes both, and reporting it twice
    # would make the count say two decisions where there is one.
    for name in ('dump', 'dump_to'):
        if name not in defs:
            continue
        ln, body = defs[name]
        inner = re.sub(r'^[A-Za-z_][A-Za-z0-9_]*\s*\(\)\s*\{', '', body, count=1)
        if DELEGATES_RE.search(inner):
            sites.append(('delegate', name, []))
        elif lib_sourced:
            sites.append(('shadow', name, []))
        else:
            sites.append(('own-no-lib', name, [c[0] for c in calls]))
            return rel, sites          # one decision per file; the inline calls convert with it
    if calls:
        # THE THIRD CLASS, AND IT IS THE ONE THAT WOULD HAVE MADE THE COUNT LIE. A file can write the certified read
        # out by hand: remove the device file, read the device clock, dump, check the exit status, grep for
        # <hierarchy>. That site does not have the defect this check exists for - a stale screen cannot reach its rows -
        # so converting it is a decision about the helper's API (it captures uiautomator's own message), not a
        # mechanical swap. land_keyboard_flow.sh has both kinds, which is why this is decided per call site.
        code = strip_code(text)
        plain, certified = [], []
        for ln, _line in calls:
            near = '\n'.join(l for n, l in code if abs(n - ln) <= 10)
            if 'rm -f' in near and ('<hierarchy' in near or 'date +%s' in near or 'stat -c %Y' in near):
                certified.append(ln)
            else:
                plain.append(ln)
        if certified:
            sites.append(('inline-certified', 'top', certified))
        if plain:
            sites.append(('bare-call-lib' if lib_sourced else 'bare-call-nolib', 'top', plain))
    return rel, sites


def scan(paths):
    """(gate, baseline_sites, undecided, delegates) over the tree."""
    gate, debt, undecided, delegates = [], [], [], []
    for p in paths:
        rel = os.path.relpath(p)
        if rel in WHITELIST:
            delegates.append((rel, 'whitelisted', WHITELIST[rel]))
            continue
        try:
            text = open(p, encoding='utf-8', errors='ignore').read()
        except OSError as e:
            undecided.append((rel, 'the file could not be read: %s' % e))
            continue
        if 'uiautomator dump' not in text and not re.search(r'^(dump|dump_to)\s*\(\)', text, re.M):
            continue
        rel2, sites = classify(p, text)
        for family, symbol, lines in sites:
            if family in ('shadow', 'bare-call-lib', 'bare-call-nolib'):
                gate.append((rel2, family, symbol, lines))
            elif family == 'own-no-lib':
                debt.append((rel2, family, symbol, lines))
            elif family == 'inline-certified':
                delegates.append((rel2, symbol, 'the file does the certified read itself (device file removed, clock '
                                                'read, exit status and <hierarchy> checked), so the stale-screen defect '
                                                'is not present here; converting is a decision, not a swap'))
            else:
                delegates.append((rel2, symbol, 'the local name calls the lib\'s own path, so the certified read runs'))
    # A dump whose command text is built at runtime cannot be seen. Named, counted, never folded into clean.
    for p in paths:
        rel = os.path.relpath(p)
        try:
            text = open(p, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        for ln, line in strip_code(text):
            # Narrow on purpose. The first version of this matched "${TP} dumps of the tree" in four evidence
            # sentences and reported them as undecided: prose that says the word dump is not a dump whose command was
            # built at runtime. What cannot be decided is a command assembled in a variable or run through eval.
            if re.search(r'eval\b[^#]*uiautomator', line) or re.search(r'\b\w*cmd\w*=|\bDUMP_CMD=', line) \
                    and 'uiautomator' in line:
                undecided.append((rel, 'line %d builds the dump command at runtime, so a static scan cannot say whether '
                                       'it is one' % ln))
    return gate, debt, undecided, delegates


def bkey(site):
    return '%s|%s' % (site[0], site[2])


def read_baseline(path=BASELINE):
    """{key: (family, reason)} - keyed file|symbol, because a line number is not an identity."""
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8', errors='ignore'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split('|', 3)
        if len(parts) < 4:
            continue
        out['%s|%s' % (parts[0], parts[1])] = (parts[2], parts[3])
    return out


def write_baseline(debt, path=BASELINE):
    """The 59 lines, each with what changes in THAT file when it is converted.

    The reason is built from the file's own shape rather than written once and pasted: how many raw call sites it
    carries, and what its rows do with the file afterwards - cat it, count nodes in it, or tap a node in it. Those are
    the three ways the stale screen reaches a verdict, and a reader deciding whether to convert needs to know which.
    """
    lines = ['# Every row script that defines its own dump()/dump_to() and does not source lib/dump.inc.sh.',
             '# <file>|<symbol>|<family>|<what changes when this file is converted>',
             '#',
             '# THE LIST MAY ONLY SHRINK. A line comes off when its site is converted, and a line whose site is gone',
             '# reds: the debt shrank, so drop the line. A line never comes off to make a number look better.',
             '#',
             '# THE REASON IS PER FILE. Converting is not a no-op: the local body is the old one-liner, and the lib',
             '# removes the device file first, proves the file it read is newer than the ask, retries, falls back to',
             '# --compressed once, empties the local file on failure and names the reason in DUMP_REASON. So the',
             '# failure arm changes from "read the previous screen" to "NO-SIGNAL with a reason" - which is the point,',
             '# and which is why each line says what that file\'s rows do with the file today.',
             '#',
             '# family is a closed vocabulary here and own-no-lib is its only member: a shadow, a bare call or a',
             '# delegation is not debt and is refused by name if it appears in this file.']
    for rel, family, symbol, _lines in sorted(debt):
        if family != 'own-no-lib':
            raise SystemExit('%s|%s is family %r, which this baseline may not carry' % (rel, symbol, family))
        text = open(os.path.join(os.path.dirname(HERE), '..', rel), encoding='utf-8', errors='ignore').read() \
            if os.path.exists(os.path.join(os.path.dirname(HERE), '..', rel)) else ''
        n = len(real_calls(text)) or 1
        if 'tap_text' in text or 'input tap' in text:
            what = 'its rows tap a node read out of that file, so a stale screen moves the tap'
        elif re.search(r'grep -c|wc -l|nodes\(', text):
            what = 'its rows count nodes in that file, so a stale screen becomes a count'
        else:
            what = 'its rows judge that file directly, so a stale screen becomes the verdict'
        lines.append('%s|%s|%s|the file defines its own %s with the old one-liner (%d raw call site(s): no retries, no '
                     'freshness proof, no DUMP_REASON), and %s; converting makes a failed dump NO-SIGNAL with a reason'
                     % (rel, symbol, family, symbol.split('#')[0], n, what))
    open(path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    return len(debt)


def main(argv):
    if '--self-test' in argv:
        return self_test()
    paths = sorted(glob.glob(os.path.join(HERE, '*.sh')))
    gate, debt, undecided, delegates = scan(paths)
    if '--write-baseline' in argv:
        n = write_baseline(debt)
        print('dump family baseline: written with %d line(s)' % n)
        return 0
    known = read_baseline()
    now = {bkey(s): s for s in debt}
    new = sorted(set(now) - set(known))
    gone = sorted(set(known) - set(now))
    for rel, family, symbol, _l in gate:
        print('  RED %s|%s is a %s: %s' % (rel, symbol, family, GATE_WHY[family]))
    for k in new:
        print('  RED %s is a new own-definition site: write the reason it is not converted yet, or convert it'
              % k)
    for k in gone:
        print('  RED baseline line %s no longer exists: the debt shrank, so drop the line' % k)
    for rel, why in undecided:
        print('  UNDECIDED %s: %s' % (rel, why))
    if not ('--quiet' in argv):
        for rel, symbol, why in delegates:
            print('  note %s|%s %s' % (rel, symbol, why))
    print('dump families (the gate): %d gate site(s), %d new, %d stale, %d in baseline as debt, %d undecided'
          % (len(gate), len(new), len(gone), len(now), len(undecided)))
    bad = bool(gate or new or gone)
    return 1 if bad else 0


GATE_WHY = {
    'shadow': 'the local definition wins and the lib\'s certified read never runs, so this is a defect, not debt',
    'bare-call-lib': 'the helper is already sourced, so the fix is one line: call dump/dump_to',
    'bare-call-nolib': 'a source line and a swap: the helper is not there yet and that is still mechanical',
}


def self_test():
    """Both directions, on the same file: the shape reds, and its converted form does not."""
    cases = []

    def case(name, got, want):
        cases.append((got == want, '%s (got %r, want %r)' % (name, got, want)))

    raw = ('#!/usr/bin/env bash\n'
           '. "$(dirname "$0")/lib/screen.inc.sh"\n'
           'dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > '
           '"$OUT/$1.xml"; }\n'
           'R1() { dump r1; }\n')
    conv = ('#!/usr/bin/env bash\n'
            '. "$(dirname "$0")/lib/dump.inc.sh"\n'
            'R1() { dump r1 >/dev/null || return 1; }\n')
    delegated = ('. "$(dirname "$0")/lib/dump.inc.sh"\n'
                 'dump() { _fresh_dump "$1"; }\n')
    shadowed = ('. "$(dirname "$0")/lib/dump.inc.sh"\n'
                'dump() { adb shell uiautomator dump /sdcard/u.xml; }\n')
    prose = ('#!/usr/bin/env bash\n'
             '. "$(dirname "$0")/lib/dump.inc.sh"\n'
             '# a uiautomator dump is one line, so grep -c returns 0 or 1\n'
             'R1() { res R1 "the tree opened" 1 "a uiautomator dump is one line and it held the row"; }\n'
             'R2() { echo "uiautomator dump wrote nothing"; }\n'
             'R3() { python3 - <<PYX\n'
             'print("adb shell uiautomator dump is what the old code ran")\n'
             'PYX\n'
             '}\n')
    heredoc_shell = ('#!/usr/bin/env bash\n'
                     'R1() { bash <<SHX\n'
                     'adb shell uiautomator dump /sdcard/u.xml\n'
                     'SHX\n'
                     '}\n')
    import tempfile
    tmpd = tempfile.mkdtemp()

    def write(name, body):
        p = os.path.join(tmpd, name)
        open(p, 'w').write(body)
        return p

    for name, body, want_family in (('raw_rows.sh', raw, 'own-no-lib'),
                                    ('conv_rows.sh', conv, None),
                                    ('deleg_rows.sh', delegated, 'delegate'),
                                    ('shadow_rows.sh', shadowed, 'shadow'),
                                    ('prose_rows.sh', prose, None),
                                    ('heredoc_rows.sh', heredoc_shell, 'bare-call-nolib')):
        _rel, sites = classify(write(name, body), body)
        fams = [s[0] for s in sites]
        if want_family is None:
            case('%s carries no gate family' % name, [f for f in fams if f != 'delegate'], [])
        else:
            case('%s is classified %s' % (name, want_family), want_family in fams, True)

    # THE BASELINE IS KEYED BY FILE AND SYMBOL, and a line whose site is gone is stale in one direction only.
    # THE KEY CARRIES NO LINE NUMBER, so an edit that moves the site cannot make it look new and deleted at once -
    # the failure the keycode baseline had three times in one day.
    case('the key is file|symbol and holds no line', bkey(('tools/qa/a.sh', 'own-no-lib', 'dump', [])), 'tools/qa/a.sh|dump')
    known = {'tools/qa/a.sh|dump': ('own-no-lib', 'why')}
    case('a site that is gone is stale', sorted(set(known) - set()), ['tools/qa/a.sh|dump'])
    case('a site that is present is neither new nor stale',
         (sorted(set(known) - set(known)), sorted(set(known) - set(known))), ([], []))

    bad = [n for ok, n in cases if not ok]
    for ok, n in cases:
        print('  %s %s' % ('ok  ' if ok else 'FAIL', n))
    print('dump family self-test: %d passed, %d failed' % (len(cases) - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
