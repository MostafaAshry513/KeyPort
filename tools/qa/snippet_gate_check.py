#!/usr/bin/env python3
"""Every publisher of the snippet pack is behind the gate, and the checker finds the population itself.

WHY. Three classes publish snippet rows - PythonCompletion.kt, RemoteCompletion.kt and SnippetLanguage.kt - and the third
went a week without the after-dot gate the first two got, because nothing looked for CALL SITES. A fix applied to the sites
somebody remembered is the same defect as a check that runs only where somebody remembers to run it: the next site is
written by somebody who never saw the first fix, and nothing says so.

WHAT IT FINDS. Its own population: every call site of publishSnippetRows( and of SnippetEngine.publishPlan( under the app
source, found by walking the tree, with the count printed every run so "0 findings" can never stand in for "0 of 0". The
definition of publishSnippetRows in SnippetPublish.kt is excluded by name and with the reason printed - a definition is not
a call site.

WHAT IT ASKS OF EACH SITE. That the call is inside a branch that consults the gate, snippetsAllowedFor(memberAccess) -
the predicate the app actually has (PythonCompletion.kt:200 defines it as `!memberAccess`, :149 uses it to drop the snippet
plan after a dot, and the comment above it records the run that produced it: typing o, s, . logged jedi items 6 then 1 then
0, and the popup after `os.` carried 12 snippets instead of the object's members). THIS CHECK WAS WRITTEN AGAINST
`SnippetGate.wanted`, a name that has never been in the tree, so on a real tree it could only ever answer NO-SIGNAL.
Repointed at the real predicate it names four call sites that publish snippet rows with no after-dot check at all
(RemoteCompletion.kt:61 and :98, SnippetLanguage.kt:35 and :36) - a finding about the app, not about the checker.

The search is the enclosing function body from its declaration to the call: a guard anywhere in that span counts, because a
guard hoisted to the top of the function is the shape the fix takes, and a call above the guard is the defect.

THREE VERDICTS, NOT TWO. 0 when the gate exists and every site is behind it; 1 when the gate exists and a site is not,
naming each; 2 when the gate does not exist in this tree at all - the population is real, the thing it is judged against is
not here yet, and calling that a pass would be a green over nothing.

USAGE
  python3 tools/qa/snippet_gate_check.py [--src app/src/main] [--self-test]
"""
import argparse
import os
import re
import sys

GATE = 'snippetsAllowedFor('
CALLS = (re.compile(r'\bpublishSnippetRows\s*\('), re.compile(r'\bSnippetEngine\.publishPlan\s*\('))
DEFN = re.compile(r'^\s*fun\s+publishSnippetRows\s*\(')
FUNC_START = re.compile(r'^\s{0,8}(?:private\s+|internal\s+|public\s+|override\s+|suspend\s+)*fun\s')


def kt_files(src):
    for dirpath, _dirs, files in os.walk(src):
        for f in sorted(files):
            if f.endswith('.kt'):
                yield os.path.join(dirpath, f)


def enclosing_start(lines, idx):
    """The index of the line that opens the function or block containing lines[idx]."""
    for i in range(idx, -1, -1):
        if FUNC_START.match(lines[i]):
            return i
    return 0


def scan(src):
    """([(path, line, call)], [(path, line, why)], population_count, gate_present)"""
    sites, excluded, gate_present = [], [], False
    for path in kt_files(src):
        lines = open(path, errors='ignore').read().split('\n')
        if any(GATE in l for l in lines):
            gate_present = True
        for i, line in enumerate(lines):
            if line.lstrip().startswith('//') or line.lstrip().startswith('*'):
                continue
            if DEFN.match(line):
                excluded.append((path, i + 1, 'the definition in SnippetPublish.kt is not a call site'))
                continue
            for pat in CALLS:
                if pat.search(line):
                    start = enclosing_start(lines, i)
                    guarded = any(GATE in l for l in lines[start:i + 1])
                    sites.append((path, i + 1, 'guarded' if guarded else 'unguarded'))
                    break
    return sites, excluded, len(sites), gate_present


