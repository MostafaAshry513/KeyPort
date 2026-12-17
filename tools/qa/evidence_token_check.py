#!/usr/bin/env python3
"""A row's evidence cell must name the bytes it was read from.

WHY THIS EXISTS
  The provenance todo was written as "a filename is not a reference" and the first check anybody reaches for validates
  filenames - which scans one population and reports clean over the other. A cell that names no file at all is invisible
  to it, and that is the shape the flow's own six rows had until 5e586911: every verdict computed from a dump in the
  artifact, and no cell saying which dump. A reader holding the archive could not go from the claim to the bytes.

  So this is the missing half: a row whose evidence names nothing a reader can open is a finding in its own right, not
  merely unverifiable. It does not fetch anything and does not read a ledger - it reads a run's own results.md beside the
  archive that run uploaded, and asks of each evidence cell whether a reader could get from the verdict to the bytes.

THE STANDARD, IN ONE SENTENCE A ROW AUTHOR CAN FOLLOW
  A cell names the bytes it was read from as they appear on disk: a file inside the run's own artifact, or a named
  command with the file it wrote - and a cell that states a reading of its own states the reading and its bound inline.

  A NAME IS A NAME, NOT A RANGE (main, 17 Dec 2026). "400..404 png" is not shorthand for four filenames: it is a claim
  that four files exist, and it names none of them, so the author writes the names out and this check counts the row
  once. The number printed here is rows to fix, never names to invent - which is also why a cell naming four files in a
  range is one problem and not four.

  RESOLUTION IS THE IDENTITY, AND THAT IS A DECISION ON THE RECORD (main, 09:38). A name that resolves inside that run's
  own artifact identifies the bytes, because the artifact binds the run: the failure this check exists for is a name that
  resolves to a different run's bytes, and comparing the name with this archive's file list is exactly what catches it.
  Adding a hash or an artifact id to every line would buy nothing the archive does not already bind, so that conversion
  was dropped rather than left half-done - a later reader should not think it was asked for.

WHAT COUNTS AS A TOKEN
  FILE     a name with a known extension that exists in the archive the results.md came from. The name is compared with
           the archive's own file list, so a name from another run's artifact does not clear the row - which is the whole
           difference between this check and a "does the cell mention a filename" scan.
  COMMAND  the cell's first word is a command (adb, cmd, pm, dumpsys, ...). Accepted, and noted when the cell does not
           also name the file the command wrote, because a command with no output file is reproducible only by running it
           again on a device.
  TABLE    at least two "<case> -> <number>" pairs. The evidence is then the reading itself, one case per pair, which is
           what a case table is: nothing outside the cell is needed to check the claim.

WHAT IT DOES NOT CHECK, AND WHY SAYING SO IS PART OF IT
  It cannot tell whether the named file was read by THAT row. Two rows can cite the same dump, and paths.txt is cited by
  four, so a name alone cannot say which arm's copy it is. That is the todo's second defect and this check reports it as a
  note rather than a red: the count is what the conversion needs, and the fix (an artifact id plus the path inside the
  archive, or a hash of the bytes) is a change to how rows are written, not to how this reads them.

  THE NOTE NOW SAYS WHICH KIND OF SHARING IT IS, because the two are not the same defect and only one of them is a
  defect at all. A name cited by several rows of ONE arm is unique inside the archive that holds it, and the resolution-
  identity decision above says that archive already binds it - so it is a reading aid, printed with the rows so a reader
  can see who shares what. A name cited by rows in MORE THAN ONE arm is the one worth qualifying, and the note names
  those arms and the rows in each. Neither is a red today: on run 49960703647 ten of the thirteen shared names are
  same-arm and three are cross-arm, and a suffix or a per-arm copy for the cross-arm three would move every cell and
  every gate entry that cites a log for a bookkeeping gain the archive already gives - a decision for the owner of the
  rows, not for this check.

  It does not check a hash it finds, because it does not need to: the archive the results.md came with binds the run, so a
  resolving name is the identity and a hash would be a second copy of the same fact. If a cell carries one, it is read as
  text and nothing more.

THE RATCHET (--baseline)
  The debt is real and it is not one commit's work, so the check carries a dated baseline instead of printing the same
  twenty-eight reds every run: tools/qa/evidence_token_baseline.txt, one `<archive label>: <row id>` per line, taken from
  a named run. A problem NOT in the baseline is a red, which is the half that stops the class growing. A baseline line
  whose row is now clean is ALSO a red, with the line to delete, which is the half that stops the file going stale and
  the count in it lying. So the file can only shrink, and a fix that lands without deleting its line is caught in the
  run that carries it rather than the next time somebody counts by hand.

  Passing no --baseline keeps the old behaviour: every problem is a red. The gate passes one, so the gate reds on new
  debt only.
"""

