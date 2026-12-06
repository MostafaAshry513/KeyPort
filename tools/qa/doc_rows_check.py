#!/usr/bin/env python3
"""Check the QA matrix and the QA scripts against each other, in both directions.

Three shapes of the same disease, all of them ending in someone reading a report and believing something is
covered:
  - a script nobody dispatches (it emits no result and nothing reports its absence),
  - a row whose assertion measures a signal that does not exist (it passes on nothing),
  - a doc that names a row nobody wrote (this tool's first direction).
The first two need a device and a human. The third is static, and so is its mirror: a row that exists in a
script and appears in no document, which is how a written check stays invisible.

Direction 1 (doc -> scripts): every row id named in the matrix must be declared by some script. A doc id with
no declaration is a FAIL, not a warning: QA_MATRIX.md claimed "F19 x2" for a byte-exact save while no F19 row
existed anywhere in the tree.
Direction 2 (scripts -> doc/inventory): every row a script declares must be named by the matrix or by the
census inventory. Without this direction the rows that do exist stay invisible, which is the same failure with
the opposite sign.

Usage:
  doc_rows_check.py [--doc FILE]... [--scripts DIR] [--inventory FILE] [--direction both|doc|rows] [--json]
Exit code: 0 when both directions are clean, 1 when either is not, 2 on a usage error.

What it cannot see: whether a declared row is reachable (dispatched by a workflow), whether its assertion can
fail, or whether it ever ran. It compares names, nothing else, and says so on every run.
"""
import argparse, json, os, re, sys

ID = re.compile(r'^[A-Z][A-Za-z0-9]*(?:[-_][A-Za-z0-9]+)*$')
# A row is often declared mid-line: `SIG=$(...); res F16 "..."`, or guarded by `want X && res X "..."`.
# Anchoring at the start of the line missed 465 of the 975 declarations in this tree.
DECL = re.compile(r'(?<![A-Za-z0-9_.$-])(?:res|resm|row)\s+([A-Za-z0-9_.\-]+)')
NOT_IDS = {'NONE', 'MANUAL', 'PASS', 'FAIL', 'MOVED', 'TODO', 'TBD', 'NA'}


def is_id(tok):
    tok = tok.strip().strip('`*')
    if not tok or tok in NOT_IDS or len(tok) < 2:
        return None
    if not ID.match(tok):
        return None
    if not any(c.isupper() for c in tok):
        return None
    if re.search(r'\.(ya?ml|sh|py|md|kt|json)$', tok):
        return None
    return tok


def expand(tok):
    """TV1-TV3 -> TV1, TV2, TV3; anything else -> itself."""
    tok = tok.strip().strip('`*')
    m = re.match(r'^([A-Za-z]+)(\d+)-([A-Za-z]+)(\d+)$', tok)
    if m and m.group(1) == m.group(3):
        a, b = int(m.group(2)), int(m.group(4))
        width = len(m.group(2)) if m.group(2).startswith('0') else 0   # EF01-EF03 keeps its padding
        if 0 <= b - a <= 20:
            return ['%s%0*d' % (m.group(1), width, i) if width else '%s%d' % (m.group(1), i)
                    for i in range(a, b + 1)]
    return [tok]


def doc_ids(path):
    out = {}
    for ln, line in enumerate(open(path, errors='ignore'), 1):
        s = line.strip()
        if not s.startswith('|'):
            continue
        cells = [c.strip() for c in s.strip('|').split('|')]
        if len(cells) < 3:
            continue
        checks = cells[-1]
        if checks.lower() in ('checks', '') or set(checks) <= set('-: '):
            continue
        checks = re.sub(r'\([^)]*\)', ' ', checks)          # (f19_rows.sh) is a note, not an id
        for part in re.split(r'[,+/]| and | or ', checks):
            for piece in part.split():
                for t in expand(piece):
                    t = t.rstrip(':')
                    i = is_id(t)
                    if i:
                        out.setdefault(i, []).append((os.path.basename(path), ln))
    return out


def script_ids(root):
    out = {}
    for dirpath, _, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith('.sh'):
                continue
            p = os.path.join(dirpath, f)
            for ln, line in enumerate(open(p, errors='ignore'), 1):
                for m in DECL.finditer(line):
                    head = line[:m.start()]
                    if '#' in head and head.count('"') % 2 == 0:   # a commented-out declaration is not a row
                        continue
                    arg = m.group(1)
                    if arg.startswith('"') or arg.startswith('$') or arg in ('"$1"',):
                        continue
                    i = is_id(arg)
                    if i:
                        out.setdefault(i, []).append('%s:%d' % (os.path.relpath(p, root), ln))
    return out


def inventory_ids(path):
    if not path or not os.path.exists(path):
        return {}
    out = {}
    for ln, line in enumerate(open(path, errors='ignore'), 1):
        for piece in re.split(r'[\s,;|]+', line):
            i = is_id(piece)
            if i:
                out.setdefault(i, []).append('%s:%d' % (path, ln))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--doc', action='append', default=[])
    ap.add_argument('--scripts', default='.')
    ap.add_argument('--inventory', default='')
    ap.add_argument('--direction', default='both', choices=['both', 'doc', 'rows'])
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--quiet', action='store_true')
    a = ap.parse_args()
    docs = a.doc or ['QA_MATRIX.md']
    doc, per_doc = {}, {}
    for d in docs:
        if not os.path.exists(d):
            print('missing doc: ' + d); return 2
        got = doc_ids(d)
        per_doc[d] = got
        for k, v in got.items():
            doc.setdefault(k, []).extend(v)
    rows = script_ids(a.scripts)
    inv = inventory_ids(a.inventory)
    # A doc id is also satisfied by a row that extends it: the matrix names T03, the script declares
    # T03-VISUAL. Without this the tool reports naming differences as missing rows and becomes noise, and
    # noise is how a real miss (F19, which had no row at all) gets ignored.
    def covered_by(k, table):
        return k in table or any(r.startswith(k + '-') for r in table)
    missing_in_scripts = sorted(k for k in doc if not covered_by(k, rows))
    unlisted = sorted(k for k in rows if not covered_by(k, doc) and not covered_by(k, inv))
    res = {
        'doc_ids': len(doc), 'script_rows': len(rows), 'inventory_ids': len(inv),
        'doc_ids_with_no_row': missing_in_scripts, 'rows_in_no_doc': unlisted,
    }
    if a.json:
        print(json.dumps(res, indent=1)); 
    else:
        if not a.quiet:
            print('doc: %d ids, scripts: %d rows, inventory: %d ids' % (len(doc), len(rows), len(inv)))
        if a.direction in ('both', 'doc'):
            print('doc ids with no row in any script: %d' % len(missing_in_scripts))
            for k in missing_in_scripts:
                print('  %-22s %s' % (k, ', '.join('%s:%d' % x for x in doc[k][:3])))
        if a.direction in ('both', 'rows'):
            print('script rows named in no doc%s: %d' % ('' if inv else ' and no inventory', len(unlisted)))
            for k in unlisted:
                print('  %-22s %s' % (k, ', '.join(rows[k][:2])))
        print('note: names only. Reachability, whether a row can fail, and whether it ever ran are not checked here.')
    bad = 0
    if a.direction in ('both', 'doc') and missing_in_scripts: bad = 1
    if a.direction in ('both', 'rows') and unlisted: bad = 1
    return bad


if __name__ == '__main__':
    sys.exit(main())
