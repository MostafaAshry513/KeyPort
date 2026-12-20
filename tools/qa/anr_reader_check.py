#!/usr/bin/env python3
"""One crashed(), and it is in lib/anr.inc.sh.

WHY THIS EXISTS
  Every row script carried its own copy of crashed(), in seven slightly different shapes. Three of them also looked for a
  native crash, four did not; one read a file named for its phase; one windowed on its own marker; and the rest greped the
  whole accumulated log with no window at all. That is how run 48225957126 lost six good readings: one ANR at 04:59:53
  failed every row after it, including rows whose own evidence read "no crash, no new ANR".

  The reader now lives in lib/anr.inc.sh, which every row script already sources, and it reads ROWLOG - the cursor the
  emitter closes after each row. A copy in a script does not merely drift: it shadows the shared one, silently, because
  the later definition wins.

WHAT IT CHECKS, AND WHAT IT DOES NOT YET
  Every file under tools/qa that defines crashed() must be lib/anr.inc.sh. A *_selftest.sh may stub it - a fixture that
  needs the app alive has to answer the question itself, and those files never run against a device.

  The gate members and the runner lost their copies in kp-170. Forty-one other scripts still carry one; they are listed
  in anr_reader_baseline.txt and each line is named debt, not a silence. The check reds in BOTH directions: a copy in a
  file that is not on the list, and a listed file that no longer carries one, so the list can only shrink.

  AND THE WINDOW IT READS HAS TO BE CLOSED BY THE ROW THAT READ IT. crashed() takes the window as an argument, so a
  script that calls it with "${ROWLOG:-}" must source the row window lib and must close the cursor on every row it writes
  itself. Without the close the cursor never moves and the next row reads this row's crash as its own - the defect the
  window exists to remove - and without the source ROWLOG is empty, so the reader gets no window and reads nothing at all.
  That second shape is silent: the row passes, because crashed() returns 1 when it read nothing. The dominant-body batch
  (bf6c2093) shipped exactly that, and this check is what caught it.

USAGE
  python3 tools/qa/anr_reader_check.py --scripts tools/qa
  python3 tools/qa/anr_reader_check.py --self-test
"""
import os
import re
import sys
import glob
import shutil
import tempfile

DEF = re.compile(r'^\s*crashed\s*\(\)\s*\{', re.M)
OWNER = os.path.join('lib', 'anr.inc.sh')
BASELINE = 'anr_reader_baseline.txt'


def load_baseline(root):
    path = os.path.join(root, BASELINE)
    if not os.path.exists(path):
        return set()
    return {l.strip() for l in open(path) if l.strip() and not l.startswith('#')}


def scan(root):
    """(definitions, findings): every file defining crashed(), and every reason that is a finding."""
    defs, bad = [], []
    for path in sorted(glob.glob(os.path.join(root, '**', '*.sh'), recursive=True)):
        try:
            text = open(path, errors='replace').read()
        except OSError:
            continue
        if DEF.search(text):
            defs.append(os.path.relpath(path, root))
    base = load_baseline(root)
    if OWNER not in defs:
        bad.append((OWNER, 'does not define crashed(), so every row script that calls it has no reader'))
    for rel in defs:
        if rel == OWNER or rel.endswith('_selftest.sh'):
            continue
        if rel in base:
            continue
        bad.append((rel, 'defines its own crashed(), which shadows the shared reader in %s' % OWNER))
    for rel in sorted(base - set(defs)):
        bad.append((rel, 'is on the baseline but no longer defines crashed(): take the line out, the list only shrinks'))
    return defs, bad


WINDOW_BASELINE = 'anr_window_baseline.txt'
# ANY crashed() CALL THAT CARRIES AN ARGUMENT, NOT ONE SPELLING OF IT. This was `crashed\s+"\$\{ROWLOG:-\}"`, so
# preview_scale.sh's `crashed "$win"` - a legitimate per-sample window, computed at its own line 123 - was invisible, and
# so was the half of this check that asks whether the caller sources the window lib. A new script could have called
# crashed with an empty variable and never sourced anything, and this checker would have stayed silent about both. The
# rule is not "one call form" (that would forbid a per-sample window, which is what preview_scale needs); it is: see the
# call, then ask where its window comes from - ROWLOG needs the window lib, a variable needs an assignment, a literal is
# the same window on every row and is a finding.
CALL = re.compile(r'(?<![\w.])crashed[ \t]+(?P<arg>"[^"]*"|\'[^\']*\'|[^\s;|&)]+)')
ROWLOG_ARG = re.compile(r'^["\']?\$\{?ROWLOG\b')
VAR_ARG = re.compile(r'^["\']?\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?["\']?$')
# a call with no argument at all: `crashed && ...`, `crashed || ...`, `crashed;`, or a definition's `crashed () {`
NO_ARG = {'&&', '||', ';', '&', ')'}