import argparse
import os
import re
import shutil
import sys
import tempfile

FILE_RE = re.compile(r'\b([A-Za-z0-9_./+-]+\.(?:xml|png|raw|txt|md|json|log|bin|sh|py|js|kt|tsv|zip|assert))\b')
ARROW_RE = re.compile(r'[A-Za-z0-9_.,\'-]+\s*(?:->|=>)\s*[0-9]')
# A RANGE IS A CLAIM ABOUT FILES THAT NAMES NONE OF THEM: "400..404 png", "g1..g3", "400-tablet-editor". Detected only to
# say so in the message - the row is one problem either way, which is the count a reader plans work from.
RANGE_RE = re.compile(r'\b([A-Za-z0-9_-]*\d+)\s*\.\.\s*(\d+)\b')
PREFIX_LIST_RE = re.compile(r'\b\d{2,4}-[A-Za-z][A-Za-z0-9_-]*(?:,\s*\d{2,4}-[A-Za-z][A-Za-z0-9_-]*)+')
# A COMMAND IS A FIRST WORD, NOT A MENTION. A cell that says "the command printed ..." is prose about a command; a cell
# whose first word is `cmd` IS the command, and that is the shape TV0 has.
COMMAND_WORDS = frozenset((
    'adb', 'am', 'awk', 'bash', 'cat', 'cmd', 'dumpsys', 'find', 'getprop', 'grep', 'input', 'logcat', 'ls', 'pidof',
    'pm', 'python3', 'run-as', 'sed', 'settings', 'sh', 'uiautomator', 'wm',
))


def rows_in(path):
    """(id, status, evidence) for every row of a results.md, header and separator skipped."""
    out = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for line in f:
            line = line.strip()
            if not line.startswith('|'):
                continue
            cells = [c.strip() for c in line.strip('|').split('|')]
            if len(cells) < 4:
                continue
            rid, status, evidence = cells[0], cells[2].upper(), cells[3]
            if not rid or rid.lower() in ('id', 'step') or set(rid) <= set('-: '):
                continue
            out.append((rid, status, evidence))
    return out


def inventory(archive):
    """Every file the archive holds, by basename and by path relative to the archive root."""
    names, rels = set(), set()
    for root, _dirs, files in os.walk(archive):
        for x in files:
            names.add(x)
            rels.add(os.path.relpath(os.path.join(root, x), archive).replace(os.sep, '/'))
    return names, rels


def classify(evidence, names, rels):
    """(shape, detail). shape is FILE, COMMAND, TABLE or NONE."""
    tokens = FILE_RE.findall(evidence)
    for t in tokens:
        if '/' in t:
            if t.lstrip('./') in rels:
                return 'FILE', t
        elif t in names:
            return 'FILE', t
    first = evidence.split()[0].rstrip(':') if evidence.split() else ''
    if first in COMMAND_WORDS:
        return 'COMMAND', evidence.split()[0]
    if len(ARROW_RE.findall(evidence)) >= 2:
        return 'TABLE', '%d case(s)' % len(ARROW_RE.findall(evidence))
    return 'NONE', (tokens[0] if tokens else '')


def unopenable(evidence, detail):
    """The rest of a NONE message: what the cell did name, when it named something."""
    m = RANGE_RE.search(evidence)
    if m:
        return (' (it names the range %s..%s, which is a claim that %s exists and names no file a reader can open)'
                % (m.group(1), m.group(2), 'those files do' if int(m.group(2)) - int(m.group(1)) > 1 else 'that file'))
    m = PREFIX_LIST_RE.search(evidence)
    if m:
        return (' (it names the prefixes %s, which are not filenames: a reader cannot open a prefix, and an extension '
                'left off is a name left off)' % m.group(0))
    if detail:
        return ' (it names %s, which the archive does not hold)' % detail
    return ''


def key(label, rid):
    return '%s: %s' % (label, rid)


def read_baseline(path):
    """(set of keys, the dated line the file explains itself with)."""
    keys, meta = set(), ''
    with open(path, encoding='utf-8') as f:
        for line in f:
            s = line.strip()
            if not s:
                continue
            if s.startswith('#'):
                if not meta and 'taken from' in s:
                    meta = s.lstrip('# ').strip()
                continue
            keys.add(s)
    return keys, meta


