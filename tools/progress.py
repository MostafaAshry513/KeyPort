#!/usr/bin/env python3
"""Recompute PROGRESS.md from ROADMAP.md's step table - as a statement of what is true, not a percentage.

WHY THERE IS NO PERCENTAGE HERE. Until 2026-12-13 this printed "Verified (the real bar): N%", counted from the marks in
ROADMAP.md's table. Those marks cite runs from 2026-11-29 and 2026-12-04 on a tree that no longer exists and nothing in
them has been re-earned since the Dec 8 retraction, so the number was not the bar: on this tree exactly one step has been
certified, and the file said 55% and then 63%. A wrong number in the file anyone opens to see where the project stands is
worse than no number.

The bar is per criterion: a step counts when every acceptance criterion in its feature row has a passing asserting row and
no failing row on the certified tree. That arithmetic needs three things this script does not have yet - the clause
declaration in each row's Checks cell (tools/qa/step_map.py reads it), the certified run's ledger (tools/qa/CERTIFICATE.md
names it) and the weights (ROADMAP.md's table). It prints those three and the step they agree on, and prints no total
until it can compute one from them. The split it will print is instrument (rows that assert) against attested (a
manual-only clause, declared, never mixed in).
"""
import datetime
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
ROADMAP = os.path.join(ROOT, 'ROADMAP.md')
CERT = os.path.join(HERE, 'qa', 'CERTIFICATE.md')
PROGRESS = os.path.join(ROOT, 'PROGRESS.md')
ROW_RE = re.compile(r'^\| ([FR]\d+[ab]?) \| ([^|]*) \| ([\d.]+) \| ([^|]*) \| ([^|]*) \|$')


def steps():
    """[(step, name, weight, built, verified)] from ROADMAP.md's step table."""
    out = []
    for line in open(ROADMAP, encoding='utf-8'):
        m = ROW_RE.match(line.rstrip())
        if m:
            out.append((m[1], m[2].strip(), float(m[3]), m[4].strip(), m[5].strip()))
    return out


def certified_steps():
    """{step: the sentence in CERTIFICATE.md that certifies it} - read, never counted by hand."""
    text = open(CERT, encoding='utf-8').read() if os.path.exists(CERT) else ''
    out = {}
    for m in re.finditer(r'\*\*([FR]\d+[ab]?) is Verified by this run\.\*\*', text):
        out[m.group(1)] = m.group(0)
    return out


def main():
    rows = steps()
    total = sum(r[2] for r in rows)
    cert = certified_steps()
    marked = [r for r in rows if r[4] not in ('-', '')]
    out = ['# KeyPort progress', '',
           'Updated: ' + datetime.date.today().isoformat(), '',
           '**This file is not the bar.** No percentage is printed, because none can be computed yet: the bar is per',
           'criterion, and the reader that joins a row\'s declared criteria to a certifying run\'s ledger is not wired.',
           'Until it is, this file names what is true and lists what is claimed.', '',
           'The denominator: %d steps in `ROADMAP.md`\'s table, summing to %s.' % (len(rows), total), '']
    if cert:
        for s, why in sorted(cert.items()):
            w = next((r[2] for r in rows if r[0] == s), None)
            out.append('- Certified by a certifying run: **%s**, weight %s of %s (%.1f%% of the bar). %s'
                       % (s, w, total, 100.0 * w / total if w else 0.0, why))
    else:
        out.append('- Certified by a certifying run: none - `tools/qa/CERTIFICATE.md` certifies no step.')
    out += ['', 'Claimed and not re-earned (%d steps, %s points): %s'
            % (len(marked), round(sum(r[2] for r in marked), 1), ', '.join(r[0] for r in marked) or 'none'),
            '',
            'Those marks cite runs from 2026-11-29 and 2026-12-04 on a tree that no longer exists. They are listed so a',
            'reader sees them and counted nowhere: re-earning one means a certifying run on the current build whose rows',
            'assert every criterion the step declares.', '']
    # THE NOTES BELOW THE GENERATED BLOCK ARE HAND-WRITTEN AND ARE KEPT: this script used to overwrite them.
    tail = []
    if os.path.exists(PROGRESS):
        keep = False
        for line in open(PROGRESS, encoding='utf-8').read().splitlines():
            if line.startswith('kp-'):
                keep = True
            if keep:
                tail.append(line)
    body = out + ([''] + tail if tail else [''])
    open(PROGRESS, 'w', encoding='utf-8').write('\n'.join(body).rstrip() + '\n')
    print('\n'.join(out))


if __name__ == '__main__':
    main()