# A HEREDOC BODY IS A SCRIPT THE FILE WRITES, NOT A CALL THE FILE MAKES. row_window_selftest.sh writes five
# `crashed "\$ROWLOG"` lines into a generated fixture; counting them as call sites would inflate every coverage number
# this checker prints, and a coverage number that includes generated text is a number nobody can use. They are counted
# separately and never checked.
HEREDOC = re.compile(r'<<-?\s*[\'"]?([A-Za-z_][A-Za-z0-9_]*)[\'"]?')


def split_heredocs(text):
    """(live text, number of crashed calls inside heredoc bodies)."""
    live, fixture, delim = [], 0, None
    for line in text.split('\n'):
        if delim is not None:
            if line.strip() == delim:
                delim = None
            else:
                fixture += len(CALL.findall(line))
            live.append('')
            continue
        m = HEREDOC.search(line)
        live.append(line)
        if m and not line.lstrip().startswith('#'):
            delim = m.group(1)
    return '\n'.join(live), fixture
WINDOW_SRC = ('row_window.inc.sh', 'lib/rows.inc.sh', 'lib/row_cells.inc.sh')
# the line that actually sources one of them: a leading dot and the file, on a line that is not a comment
SOURCE_LINE = re.compile(r'^\s*\.\s+.*(?:' + '|'.join(re.escape(w) for w in WINDOW_SRC) + r')')
ROWWRITE = re.compile(r'>> "\$(?:OUT/results\.md|R|RES)"')
ROWCELL = re.compile(r'echo "\| |printf \'\| \$|printf \'\| %s')


def load_window_baseline(root):
    path = os.path.join(root, WINDOW_BASELINE)
    if not os.path.exists(path):
        return set()
    return {l.strip() for l in open(path) if l.strip() and not l.startswith('#')}


