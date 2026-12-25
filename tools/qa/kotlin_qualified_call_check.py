#!/usr/bin/env python3
"""A call qualified by a class name for a member that class does not declare.

WHY THIS EXISTS
    On 25 Dec the LSP series landed and main stopped compiling. Four call sites read

        LspFeatures.refLabel(locs[0].uri, locs.map { it.uri })

    and refLabel is a top-level function in LspFeatures.kt, not a member of the LspFeatures class or of its companion, so
    Kotlin answered "Unresolved reference 'refLabel'" and every lane that builds main was blocked until a one-line fix
    landed. The green gate said nothing about it: prepush is host-only and never invokes the Kotlin compiler, so a tree
    that does not build can pass every subject this suite runs. This check is the host-side reading that would have caught
    it - not a substitute for the build, a cheaper thing that fails first.

WHAT IT REPORTS, AND THE CLAUSE THAT KEEPS IT QUIET
    A call `Foo.bar(` where:
      - Foo is a class, object or interface declared in this tree, and
      - Foo does not declare bar inside its own body (a companion object's members count, because a companion is
        declared inside the class body), and
      - bar IS a top-level function declared in Foo's package.
    The third clause is what stops this redding on every legitimate qualified call. `SomeClass.someOtherPackageHelper()`
    is not a hit, because the helper is not a top-level function of that class's package. A call into a type this reader
    cannot see at all - java.lang.System, an Android class, a generated one - is not a hit either: the qualifier has to
    be a type declared in the tree before anything is claimed about it.

WHAT IT DOES NOT CATCH, stated so its count is read as a floor
    A member reached through a typealias, through inheritance (this reader does not follow supertypes, so a qualified
    call to an inherited member is reported as a hit and has to be dismissed by hand), through a property rather than a
    function, or a call that spans two lines with the qualifier at the end of the first. Each of those is a miss, and the
    first one is a false positive worth knowing about before you fix a row because of it.

HOW TO READ A HIT
    Read the declaration before you change the call. The two shapes a hit can be are "the call names the class but the
    function is top-level" (drop the qualifier, or move the function into the class if that is the convention the file
    uses) and "the member is inherited" (this reader cannot see it; dismiss the hit and say so).

Usage: kotlin_qualified_call_check.py [--root app/src] [--baseline FILE] [--self-test]
Exit: 0 clean, 1 new hits or stale baseline entries, 2 nothing to read.
"""

import argparse
import os
import re
import sys
import tempfile
import collections

DECL = re.compile(r'\b(class|object|interface)\s+([A-Za-z_][A-Za-z0-9_]*)')
FUN = re.compile(r'\bfun\s+(?:<[^>]*>\s*)?(?:(?P<recv>[A-Za-z_][A-Za-z0-9_.<>?]*)\s*\.\s*)?(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s*\(')
PKG = re.compile(r'^\s*package\s+([\w.]+)', re.M)
CALL = re.compile(r'\b([A-Z][A-Za-z0-9_]*)\.([a-z][A-Za-z0-9_]*)\s*\(')


def mask(src):
    """Blank out comments and literals WITHOUT changing offsets, so a reported line is the file's own line.

    A reader that strips instead of masking reports the line of its own stripped copy, which is a number nobody can act
    on - the same defect as reading a window of a file rather than the function.
    """
    out = list(src)
    n = len(src)
    i = 0

    def blank(a, b):
        for k in range(a, min(b, n)):
            if out[k] != '\n':
                out[k] = ' '

    while i < n:
        if src.startswith('//', i):
            j = src.find('\n', i)
            j = n if j < 0 else j
            blank(i, j)
            i = j
            continue
        if src.startswith('/*', i):
            j = src.find('*/', i + 2)
            j = n if j < 0 else j + 2
            blank(i, j)
            i = j
            continue
        if src.startswith('"""', i):
            j = src.find('"""', i + 3)
            j = n if j < 0 else j + 3
            blank(i, j)
            i = j
            continue
        if src[i] in '"\'':
            q = src[i]
            j = i + 1
            while j < n and src[j] != q:
                j += 2 if src[j] == '\\' else 1
            j += 1
            blank(i, j)
            i = j
            continue
        i += 1
    return ''.join(out)


def body_span(s, open_brace):
    depth = 0
    for i in range(open_brace, len(s)):
        if s[i] == '{':
            depth += 1
        elif s[i] == '}':
            depth -= 1
            if depth == 0:
                return i
    return None


