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
    for path in sorted(glob.glob(os.path.join(root, '*.sh')) + glob.glob(os.path.join(root, 'lib', '*.sh'))):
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
    print('crashed() defined in %d file(s); shared reader in %s' % (len(defs), OWNER))
    if not bad:
        print('anr reader: one definition, no copy outside the baseline')
        return 0
    for rel, why in bad:
        print('%s: %s' % (rel, why))
    print('anr reader: %d finding(s)' % len(bad))
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
