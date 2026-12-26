#!/usr/bin/env python3
"""Rewrite, at the end of a run, every row whose evidence cites a file the run never wrote.

WHY THIS IS A SWEEP AND NOT A WRITER GATE. lib/row_evidence.inc.sh already says a row may not stand on a file this run
never wrote, and row_cells' res/resn/resm apply it - but 54 of the 100 writers that append to results.md are local
copies in their own scripts and never call it. Wiring each copy is 54 edits with 54 chances to change a row's shape; the
ledger they all write is one file with one shape. So the rule is applied once, to the ledger, at the end of the run: a
row that cites what the run did not produce stops being a PASS or a FAIL and becomes NO-SIGNAL naming the name.

WHAT COUNTS AS A CITATION. A bare name with an artifact extension, as evidence_token_check reads them. A token with a
slash is a device path or a path inside the app and is skipped; a token that exists anywhere under the repository root is
a source file and is skipped; a token that exists in the run's output directory and is non-empty is the claim the row
makes and passes. Only a bare artifact name that is neither - a name nothing in this run wrote - is a citation of bytes
that are not there.

WHAT IT DOES NOT DO. It does not delete or reorder rows, and it does not touch a row that already says NO-SIGNAL: the
reason is appended to that row's cell and its verdict is left as it is. Every rewrite is printed, so a run's log says
which rows were rewritten and why, and the count is printed even when it is zero.

USAGE  row_evidence_sweep.py --results OUT/results.md --out OUT [--repo-root .] [--check]
       --check reports what it would rewrite and exits 1 if anything would be, without writing.
"""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ARTIFACT_RE = re.compile(r'(?<![\w./-])([A-Za-z0-9_][A-Za-z0-9_.-]*\.(?:png|xml|txt|json|log|md|py|apk|sh))(?![\w-])')
# A NAME THE CELL USES AS A VERB IS NOT A CITATION. Cells say "read pty0.xml" (a citation) and also "the saved file
# .py" in prose; the extension list above is what keeps the second kind out, and this list keeps out the words that end
# in one of those extensions but name a language rather than a file.
NOT_A_FILE = {'a.py', 'b.py', 'c.py', 'sp.py', 'notes.txt'}


def repo_names(root):
    names = set()
    for _dirpath, _dirs, files in os.walk(root):
        for f in files:
            names.add(f)
    return names


def cells(line):
    return [c.strip() for c in line.strip().strip('|').split('|')]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--results', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--repo-root', default='.')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args(argv)
    if not os.path.isfile(a.results):
        print('row evidence sweep: %s is not there, so no row was read and this is not a clean result' % a.results,
              file=sys.stderr)
        return 2
    produced = set()
    for f in os.listdir(a.out):
        p = os.path.join(a.out, f)
        try:
            if os.path.getsize(p) > 0:
                produced.add(f)
        except OSError:
            continue
    in_repo = repo_names(a.repo_root)
    lines = open(a.results, encoding='utf-8', errors='ignore').read().split('\n')
    out, rewritten = [], 0
    for line in lines:
        if not line.startswith('|'):
            out.append(line)
            continue
        c = cells(line)
        if len(c) < 4 or c[0].lower() in ('step', 'id') or set(c[0]) <= set('-: '):
            out.append(line)
            continue
        evidence, verdict = c[3], c[2]
        missing, empty = [], []
        for tok in ARTIFACT_RE.findall(evidence):
            if '/' in tok or tok in NOT_A_FILE:
                continue
            if tok in produced or tok in in_repo:
                continue
            if os.path.exists(os.path.join(a.out, tok)):
                empty.append(tok)   # written, and zero bytes: a name that is there is not evidence of anything
                continue
            missing.append(tok)
        # A ROW THAT ALREADY SAYS NO-SIGNAL IS ALREADY SAYING THIS. The abstention shape is MANUAL with NO-SIGNAL in the
        # cell, so both cells are read: rewriting one would bury the row's own sentence under this one's.
        if not (missing or empty) or 'NO-SIGNAL' in verdict.upper() or 'NO-SIGNAL' in evidence.upper():
            out.append(line)
            continue
        rewritten += 1
        said = []
        if missing:
            said.append('cites %s and this run wrote no such file in %s' % (', '.join(sorted(set(missing))), a.out))
        if empty:
            said.append('cites %s, which this run wrote empty' % ', '.join(sorted(set(empty))))
        note = ('NO-SIGNAL: this row %s, so the verdict it carried was not read from the bytes it names; its own cell '
                'said: %s' % (' and '.join(said), evidence))
        print('rewrote %s: %s' % (c[0], '; '.join(said)))
        out.append('| %s | %s | NO-SIGNAL | %s |' % (c[0], c[1], note.replace('|', '/')))
    if a.check:
        print('row evidence sweep: %d row(s) would be rewritten in %s' % (rewritten, a.results))
        return 1 if rewritten else 0
    if rewritten:
        open(a.results, 'w', encoding='utf-8').write('\n'.join(out))
    print('row evidence sweep: %d row(s) rewritten in %s' % (rewritten, a.results))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