def scan_tree(root):
    """(type_members, type_pkg, ext_funs, pkg_toplevel, files) over every .kt under root."""
    files = []
    for base, _dirs, names in os.walk(root):
        for n in names:
            if n.endswith('.kt'):
                files.append(os.path.join(base, n))
    files.sort()
    type_members = collections.defaultdict(set)
    type_pkg = {}
    ext_funs = set()
    pkg_toplevel = collections.defaultdict(set)
    for f in files:
        s = mask(open(f, encoding='utf-8', errors='replace').read())
        m = PKG.search(s)
        pkg = m.group(1) if m else ''
        spans = []
        for dm in DECL.finditer(s):
            # EVERY DECLARATION IS A QUALIFIER, BODY OR NOT. A class whose body is empty or absent still declares no
            # member, so a qualified call through it is exactly the shape this check is for; leaving it out of the map
            # meant the reader skipped the very call it was written to report.
            type_pkg[dm.group(2)] = pkg
            type_members[dm.group(2)]
            # THE PREAMBLE RUNS FROM THE NAME TO THE BODY BRACE, and it can carry modifiers, a private constructor's
            # parameter list and a supertype clause, over several lines: `class LargeFileIndex private constructor(...)`.
            # Reading only the rest of the declaration's own line made every such class look body-less, and a body-less
            # class has no members - which is how eleven legitimate FoldingLayout.install() calls and the companion's
            # LargeFileIndex.build() were first reported as defects. The scan stops at a brace outside parentheses, and
            # gives up when a new declaration starts instead, so a body-less class does not swallow the next one.
            j = dm.end()
            depth = 0
            limit = min(len(s), dm.end() + 600)
            while j < limit:
                c = s[j]
                if c == '(':
                    depth += 1
                elif c == ')':
                    depth = max(0, depth - 1)
                elif c == '{' and depth == 0:
                    break
                elif c == ';' and depth == 0:
                    j = limit
                    break
                elif c == '\n' and depth == 0:
                    nxt = j + 1
                    while nxt < len(s) and s[nxt] in ' \t\r\n':
                        nxt += 1
                    if any(s.startswith(t, nxt) for t in ('fun ', 'class ', 'object ', 'interface ', 'val ',
                                                          'var ', 'private ', 'internal ', 'public ', '@')):
                        j = limit
                        break
                j += 1
            if j >= len(s) or j >= limit or s[j] != '{':
                continue
            e = body_span(s, j)
            if e is None:
                continue
            spans.append((dm.group(2), j, e))
        for name, b, e in spans:
            type_pkg[name] = pkg
            for fm in FUN.finditer(s, b, e):
                type_members[name].add(fm.group('name'))
        for fm in FUN.finditer(s):
            pos = fm.start()
            if any(b < pos < e for _n, b, e in spans):
                continue
            recv = fm.group('recv')
            if recv:
                ext_funs.add((pkg, fm.group('name'), recv.split('.')[-1].strip()))
            else:
                pkg_toplevel[pkg].add(fm.group('name'))
    return type_members, type_pkg, ext_funs, pkg_toplevel, files


def scan(root):
    """[(path, line, qualifier, member)] - a qualified call to a package's top-level function."""
    type_members, type_pkg, ext_funs, pkg_toplevel, files = scan_tree(root)
    hits = []
    for f in files:
        s = mask(open(f, encoding='utf-8', errors='replace').read())
        m = PKG.search(s)
        pkg = m.group(1) if m else ''
        for i, line in enumerate(s.split('\n'), 1):
            for cm in CALL.finditer(line):
                q, mem = cm.group(1), cm.group(2)
                if q not in type_members:
                    continue
                if mem in type_members[q]:
                    continue
                if (type_pkg.get(q, pkg), mem, q) in ext_funs:
                    continue
                if mem in pkg_toplevel.get(type_pkg.get(q, pkg), ()):
                    hits.append((f, i, q, mem))
    return hits, len(files)


def load_baseline(path):
    """{('path', 'kind', 'detail'): note} - entries that predate the rule.

    An entry that no longer reproduces is a red, so the file only ever shrinks; each entry carries the classification a
    reader can check (`inherited:` for a member this reader cannot see through a supertype, `convention:` for a call the
    file deliberately qualifies).
    """
    out = {}
    if not path or not os.path.isfile(path):
        return out
    for ln in open(path, errors='ignore'):
        ln = ln.strip()
        if not ln or ln.startswith('#'):
            continue
        body, _, note = ln.partition('#')
        parts = [p.strip() for p in body.split('|')]
        if len(parts) != 3:
            continue
        out[(os.path.normpath(parts[0]), parts[1], parts[2])] = note.strip()
    return out


def keyed_hits(hits):
    return {(os.path.normpath(f), 'qualified-top-level', '%s.%s' % (q, m)): (f, i, q, m) for f, i, q, m in hits}


def apply_baseline(hits, baseline):
    keyed = keyed_hits(hits)
    new = [v for k, v in keyed.items() if k not in baseline]
    stale = [k for k in baseline if k not in keyed]
    return new, stale


def describe(f, line, q, mem):
    return ('%s:%d: %s.%s() - %s is a top-level function in that package, not a member of %s, so Kotlin answers '
            '"Unresolved reference \'%s\'"; drop the qualifier, or move the function into %s if that is how the file '
            'organises its statics' % (f, line, q, mem, mem, q, mem, q))