def scan_windows(root):
    """(findings): a script that reads a window must source it and must close it on every row it writes itself.

    The files that already did this before the migration are listed in anr_window_baseline.txt: their windows never
    advance, or advance at points their own code chose, and changing that moves verdicts, so it is named debt and not a
    silent fix here. Like the reader baseline, the list only shrinks - a listed file that is clean is a finding."""
    bad = []
    LIVE_CALLS = FIXTURE_CALLS = 0
    for path in sorted(glob.glob(os.path.join(root, '*.sh')) + glob.glob(os.path.join(root, '*', '*.sh'))):
        rel = os.path.relpath(path, root)
        try:
            text = open(path, errors='replace').read()
        except OSError:
            continue
        live, fixture = split_heredocs(text)
        # COUNTED BEFORE THE SKIPS, so the number the check prints is every heredoc call in the tree - a self-test's
        # generated fixture included. A count that only covers the files this pass happened to look at is the kind of
        # number that reads as coverage and is not.
        FIXTURE_CALLS += fixture
        if rel.endswith('_selftest.sh') or rel.startswith('lib' + os.sep):
            continue
        calls = [m.group('arg') for m in CALL.finditer(live)
                 if m.group('arg') not in NO_ARG and not m.group('arg').startswith('(')]
        if not calls:
            continue
        LIVE_CALLS += len(calls)
        if DEF.search(text):
            # IT DEFINES ITS OWN READER, WHICH IGNORES THE ARGUMENT: that debt is the reader baseline's finding, not this
            # one. THE HOLE THIS SKIP LEAVES, and it is the same shape as the defects this checker exists to catch: after
            # the migration (preview_scale.sh moved to the shared reader) the skip covers no file at all, so nothing is
            # hidden today. The moment a NEW script defines its own crashed() and calls it with a window,
            # this skip hides it - the definition satisfies DEF and the call satisfies nothing. Closing the hole means
            # scanning call sites in every script and reporting a file whose own definition takes a window it ignores;
            # until then the reader baseline is what has to notice, and it only notices definitions.
            continue
        # A SOURCE LINE, NOT A MENTION OF ONE. This was `any(w in text ...)`, a substring search over the whole file
        # including comments - so a script that only TALKED about lib/rows.inc.sh passed a check whose whole job is to
        # find scripts that never sourced it. Measured at d6d8e7f8: 63 scripts call crashed with a window, all 63 have a
        # real source line, none pass only by a mention. The rule was sound in fact and one comment away from unsound in
        # form, which is the defect this migration exists to remove arriving inside the check that removes it.
        if any(ROWLOG_ARG.match(a) for a in calls) and not any(
                SOURCE_LINE.search(line) for line in text.split('\n') if not line.lstrip().startswith('#')):
            bad.append((rel, 'calls crashed with ROWLOG but never sources the row window, so ROWLOG is empty and the '
                              'reader gets no window at all - every row would pass having read nothing'))
        # A WINDOW PASSED AS A VARIABLE HAS TO COME FROM SOMEWHERE. preview_scale.sh computes its own offset and passes
        # that; a script that passes a name nothing assigns passes an empty string, and crashed() returns 1 having read
        # nothing - the row then passes on no reading, which is the silent shape this check exists for.
        for a in calls:
            if ROWLOG_ARG.match(a):
                continue
            m = VAR_ARG.match(a)
            if m:
                var = m.group(1)
                if not re.search(r'(?:^|[;&|(]\s*|\blocal\s+|\breadonly\s+|\bexport\s+)' + re.escape(var) + r'=',
                                 live, re.M):
                    bad.append((rel, 'calls crashed with $%s, and nothing in this file assigns %s: the window it passes '
                                     'is empty, so the reader reads nothing and the row passes having measured nothing'
                                     % (var, var)))
            elif re.fullmatch(r'""|\'\'|[0-9]+', a):
                bad.append((rel, 'calls crashed with the literal window %s, which is the same window on every row - the '
                                 'defect the window exists to remove' % a))
        # THE CLOSE RULE BELONGS TO THE ROWLOG WINDOW. A file that computes its own per-sample window advances it itself
        # and has no cursor to close; applying the rule there reds preview_scale.sh, which moved to the shared reader and
        # passes its own offset. The rule is about the cursor lib/row_window.inc.sh keeps, so it is checked only where
        # that cursor is the window.
        uses_rowlog = any(ROWLOG_ARG.match(a) for a in calls)
        for n, line in enumerate(text.split('\n') if uses_rowlog else [], 1):
            if '| --- |' in line or 'exit 1' in line or '| while' in line:
                continue    # a table header, a row written as the script leaves, or a row written in a subshell pipeline
            if ROWWRITE.search(line) and ROWCELL.search(line) and 'row_window_close' not in line:
                bad.append((rel, 'line %d writes a row without closing the window, so the next row reads this row\'s '
                                 'crash as its own' % n))
    base = load_window_baseline(root)
    listed = {rel for rel, _ in bad}
    kept = [(rel, why) for rel, why in bad if rel not in base]
    for rel in sorted(base - listed):
        kept.append((rel, 'is on the window baseline but closes every row it writes now: take the line out, the list '
                          'only shrinks'))
    scan_windows.live_calls = LIVE_CALLS
    scan_windows.fixture_calls = FIXTURE_CALLS
    return kept