def check(archives, baseline=None):
    """(problems, stale, notes, counts) over every archive handed in.

    A problem is a red. `stale` is a baseline line whose row is clean now: also a red, and the other half of the ratchet.
    """
    problems, notes, stale = [], [], []
    counts = {'rows': 0, 'FILE': 0, 'COMMAND': 0, 'TABLE': 0, 'NONE': 0, 'known': 0}
    cited = {}
    seen = set()
    for archive in archives:
        results = os.path.join(archive, 'results.md')
        if not os.path.isfile(results):
            problems.append('%s holds no results.md, so there is nothing to read: an archive with no ledger is not a '
                            'population' % archive)
            continue
        names, rels = inventory(archive)
        label = os.path.basename(archive.rstrip('/'))
        for rid, _status, evidence in rows_in(results):
            counts['rows'] += 1
            shape, detail = classify(evidence, names, rels)
            counts[shape] += 1
            if shape == 'NONE':
                msg = ('%s: %s names no file that exists in %s, no command and no inline case table%s: a reader cannot '
                       'go from this verdict to the bytes it was computed from'
                       % (label, rid, label, unopenable(evidence, detail)))
                if baseline is not None and key(label, rid) in baseline:
                    counts['known'] += 1
                    seen.add(key(label, rid))
                else:
                    problems.append(msg)
            elif shape == 'COMMAND':
                if not FILE_RE.findall(evidence):
                    notes.append('%s: %s names the command "%s" and no output file, so it is reproducible only by '
                                 'running it again' % (label, rid, detail))
            elif shape == 'FILE':
                cited.setdefault(detail, set()).add((label, rid))
    for name, pairs in sorted(cited.items()):
        arms = sorted({label for label, _rid in pairs})
        rows = ', '.join(sorted({rid for _label, rid in pairs}))
        if len(arms) > 1:
            notes.append('%s is cited by %d row(s) in %d arms (%s); the rows are %s - each resolves inside its own '
                         'archive, so this is not a red, but a reader holding two of these archives cannot tell which '
                         'copy a cell means' % (name, len(pairs), len(arms), ', '.join(arms), rows))
        else:
            notes.append('%s is cited by %d row(s) of one arm (%s): %s - unique inside that archive, so the name says '
                         'which file it is' % (name, len(pairs), arms[0], rows))
    if baseline is not None:
        for k in sorted(baseline - seen):
            stale.append('%s is no longer a problem; delete that line from the baseline so the debt count stays true'
                         % k)
    return problems, stale, notes, counts