def self_test():
    """Each case is a fixture tree and the answer this reader must give for it."""
    cases = []

    def fixture(files):
        d = tempfile.mkdtemp(prefix='ktq-')
        for name, text in files.items():
            p = os.path.join(d, name)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'w').write(text)
        return d

    def hits_of(files):
        d = fixture(files)
        h, _n = scan(d)
        return [(os.path.basename(f), i, q, m) for f, i, q, m in h]

    # 1. the defect: a top-level function called through the class name
    cases.append((
        'a top-level function called through the class name is a hit',
        [('F.kt', 4, 'LspFeatures', 'refLabel')],
        hits_of({'F.kt': 'package p\nclass LspFeatures\nfun refLabel(uri: String): String = uri\n'
                         'fun use() { val n = LspFeatures.refLabel("x") }\n'})))

    # 2. the same shape in a test file, which is how eleven more sites hid in one patch
    cases.append((
        'the same shape in a test file is a hit too',
        [('T.kt', 4, 'LspFeatures', 'refLabel')],
        hits_of({'F.kt': 'package p\nclass LspFeatures\nfun refLabel(uri: String): String = uri\n',
                 'T.kt': 'package p\nclass T {\n  fun t() {\n    val n = LspFeatures.refLabel("x")\n  }\n}\n'})))

    # 3. a member the class does declare: not a hit
    cases.append((
        'a member the class declares is not a hit', [],
        hits_of({'F.kt': 'package p\nclass A {\n  fun baz(): Int = 1\n  fun use() { val n = A.baz() }\n}\n'})))

    # 4. a companion's member is declared inside the class body: not a hit
    cases.append((
        "a companion's member is not a hit", [],
        hits_of({'F.kt': 'package p\nclass A {\n  companion object {\n    fun mk(): Int = 1\n  }\n'
                         '  fun use() { val n = A.mk() }\n}\n'})))

    # 5. an extension function whose receiver is the qualifier: not a hit
    cases.append((
        'a top-level extension on the qualifier is not a hit', [],
        hits_of({'F.kt': 'package p\nclass A\nfun A.bar(): Int = 1\nfun use(a: A) { val n = A.bar() }\n'})))

    # 6. a top-level function of ANOTHER package called through this class: not a hit
    cases.append((
        "another package's top-level function is not a hit", [],
        hits_of({'F.kt': 'package p\nclass A\nfun use() { val n = A.helper() }\n',
                 'G.kt': 'package q\nfun helper(): Int = 1\n'})))

    # 7. a qualifier this tree does not declare: not a hit
    cases.append((
        'a qualifier from outside the tree is not a hit', [],
        hits_of({'F.kt': 'package p\nfun use() { val n = System.lineSeparator() }\n'})))

    # 8. a hit inside a comment or a string is not a hit
    cases.append((
        'a qualified call written in a comment or a string is not a hit', [],
        hits_of({'F.kt': 'package p\nclass A\nfun f(): Int = 1\n// A.f() is the shape this check exists for\n'
                         'val s = "A.f()"\n'})))

    # 9. the line number is the file's own, not a stripped copy's
    cases.append((
        "the reported line is the file's own line", [('F.kt', 4, 'A', 'f')],
        hits_of({'F.kt': 'package p\nclass A\nfun f(): Int = 1\nfun use() { A.f() }\n'})))

    # 10. the baseline: a covered hit is not new, and an entry that stopped reproducing is stale
    d = fixture({'F.kt': 'package p\nclass A\nfun f(): Int = 1\nfun use() { A.f() }\n'})
    h, _n = scan(d)
    cov = {(os.path.join(d, 'F.kt'), 'qualified-top-level', 'A.f'): 'convention: fixture'}
    new, stale = apply_baseline(h, cov)
    cases.append(('a baselined hit is not new and nothing is stale', ([], []), (new, stale)))
    new2, stale2 = apply_baseline([], cov)
    cases.append(('an entry that no longer reproduces is stale', ([], list(cov)), (new2, stale2)))

    bad = 0
    for name, want, got in cases:
        if want != got:
            bad += 1
            print('FAIL %s\n  want %r\n  got  %r' % (name, want, got))
    print('kotlin_qualified_call_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def enter_tree():
    here = os.path.dirname(os.path.abspath(__file__))
    os.chdir(os.path.dirname(os.path.dirname(here)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='app/src')
    ap.add_argument('--baseline', default=None,
                    help='file of hits that predate the rule: anything not in it is a defect, and an entry that no '
                         'longer reproduces is one too, so the file only ever shrinks')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    enter_tree()
    if not os.path.isdir(a.root):
        print('could not look: %s is not a directory - a check that found nothing to read has not read anything'
              % a.root, file=sys.stderr)
        return 2
    hits, population = scan(a.root)
    if not population:
        print('could not look: no .kt files under %s - an empty population is not a clean one' % a.root,
              file=sys.stderr)
        return 2
    baseline = load_baseline(a.baseline)
    new, stale = apply_baseline(hits, baseline) if baseline else (hits, [])
    for f, line, q, mem in new:
        print(describe(f, line, q, mem))
    for path, kind, detail in stale:
        print('%s|%s|%s is in the baseline and no longer reproduces; delete the line' % (path, kind, detail))
    print('scanned %d Kotlin files under %s; %d hit(s), %d in the baseline, %d new, %d stale'
          % (population, a.root, len(hits), len(hits) - len(new), len(new), len(stale)))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main())
