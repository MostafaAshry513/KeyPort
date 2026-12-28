#!/usr/bin/env python3
"""A function that delegates to another and can be delegated back to, with no base case.

WHY THIS EXISTS. On 2026-12-27 the pairwise matrix workflow died with SIGSEGV and exit 139 after device setup and before
its first case - six consecutive failures over six days that read as a flaky red test. The cause was two functions in
lib/dump.inc.sh: dump() called dump_to() when DUMP_SOURCE=file, and dump_to() was written as `dump "$@" >/dev/null`. dump
calls dump_to calls dump, with no base case; bash exhausted its descriptors and stack and was killed by SIGSEGV. Fixed in
that lib by making dump_to the implementation and dump a one-way wrapper.

THIS CHECK KEEPS THE CLASS EMPTY. It walks every shell file under tools/qa, extracts each function's body, and reports
every pair where A's body calls B and B's body calls A, in the same file.

THE KNOWN PAIR IS IN THE POPULATION, NOT BESIDE IT. lib/dump_source_selftest.sh plants the old mutual shape on purpose as
its CONTROL case - the case that requires the real dump_to to be one-way. So the scanner MUST find that pair, and a run
that does not find it is a red: a control that has been deleted reads exactly like a control that passed, and a scanner
that cannot find the known case cannot report the absence of any other.

SCOPE, PRINTED EVERY RUN: intra-file only. A cycle that runs through a library into a row script and back is NOT covered,
and the line says so rather than letting a green read as a broader claim.

USAGE
  mutual_recursion_check.py            check the tree; exit 1 on an undeclared pair or a missing control
  mutual_recursion_check.py --self-test  prove the three verdicts red and green on fixtures
"""
import glob
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

# THE CONTROL: the pair the fixture in this file plants on purpose. It must be found on every run.
KNOWN = {('tools/qa/lib/dump_source_selftest.sh', 'dump', 'dump_to')}

DEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')
SEP = re.compile(r'(?:^|[;|&({])\s*([A-Za-z_][A-Za-z0-9_]*)')
KEYWORDS = re.compile(r'\b(then|do|else|elif|if|while|until|fi|done)\b')


def definitions(root):
    """{(relpath, function): body text} for every shell function under tools/qa."""
    out = {}
    for p in glob.glob(os.path.join(root, 'tools', 'qa', '**', '*.sh'), recursive=True):
        rel = os.path.relpath(p, root).replace(os.sep, '/')
        try:
            lines = open(p, encoding='utf-8', errors='replace').read().split('\n')
        except OSError:
            continue
        i = 0
        while i < len(lines):
            m = DEF.match(lines[i])
            if not m:
                i += 1
                continue
            fn, depth, body, j = m.group(1), 0, [], i
            while j < len(lines):
                body.append(lines[j])
                depth += lines[j].count('{') - lines[j].count('}')
                if depth <= 0 and j >= i:
                    break
                j += 1
            out[(rel, fn)] = '\n'.join(body)
            i = j + 1
    return out


def calls(body, self_name, names):
    """The functions this body calls, in command position.

    KEYWORDS ARE SEPARATORS, NOT CALLEES. `; then dump_to` must yield dump_to: reading `then` as the callee is how the
    first version of this scanner missed the one pair it was written for.
    """
    out = set()
    for line in body.split('\n'):
        s = re.sub(r'^\s*[A-Za-z_][A-Za-z0-9_]*\s*\(\)\s*\{', '', line)
        if not s.strip() or s.lstrip().startswith('#'):
            continue
        s = KEYWORDS.sub(';', s)
        for m in SEP.finditer(s):
            n = m.group(1)
            if n in names and n != self_name:
                out.add(n)
    return out


def pairs(root):
    """[(file, a, b)] - one entry per mutual pair, sorted, with a < b."""
    defs = definitions(root)
    names = {fn for (_f, fn) in defs}
    edges = {(p, fn): calls(b, fn, names) for (p, fn), b in defs.items()}
    found, seen = [], set()
    for (p, a), cs in edges.items():
        for b in cs:
            if (p, b) in edges and a in edges[(p, b)]:
                k = (p,) + tuple(sorted([a, b]))
                if k not in seen:
                    seen.add(k)
                    found.append(k)
    return sorted(found)


def judge(found, known):
    """(undeclared pairs, known pairs that are missing)."""
    got = set(found)
    return sorted(got - known), sorted(known - got)


def report(root=ROOT, known=None, stream=sys.stdout):
    known = KNOWN if known is None else known
    found = pairs(root)
    new, missing = judge(found, known)
    for p, a, b in new:
        print('  NEW    %s  %s() and %s() call each other, in one file, with no base case between them' % (p, a, b),
              file=stream)
    for p, a, b in missing:
        print('  MISSING %s  %s() and %s() are the known pair and were NOT found: the control this check is proved by has '
              'been deleted or moved, and a check that cannot find its known case reports nothing about the rest' % (p, a, b),
              file=stream)
    print('mutual recursion: %d pair(s) in %d shell file(s); %d undeclared, %d known pair(s) missing'
          % (len(found), len({p for p, _a, _b in found}) if found else 0, len(new), len(missing)), file=stream)
    print('mutual recursion: SCOPE - intra-file only. A cycle that runs through a library into a row script and back is '
          'not covered by this check.', file=stream)
    return 1 if (new or missing) else 0


def self_test():
    bad = 0

    def ok(cond, label):
        nonlocal bad
        print(('  ok   ' if cond else '  FAIL ') + label)
        bad += 0 if cond else 1

    d = tempfile.mkdtemp()
    qa = os.path.join(d, 'tools', 'qa')
    os.makedirs(qa)
    # A ONE-LINE DELEGATION AND ITS CALLER, which is the shape that bit: one body written on a single line, the call to it
    # sitting after `then` rather than after a semicolon.
    open(os.path.join(qa, 'a.sh'), 'w').write(
        'a() { if [ -n "$X" ]; then b "$@"; return; fi; }\nb() { a "$@" >/dev/null; }\n')
    open(os.path.join(qa, 'clean.sh'), 'w').write('c() { echo c; }\nd() { c; }\n')
    found = pairs(d)
    ok(found == [('tools/qa/a.sh', 'a', 'b')], 'a one-line delegation pair is found (%r)' % (found,))
    new, missing = judge(found, set())
    ok(len(new) == 1 and not missing, 'an undeclared pair is a red')
    new, missing = judge(found, {('tools/qa/a.sh', 'a', 'b')})
    ok(not new and not missing, 'a declared pair is green')
    ok(report(d, {('tools/qa/a.sh', 'a', 'b')}, open(os.devnull, 'w')) == 0, 'the report is 0 on a declared pair')
    ok(report(d, set(), open(os.devnull, 'w')) == 1, 'the report is 1 on an undeclared pair')
    # THE CONTROL CANNOT BE SILENTLY LOST: the known pair deleted from the tree is a red, not a quiet pass.
    open(os.path.join(qa, 'a.sh'), 'w').write('c() { echo c; }\n')
    new, missing = judge(pairs(d), {('tools/qa/a.sh', 'a', 'b')})
    ok(not new and len(missing) == 1, 'a known pair that is no longer in the tree reds as MISSING')
    print('mutual_recursion_check self-test: %d case(s), %d failed' % (6, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    return report()


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