def self_test():
    root = tempfile.mkdtemp()
    cases = []

    def build(files):
        shutil.rmtree(root)
        os.makedirs(os.path.join(root, 'lib'))
        for name, body in files.items():
            with open(os.path.join(root, name), 'w') as f:
                f.write(body)
        return scan(root)

    OWN = 'crashed() { return 1; }\n'
    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'echo hi\n'})
    cases.append((defs == [OWNER] and bad == [], 'the shared reader alone is clean (bad %r)' % (bad,)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': OWN})
    cases.append(([b[0] for b in bad] == ['a_rows.sh'], 'a script carrying its own copy is named (bad %r)' % (bad,)))

    defs, bad = build({OWNER: OWN, 'x_selftest.sh': OWN})
    cases.append((bad == [], 'a fixture stub in a self-test is allowed (bad %r)' % (bad,)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'crashed () { return 1; }\n'})
    cases.append(([b[0] for b in bad] == ['a_rows.sh'], 'the spaced form is caught too (bad %r)' % (bad,)))

    defs, bad = build({'a_rows.sh': 'echo hi\n'})
    cases.append(([b[0] for b in bad] == [OWNER], 'a tree with no shared reader names %s (bad %r)' % (OWNER, bad)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': OWN, BASELINE: 'a_rows.sh\n'})
    cases.append((bad == [], 'a listed copy is debt, not a finding (bad %r)' % (bad,)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'echo hi\n', BASELINE: 'a_rows.sh\n'})
    cases.append(([b[0] for b in bad] == ['a_rows.sh'] and 'no longer defines' in bad[0][1],
                  'a listed file that stopped carrying one is reported, so the list only shrinks (bad %r)' % (bad,)))

    # THE WINDOW INVARIANT
    defs, bad = build({OWNER: OWN, 'a_rows.sh': '. lib/row_window.inc.sh\ncrashed "${ROWLOG:-}" && echo hi\n'
                                        'echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; row_window_close\n'})
    cases.append((scan_windows(root) == [], 'a caller that sources the window and closes its row is clean (%r)' % (scan_windows(root),)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': '. lib/row_window.inc.sh\ncrashed "${ROWLOG:-}" && echo hi\n'
                                        'echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"\n'})
    cases.append(([b[0] for b in scan_windows(root)] == ['a_rows.sh'] and 'without closing' in scan_windows(root)[0][1],
                  'a row written without the close is named (%r)' % (scan_windows(root),)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'crashed "${ROWLOG:-}" && echo hi\n'})
    cases.append(([b[0] for b in scan_windows(root)] == ['a_rows.sh'] and 'never sources' in scan_windows(root)[0][1],
                  'a caller that never sources the window is named (%r)' % (scan_windows(root),)))

    # A COMMENT IS NOT A SOURCE LINE: the case that makes this check unable to be satisfied by prose
    defs, bad = build({OWNER: OWN, 'a_rows.sh': '# this script used to source lib/rows.inc.sh, which sources the window\n'
                                        'crashed "${ROWLOG:-}" && echo hi\n'
                                        'echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; row_window_close\n'})
    cases.append(([b[0] for b in scan_windows(root)] == ['a_rows.sh'] and 'never sources' in scan_windows(root)[0][1],
                  'a script whose only mention of the window lib is a COMMENT is still named (%r)' % (scan_windows(root),)))

    # ANY CALL FORM, NOT ONE SPELLING: preview_scale.sh's shape is a window the file computes itself, and it is clean
    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'local win; win=$(wc -l < "$OUT/logcat-full.txt")\n'
                                        'crashed "$win" && echo hi\n'})
    cases.append((scan_windows(root) == [], 'a per-sample window that the file assigns is clean (%r)' % (scan_windows(root),)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'crashed "$win" && echo hi\n'})
    cases.append(([b[0] for b in scan_windows(root)] == ['a_rows.sh'] and '$win' in scan_windows(root)[0][1],
                  'a window passed as a variable nothing assigns is named (%r)' % (scan_windows(root),)))

    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'crashed "" && echo hi\n'})
    cases.append(([b[0] for b in scan_windows(root)] == ['a_rows.sh'] and 'literal' in scan_windows(root)[0][1],
                  'a literal window is named as the same window on every row (%r)' % (scan_windows(root),)))

    # A HEREDOC BODY IS GENERATED TEXT, NOT A CALL: it must not be checked, and it must be counted where a reader can see it
    defs, bad = build({OWNER: OWN, 'a_rows.sh': 'cat <<EOF > gen.sh\ncrashed "\\$ROWLOG"\nEOF\necho hi\n'})
    sw = scan_windows(root)
    cases.append((sw == [] and scan_windows.fixture_calls == 1,
                  'a crashed() call inside a heredoc is excluded and counted separately (%r, fixture %r)'
                  % (sw, scan_windows.fixture_calls)))

    shutil.rmtree(root)
    bad_n = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad_n += 0 if ok else 1
    print('anr_reader_check self-test: %d passed, %d failed' % (len(cases) - bad_n, bad_n))
    return 1 if bad_n else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = 'tools/qa'
    if '--scripts' in argv:
        root = argv[argv.index('--scripts') + 1]
    defs, bad = scan(root)
    bad += scan_windows(root)
    print('crashed() defined in %d file(s); shared reader in %s' % (len(defs), OWNER))
    print('crashed() call sites: %d live, %d inside heredoc fixture text (counted separately, never checked)'
          % (getattr(scan_windows, 'live_calls', 0), getattr(scan_windows, 'fixture_calls', 0)))
    if not bad:
        print('anr reader: one definition, no copy outside the baseline')
        return 0
    for rel, why in bad:
        print('%s: %s' % (rel, why))
    print('anr reader: %d finding(s)' % len(bad))
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
