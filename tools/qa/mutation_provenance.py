#!/usr/bin/env python3
"""Say, from the tree the build will see, that a mutation patch is in it.

WHY THIS EXISTS
  A mutation leg proves a row can go red on the defect the mutation introduces. That proof has a precondition nobody was
  checking in the log: the build actually carries the mutated code. "git apply said the patch applied cleanly" is a
  statement about the diff, not about the tree gradle compiles, and run 47741286641 showed the gap: rename-half's patch
  applied at 03:17:33 and :app:compileDebugKotlin ran at 03:18:53, yet PY4 saved a fully renamed 236-byte file where
  `applyEdits(text, edits.take(1))` must leave greet x2 and welcome x1 in 232. The log could not say whether the build
  carried the mutation, so the leg's numbers could not be written either way.

  So every mutation leg prints, before the build and from the working tree, the sha256 of each file the patch touches
  and one grep per line the patch adds. A build whose log lacks that line does not prove anything about its mutation.

WHAT IT CHECKS
  For each file in the patch: the file is on this tree, its sha256, and every line the patch adds is present in it. The
  lines the patch removes are printed but not required to be absent, because a short removed line can legitimately occur
  elsewhere in the same file and a false red here would teach people to ignore the check.

  Exit 0 when every added construct is in the tree, 1 when one is not (the patch says one thing and the tree another),
  2 when the patch could not be read at all - a check that reached nothing is not a pass.

USAGE
  python3 tools/qa/mutation_provenance.py tools/qa/mutations/rename-half.patch
  python3 tools/qa/mutation_provenance.py --self-test
"""
import hashlib
import os
import re
import sys
import tempfile

FILE_RE = re.compile(r'^\+\+\+ b/(.+)$')


def parse(patch_text):
    """{path: {'added': [lines], 'removed': [lines]}} from a unified diff."""
    files, cur = {}, None
    for line in patch_text.splitlines():
        m = FILE_RE.match(line)
        if m:
            cur = m.group(1).strip()
            files.setdefault(cur, {'added': [], 'removed': []})
            continue
        if cur is None:
            continue
        if line.startswith('+++') or line.startswith('---'):
            continue
        if line.startswith('+'):
            files[cur]['added'].append(line[1:])
        elif line.startswith('-'):
            files[cur]['removed'].append(line[1:])
    return files


def check(patch_path, root='.'):
    try:
        text = open(patch_path, encoding='utf-8', errors='replace').read()
    except OSError as e:
        print('mutation provenance: cannot read %s: %s' % (patch_path, e))
        return 2
    files = parse(text)
    if not files:
        print('mutation provenance: %s carries no file diff this reader could see' % patch_path)
        return 2
    print('mutation provenance: %s' % patch_path)
    missing = 0
    for path, hunks in sorted(files.items()):
        full = os.path.join(root, path)
        if not os.path.exists(full):
            print('  %s MISSING from this tree, and the patch edits it' % path)
            missing += 1
            continue
        blob = open(full, 'rb').read()
        body = blob.decode('utf-8', 'replace')
        # whole lines, not substrings: a removed line is gone when no line of the file equals it. Matching substrings
        # makes `fun apply(text: String) = text` look present in `... = text.take(1)`, which is a false red.
        lines = set(l.rstrip() for l in body.splitlines())
        print('  %s sha256 %s (%d bytes)' % (path, hashlib.sha256(blob).hexdigest(), len(blob)))
        added = [a for a in hunks['added'] if a.strip()]
        present = [a for a in added if a.rstrip() in lines]
        print('    %d added construct(s), %d present' % (len(added), len(present)))
        for a in added:
            mark = 'in tree' if a.rstrip() in lines else 'NOT IN TREE'
            print('    [%s] + %s' % (mark, a.strip()[:150]))
            if mark == 'NOT IN TREE':
                missing += 1
        for r in hunks['removed']:
            if not r.strip():
                continue
            gone = r.rstrip() not in lines
            print('    [gone %s] - %s' % ('yes' if gone else 'STILL HERE', r.strip()[:150]))
            # A removed line that is still in the tree means the build carries the old code as well as the new, which is
            # the direction that silently disarms a mutation. Lines too short to be distinctive are printed and not
            # counted: `}` or `return t` can legitimately occur elsewhere in the same file, and a false red here would
            # teach people to ignore the check.
            if not gone and len(r.strip()) >= 8:
                missing += 1
    if missing:
        print('mutation provenance: %d construct(s) disagree with this tree - one the patch adds is absent, or one it '
              'removes is still here; either way the build does not carry the mutation the leg claims' % missing)
        return 1
    print('mutation provenance: the tree carries every construct the patch adds')
    return 0


def selftest():
    cases = []
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, 'app'))
        src = os.path.join(d, 'app', 'Feature.kt')
        # the green case is the tree AFTER the patch: this tool runs on the applied tree, so an unpatched tree must red
        open(src, 'w').write('fun apply(text: String) = text.take(1)\n')
        patch = os.path.join(d, 'm.patch')
        open(patch, 'w').write('--- a/app/Feature.kt\n+++ b/app/Feature.kt\n@@ -1 +1 @@\n'
                               '-fun apply(text: String) = text\n'
                               '+fun apply(text: String) = text.take(1)\n')
        cases.append(('a construct the patch adds and the applied tree carries is green', check(patch, d) == 0))
        open(src, 'w').write('fun apply(text: String) = text\n')
        cases.append(('a patch whose added line the tree does not carry is red', check(patch, d) == 1))
        # a tree that carries BOTH the new line and the old one: the patch applied and the old code survived
        open(src, 'w').write('fun apply(text: String) = text\nfun apply2(text: String) = text.take(1)\n')
        cases.append(('a removed line still in the tree is red, not a warning', check(patch, d) == 1))
        os.remove(src)
        cases.append(('a file the patch edits and the tree lacks is red', check(patch, d) == 1))
        cases.append(('a patch that cannot be read is not a pass', check(os.path.join(d, 'nope.patch'), d) == 2))
        open(os.path.join(d, 'empty.patch'), 'w').write('not a diff\n')
        cases.append(('a patch with no file diff is not a pass', check(os.path.join(d, 'empty.patch'), d) == 2))

    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('mutation provenance self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    args = sys.argv[1:]
    if '--self-test' in args:
        sys.exit(selftest())
    if not args:
        print('usage: mutation_provenance.py PATCH... | --self-test')
        sys.exit(2)
    rc = 0
    for p in args:
        rc = max(rc, check(p))
    sys.exit(rc)
