#!/usr/bin/env python3
"""Every control-matrix leg must have a subject: a script that exists, rows that script really declares.

WHY THIS EXISTS
  tools/qa/control_matrix.py carried a leg whose script was not in the tree at all:
  ('r03_tab_rows.sh', '', '', '', 'kp-r03-tab-rows', 'rows:R03-TABRENAME=PASS,...'). There is no r03 script anywhere,
  so the leg could not run, and its four named rows - three PASS, one MANUAL - were coverage the matrix claimed and
  nothing produced. The matrix's own check() validates what a leg SAYS (the expect parses, a mutation leg names a
  FAIL) and never looks at whether the thing it is about exists.

  A leg that names a missing subject is the exact defect the whole row-counting exercise was about: a number that
  reads like coverage with nothing behind it. So this checks the two things a leg cannot state for itself:
    1. the script the leg names is in the tree, and a mutation leg's patch is in the tree,
    2. every row id a named-form leg states is declared BY THAT SCRIPT.

  Instance-scoped entries are checked too. A leg written for another instance is skipped at dispatch, which is
  exactly how the r03 leg stayed invisible: skipping means it never ran, not that it is somebody else's problem.

Usage:
  control_legs_check.py            check the real matrix, exit 1 on any defect
  control_legs_check.py --self-test   fixtures with known answers
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import control_matrix as cm  # noqa: E402
import doc_rows_check as d  # noqa: E402  one reader of a declaration, not two

ROWS = re.compile(r'^rows:(.*)$')


def named_ids(spec):
    """The row ids a named-form expect states, in order. Raises ValueError on a form it cannot read."""
    m = ROWS.match(spec)
    if not m:
        return []
    out = []
    for part in m.group(1).split(','):
        if '=' not in part:
            raise ValueError('%r is not ID=STATUS' % part)
        rid = part.split('=')[0].strip()
        if not rid:
            raise ValueError('an empty row id in %r' % part)
        out.append(rid)
    return out


def check(entries, exists, declared, applies=None):
    """Defects as sentences. exists(path)->bool, declared(script)->set of ids that script declares,
    applies(path)->None when the patch still applies to this tree, or the reason it does not."""
    bad = []
    for s, p, g, w, r, x in entries:
        leg = '%s (%s%s)' % (s, p or 'no mutation', ', instance %s' % r if r else '')
        if not exists(s):
            bad.append('%s names a script that is not in the tree' % leg)
            continue
        if p and not exists(p):
            bad.append('%s names a mutation patch that is not in the tree' % leg)
        elif p and applies is not None:
            # A PATCH IN THE TREE IS NOT A PATCH THAT APPLIES. bracket-off-target.patch sat in tools/qa/mutations
            # against a jumpTarget that has since been rewritten, so its first dispatch died at "patch does not apply"
            # and the leg never ran a row - 40 minutes of runner to discover a context line. Nothing checked this: the
            # rule above stops at whether the file exists.
            why = applies(p)
            if why:
                bad.append('%s names a mutation patch that no longer applies to this tree: %s' % (leg, why))
        try:
            ids = named_ids(x or '')
        except ValueError as e:
            bad.append('%s states an expect this check cannot read: %s' % (leg, e))
            continue
        have = declared(s)
        for rid in ids:
            if rid.endswith('*'):
                if not any(k.startswith(rid[:-1]) for k in have):
                    bad.append('%s names %s and %s declares no row with that prefix' % (leg, rid, s))
                continue
            if rid not in have:
                bad.append('%s names %s, which %s does not declare' % (leg, rid, s))
    return bad


def self_test():
    ok = fail = 0

    def ck(name, want, got):
        nonlocal ok, fail
        if want == got:
            print('  ok   %s (%s)' % (name, got))
            ok += 1
        else:
            print('  FAIL %s (want %s, got %s)' % (name, want, got))
            fail += 1

    def declared(script):
        return {'A1', 'A2'} if script == 'a.sh' else set()

    exists = lambda p: p in ('a.sh', 'tools/qa/mutations/x.patch')
    ck('a leg with a real script and real rows', 0,
       len(check([('a.sh', '', '', '', '', 'rows:A1=PASS,A2=MANUAL')], exists, declared)))
    ck('a leg naming a script that does not exist', 1,
       len(check([('gone.sh', '', '', '', '', 'rows:A1=PASS')], exists, declared)))
    ck('a leg naming a row its script does not declare', 1,
       len(check([('a.sh', '', '', '', '', 'rows:A1=PASS,B9=FAIL')], exists, declared)))
    ck('a leg naming a missing mutation patch', 1,
       len(check([('a.sh', 'tools/qa/mutations/nope.patch', '', '', '', 'green:1')], exists, declared)))
    ck('an instance-scoped leg is checked too', 1,
       len(check([('gone.sh', '', '', '', 'kp-old', 'rows:A1=PASS')], exists, declared)))
    ck('a prefix names a family', 0,
       len(check([('a.sh', '', '', '', '', 'rows:A*=PASS')], exists, declared)))
    applies_ok = lambda p: None
    applies_bad = lambda p: 'error: patch failed: app/X.kt:93'
    ck('a patch that still applies is clean', 0,
       len(check([('a.sh', 'tools/qa/mutations/x.patch', 'G=1', '', '', 'red:1')], exists, declared, applies_ok)))
    ck('a patch that no longer applies is a defect, named', 1,
       len(check([('a.sh', 'tools/qa/mutations/x.patch', 'G=1', '', '', 'red:1')], exists, declared, applies_bad)))
    print('self-test: %d passed, %d failed' % (ok, fail))
    return 0 if fail == 0 else 1


def main():
    rows, _, _ = d.script_rows(HERE)
    by_script = {}
    for rid, decls in rows.items():
        for decl in decls:
            by_script.setdefault(decl['script'], set()).add(rid)

    def exists(path):
        # A script is named relative to tools/qa; a mutation patch is named relative to the repo root.
        return (os.path.exists(os.path.join(HERE, path))
                or os.path.exists(os.path.join(HERE, '..', '..', path)))

    def declared(script):
        return by_script.get(script, set())

    def applies(path):
        """None when the patch applies to this tree, else git's own first complaint."""
        root = os.path.dirname(os.path.dirname(HERE))
        r = subprocess.run(['git', '-C', root, 'apply', '--check', path],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode == 0:
            return None
        out = [l for l in r.stdout.decode('utf-8', 'replace').splitlines() if l.strip()]
        return out[0] if out else 'git apply --check failed with no output'

    bad = check(cm.entries(), exists, declared, applies)
    for b in bad:
        print('  ' + b)
    if bad:
        print('control legs: %d defect(s) in %d entries' % (len(bad), len(cm.entries())))
        return 1
    # THE POPULATION, PRINTED, BECAUSE THIS CHECK ONLY COVERS WHAT A LEG NAMES. A patch no entry names is not checked
    # for freshness here - there is no leg to break, and the first thing to notice it would be whoever writes that leg.
    # Counting them is the difference between "every leg is sound" and "every leg is sound, and 20 patches are nobody's".
    named = set(p for _s, p, _g, _w, _r, _x in cm.entries() if p)
    mdir = os.path.join(HERE, 'mutations')
    on_disk = set('tools/qa/mutations/' + n for n in os.listdir(mdir) if n.endswith('.patch')) if os.path.isdir(mdir) else set()
    unnamed = sorted(on_disk - named)
    print('control legs: %d entries, every subject present, every named row declared by it, and every named patch still '
          'applies' % len(cm.entries()))
    print('control legs: %d patch(es) in tools/qa/mutations and %d named by no leg, so not checked for freshness here'
          % (len(on_disk), len(unnamed)))
    if unnamed:
        print('  unnamed: ' + ', '.join(os.path.basename(x) for x in unnamed))
    return 0


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    sys.exit(main())