def self_test():
    import tempfile
    cases = []
    def case(name, want, got):
        cases.append((name, want, got))

    def tree(files):
        d = tempfile.mkdtemp(prefix='snippet-gate-')
        for rel, body in files.items():
            p = os.path.join(d, rel)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'w').write(body)
        return d

    guarded = tree({
        'A.kt': 'class A {\n  fun f() {\n    if (!snippetsAllowedFor(memberAccess)) {\n      publishSnippetRows(publisher, n, rows)\n    }\n  }\n}\n'})
    # THE CASE THAT MATTERS IS A TREE WHERE THE GATE EXISTS AND ONE SITE DOES NOT CONSULT IT - that is what the third
    # publisher was for a week. A fixture with no gate anywhere would only exercise the NO-SIGNAL branch.
    unguarded = tree({
        'A.kt': 'class A {\n  fun f() {\n    if (!snippetsAllowedFor(memberAccess)) {\n      publishSnippetRows(publisher, n, rows)\n    }\n  }\n}\n',
        'B.kt': 'class B {\n  fun g() {\n    publishSnippetRows(publisher, n, rows)\n  }\n}\n'})
    absent = tree({
        'C.kt': 'class C {\n  fun h() {\n    publishSnippetRows(publisher, n, rows)\n  }\n}\n'})
    defn = tree({
        'SnippetPublish.kt': 'fun publishSnippetRows(\n  p: Publisher,\n) {\n}\n'})

    sites, excluded, n, present = scan(guarded)
    case('a guarded site is found and guarded', [(1, 'guarded')], [(len(sites), sites[0][2])])
    case('the gate is seen in the tree', True, present)
    sites, _e, n, present = scan(unguarded)
    case('the gate exists and one of two sites does not consult it', (2, True, 1),
         (len(sites), present, sum(1 for _p, _l, w in sites if w == 'unguarded')))
    sites, _e, n, present = scan(absent)
    case('a tree with no gate at all is named as such', False, present)
    _s, excluded, n, _p = scan(defn)
    case('the definition is excluded, not counted', (0, 1), (n, len(excluded)))

    # THE SABOTAGE: the same guarded fixture with the guard removed is the change that must turn the verdict. This is the
    # proof the checker can go red on a real unguarded site rather than on a case somebody added to a list.
    sabotaged = tree({
        'A.kt': 'class A {\n  fun f() {\n    publishSnippetRows(publisher, n, rows)\n  }\n}\n',
        'B.kt': 'class B {\n  fun g() {\n    if (!snippetsAllowedFor(memberAccess)) {\n      publishSnippetRows(publisher, n, rows)\n    }\n  }\n}\n'})
    sites, _e, _n, present = scan(sabotaged)
    case('removing the guard from the guarded fixture reds it', (True, 1),
         (present, sum(1 for _p, _l, w in sites if w == 'unguarded')))

    bad = [(n_, w, g) for n_, w, g in cases if w != g]
    for n_, w, g in bad:
        print('  FAIL %s (want %r, got %r)' % (n_, w, g))
    print('snippet gate check self-test: %d case(s), %d wrong' % (len(cases), len(bad)))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', default=os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(
        os.path.abspath(__file__)))), 'app', 'src', 'main'))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    sites, excluded, n, gate_present = scan(a.src)
    print('snippet gate check: %d call site(s) of publishSnippetRows/publishPlan under %s' % (n, a.src))
    for path, line, why in excluded:
        print('  EXCLUDED %s:%d - %s' % (os.path.basename(path), line, why))
    if not gate_present:
        print('  NO-SIGNAL: %s does not appear anywhere in this tree, so none of the %d site(s) can be judged against it'
              % (GATE, n))
        return 2
    bad = [(p, l) for p, l, why in sites if why == 'unguarded']
    for p, l in bad:
        print('  UNGUARDED %s:%d - a call site that does not consult %s in its enclosing function'
              % (os.path.basename(p), l, GATE))
    print('  %d guarded, %d unguarded' % (n - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
