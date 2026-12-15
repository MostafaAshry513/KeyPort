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
  It does not check a hash it finds, because it does not need to: the archive the results.md came with binds the run, so a
  resolving name is the identity and a hash would be a second copy of the same fact. If a cell carries one, it is read as
  text and nothing more.
"""

import argparse
import os
import re
import shutil
import sys
import tempfile

FILE_RE = re.compile(r'\b([A-Za-z0-9_./+-]+\.(?:xml|png|raw|txt|md|json|log|bin|sh|py|kt|tsv|zip|assert))\b')
ARROW_RE = re.compile(r'[A-Za-z0-9_.,\'-]+\s*(?:->|=>)\s*[0-9]')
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


def check(archives):
    """(problems, notes, counts) over every archive handed in."""
    problems, notes = [], []
    counts = {'rows': 0, 'FILE': 0, 'COMMAND': 0, 'TABLE': 0, 'NONE': 0}
    cited = {}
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
                problems.append('%s: %s names no file that exists in %s, no command and no inline case table%s: a '
                                'reader cannot go from this verdict to the bytes it was computed from'
                                % (label, rid, label,
                                   (' (it names %s, which the archive does not hold)' % detail) if detail else ''))
            elif shape == 'COMMAND':
                if not FILE_RE.findall(evidence):
                    notes.append('%s: %s names the command "%s" and no output file, so it is reproducible only by '
                                 'running it again' % (label, rid, detail))
            elif shape == 'FILE':
                cited.setdefault(detail, set()).add(rid)
    shared = {k: v for k, v in cited.items() if len(v) > 1}
    if shared:
        notes.append('%d filename(s) are cited by more than one row, so the name cannot say which arm\'s copy it is: %s'
                     % (len(shared), ', '.join('%s (%d rows)' % (k, len(v)) for k, v in sorted(shared.items()))))
    return problems, notes, counts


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
        probs, notes, counts = check([d1])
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
        case('a command with no output file is noted, not red',
             any('reproducible only by running it again' in n for n in notes), True)

        d2 = archive('run-2', [('OTHER-RUN', 'the reading; b1.xml')], files=('b1.xml',))
        d3 = archive('run-3', [('CROSS', 'the reading; b1.xml')], files=('c1.xml',))
        probs, _notes, _counts = check([d2, d3])
        case('a name from another archive does not clear the row',
             any('CROSS' in p for p in probs), True)
        case('the same name in its own archive does', any('OTHER-RUN' in p for p in probs), False)

        d4 = archive('run-4', [('SHARED-A', 'the reading; a1.xml'), ('SHARED-B', 'the other reading; a1.xml')])
        probs, notes, _counts = check([d4])
        case('a filename cited twice is a note, not a red',
             (probs == [] and any('cited by more than one row' in n for n in notes)), True)

        d5 = os.path.join(td, 'run-5')
        os.makedirs(d5)
        probs, _notes, _counts = check([d5])
        case('an archive with no results.md is a problem',
             any('holds no results.md' in p for p in probs), True)
    finally:
        shutil.rmtree(td, ignore_errors=True)
    print('evidence_token_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser(description='every evidence cell names the bytes it was read from')
    ap.add_argument('--archive', action='append', default=[],
                    help='an extracted run archive holding results.md and the files the rows cite; repeatable')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.archive:
        ap.error('--archive is required (or --self-test)')
    problems, notes, counts = check(a.archive)
    for p in problems:
        print('EVIDENCE: ' + p)
    for n in notes:
        print('note: ' + n)
    print('evidence tokens: %d row(s) in %d archive(s): %d a file that is in the archive, %d a command, %d an inline '
          'case table, %d nothing'
          % (counts['rows'], len(a.archive), counts['FILE'], counts['COMMAND'], counts['TABLE'], counts['NONE']))
    print('evidence token check: %d problem(s), %d note(s)' % (len(problems), len(notes)))
    return 0 if not problems else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