def self_test():
    fails = 0

    def case(name, got, want):
        nonlocal fails
        ok = got == want
        print('%-58s %s' % (name, 'ok' if ok else 'WRONG: got %r want %r' % (got, want)))
        fails += 0 if ok else 1

    td = tempfile.mkdtemp(prefix='evidence-token-')
    try:
        def archive(name, rows, files=('a1.xml',)):
            d = os.path.join(td, name)
            os.makedirs(os.path.join(d, 'arm'))
            for x in files:
                open(os.path.join(d, 'arm', x), 'w').write('x')
            body = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
            for rid, ev in rows:
                body += '| %s | f | PASS | %s |\n' % (rid, ev)
            open(os.path.join(d, 'results.md'), 'w').write(body)
            return d

        d1 = archive('run-1', [
            ('OK-FILE', 'the reading; a1.xml'),
            ('OK-SUBPATH', 'the reading; arm/a1.xml'),
            ('NO-FILE', 'the reading was 4, expect 4'),
            ('NAME-WITHOUT-EXT', 'found in a1 after 1 swipe'),
            ('OK-COMMAND', 'cmd package query-activities'),
            ('OK-TABLE', 'armed and no resize -> 1; armed and 3 -> 1; armed and 6 -> 0'),
            ('EMPTY', ''),
            ('MISSING-SUBDIR', 'the reading; nowhere/a1.xml'),
        ])
        probs, stale, notes, counts = check([d1])
        ids = [p.split(': ')[1].split(' ')[0] for p in probs]
        case('a cell naming a file in the archive is clean', 'OK-FILE' in ids, False)
        case('a cell naming a path inside the archive is clean', 'OK-SUBPATH' in ids, False)
        case('a cell naming nothing reds', 'NO-FILE' in ids, True)
        case('a name without its extension reds', 'NAME-WITHOUT-EXT' in ids, True)
        case('a named command is accepted', 'OK-COMMAND' in ids, False)
        case('an inline case table is accepted', 'OK-TABLE' in ids, False)
        case('an empty evidence cell reds', 'EMPTY' in ids, True)
        case('a path whose directory the archive does not hold reds', 'MISSING-SUBDIR' in ids, True)
        case('the population counts every row once', counts['rows'], 8)
        case('no baseline means no stale line', stale, [])
        case('a command with no output file is noted, not red',
             any('reproducible only by running it again' in n for n in notes), True)

        d2 = archive('run-2', [('OTHER-RUN', 'the reading; b1.xml')], files=('b1.xml',))
        d3 = archive('run-3', [('CROSS', 'the reading; b1.xml')], files=('c1.xml',))
        probs, _s, _n, _c = check([d2, d3])
        case('a name from another archive does not clear the row',
             any('CROSS' in p for p in probs), True)
        case('the same name in its own archive does', any('OTHER-RUN' in p for p in probs), False)

        d4 = archive('run-4', [('SHARED-A', 'the reading; a1.xml'), ('SHARED-B', 'the other reading; a1.xml')])
        probs, _s, notes, _c = check([d4])
        case('a filename cited by two rows of one arm is a note, not a red',
             (probs == [] and any('one arm' in n for n in notes)), True)

        d4b = archive('run-4b', [('SHARED-C', 'the reading; a1.xml')])
        probs, _s, notes, _c = check([d4, d4b])
        case('a filename cited across two arms says so in the note',
             (probs == [] and any('in 2 arms' in n for n in notes)), True)

        d5 = os.path.join(td, 'run-5')
        os.makedirs(d5)
        probs, _s, _n, _c = check([d5])
        case('an archive with no results.md is a problem',
             any('holds no results.md' in p for p in probs), True)

        d6 = archive('run-6', [
            ('RANGE', '400..404 png'),
            ('PREFIX', '400-tablet-editor, 401-tablet-tree, 402-tablet-palette (REQUIRED)'),
            ('DEVICE-PATH', 'device tail: adb shell tail -14 /sdcard/x/sp.py'),
        ])
        probs, _s, _n, counts6 = check([d6])
        case('a range is one problem, not four', counts6['NONE'] + counts6['FILE'] + counts6['COMMAND']
             + counts6['TABLE'], 3)
        case('a range reds once for its row', [p.split(': ')[1].split(' ')[0] for p in probs].count('RANGE'), 1)
        case('a range is named as a range in the message',
             any('names the range 400..404' in p for p in probs), True)
        case('an extension-less prefix list is named as prefixes',
             any('names the prefixes 400-tablet-editor' in p for p in probs), True)
        case('a device path the archive does not hold is named',
             any('names sdcard/x/sp.py, which the archive does not hold' in p for p in probs), True)

        base = {key('run-6', 'RANGE'), key('run-6', 'PREFIX')}
        probs, stale, _n, counts6 = check([d6], baseline=base)
        case('a baseline line suppresses the red it names',
             [p.split(': ')[1].split(' ')[0] for p in probs], ['DEVICE-PATH'])
        case('the suppressed count is reported', counts6['known'], 2)
        case('a baseline line whose row is clean is stale', stale, [])

        base2 = base | {key('run-6', 'GONE-ROW')}
        _p, stale, _n, _c = check([d6], baseline=base2)
        case('a baseline line for a row that is not there is stale',
             any('GONE-ROW' in s and 'delete that line' in s for s in stale), True)

        bl = os.path.join(td, 'baseline.txt')
        open(bl, 'w').write('# a header\n# taken from run 49960703647 on 2026-12-17.\n%s\n%s\n' % (key('run-6', 'RANGE'),
                                                                                              key('run-6', 'PREFIX')))
        keys, meta = read_baseline(bl)
        case('the baseline reader takes the keys', len(keys), 2)
        case('the baseline reader keeps the dated line', meta, 'taken from run 49960703647 on 2026-12-17.')
    finally:
        shutil.rmtree(td, ignore_errors=True)
    print('evidence_token_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser(description='every evidence cell names the bytes it was read from')
    ap.add_argument('--archive', action='append', default=[],
                    help='an extracted run archive holding results.md and the files the rows cite; repeatable')
    ap.add_argument('--baseline', help='the dated debt file: one "<archive label>: <row id>" per line; a problem not in '
                                       'it is a red, and a line whose row is clean is a red too')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.archive:
        ap.error('--archive is required (or --self-test)')
    baseline, meta = None, ''
    if a.baseline:
        if not os.path.isfile(a.baseline):
            print('evidence tokens: the baseline %s does not exist, so a ratchet with nothing to hold is a silent '
                  'reset - a red, not a pass' % a.baseline)
            return 1
        baseline, meta = read_baseline(a.baseline)
    problems, stale, notes, counts = check(a.archive, baseline=baseline)
    for p in problems:
        print('EVIDENCE: ' + p)
    for s in stale:
        print('RATCHET: ' + s)
    for n in notes:
        print('note: ' + n)
    print('evidence tokens: %d row(s) in %d archive(s): %d a file that is in the archive, %d a command, %d an inline '
          'case table, %d nothing'
          % (counts['rows'], len(a.archive), counts['FILE'], counts['COMMAND'], counts['TABLE'], counts['NONE']))
    if baseline is None:
        print('evidence token check: %d problem(s), %d note(s)'
              % (len(problems), len(notes)))
    else:
        print('evidence token check: %d new problem(s), %d known red(s) in a baseline of %d line(s)%s, %d stale '
              'baseline line(s), %d note(s)'
              % (len(problems), counts['known'], len(baseline), (' (%s)' % meta) if meta else '', len(stale),
                 len(notes)))
    return 0 if not problems and not stale else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
