#!/usr/bin/env python3
"""Two files declaring the same top-level type in the same package is a compile error, and no patch check can see it.

WHY. `object MdHtml` was already on main inside MdPreview.kt, and the copy-html commit added MdHtml.kt beside it, declaring
the same object a second time. Both patches applied cleanly - `git apply --check` reads HUNKS, and a new file that
redeclares an existing name is not a hunk conflict - and the chain failed at compileDebugKotlin with `object MdHtml is
declared twice` from the copy-html commit onward. That is the most expensive kind of green: a check that reports clean over
a population it cannot see. The class is "a commit added a declaration that already existed", and the defence is a check
over the whole package, not care at the point of cutting a patch.

WHAT THIS CHECKS, AND NOTHING MORE: top-level `object`, `class` and `interface` declarations, grouped by the PACKAGE the
file declares rather than by the directory it sits in. Kotlin's redeclaration rule is per package, and a package is written
in the file, so two files in different directories can collide and a directory scan would miss exactly that. A name that
repeats in two DIFFERENT packages is legal and is not reported. Functions are not checked: overloads are legal, so a repeat
there is not a duplicate. It says nothing about types, references, or whether anything compiles.

Usage:
  python3 tools/qa/dup_toplevel_check.py [--root DIR] [--quiet]
  python3 tools/qa/dup_toplevel_check.py --self-test
Exit 0 when no package declares a name twice, 1 when one does, 2 on a usage error.
"""
import argparse
import os
import re
import sys
import tempfile

PACKAGE = re.compile(r'^\s*package\s+([\w.]+)', re.M)
DECL = re.compile(r'^(?:(?:internal|private|public|abstract|open|sealed|data|enum|annotation|inline|value)\s+)*'
                  r'(object|class|interface)\s+([A-Za-z_]\w*)')
KOTLIN = ('.kt',)


def scan(root):
    """-> (files, packages, declarations, duplicates). A duplicate is (package, name, [file:line, ...])."""
    files = 0
    packages = set()
    seen = {}
    dups = []
    for base, _dirs, names in os.walk(root):
        for n in sorted(names):
            if not n.endswith(KOTLIN):
                continue
            path = os.path.join(base, n)
            files += 1
            try:
                with open(path, encoding='utf-8', errors='replace') as f:
                    text = f.read()
            except OSError:
                continue
            m = PACKAGE.search(text)
            pkg = m.group(1) if m else ''
            packages.add(pkg)
            for i, line in enumerate(text.splitlines(), 1):
                d = DECL.match(line)
                if not d:
                    continue
                kind, name = d.group(1), d.group(2)
                key = (pkg, name)
                where = '%s:%d' % (os.path.relpath(path, root), i)
                if key in seen:
                    if len(seen[key]) == 1:
                        dups.append(key)
                    seen[key].append(where)
                else:
                    seen[key] = [where]
    return files, packages, len(seen), [(p, n, seen[(p, n)]) for p, n in dups]


def self_test():
    """A check nobody has seen red is a claim, not a check: three cases, one of which MUST red."""
    fails = 0
    with tempfile.TemporaryDirectory() as tmp:
        os.makedirs(os.path.join(tmp, 'a'))
        os.makedirs(os.path.join(tmp, 'b'))
        # the collision, ACROSS DIRECTORIES, in one package - the case a directory scan would miss
        open(os.path.join(tmp, 'a', 'One.kt'), 'w').write('package p.one\n\nobject MdHtml {\n}\n')
        open(os.path.join(tmp, 'b', 'Two.kt'), 'w').write('package p.one\n\nobject MdHtml {\n}\n')
        # legal: the same name in another package
        open(os.path.join(tmp, 'a', 'Three.kt'), 'w').write('package p.two\n\nobject MdHtml {\n}\n')
        files, packages, decls, dups = scan(tmp)
        if len(dups) == 1 and dups[0][0] == 'p.one' and dups[0][1] == 'MdHtml' and len(dups[0][2]) == 2:
            print('ok   a name declared twice in one package across two directories is reported once')
        else:
            print('FAIL the cross-directory collision was not reported: %r' % (dups,)); fails += 1
        if files == 3 and len(packages) == 2:
            print('ok   the scan says what population it read (3 files, 2 packages)')
        else:
            print('FAIL population: files=%d packages=%d' % (files, len(packages))); fails += 1
        # a nested declaration is not top-level and must not be counted
        open(os.path.join(tmp, 'a', 'Four.kt'), 'w').write('package p.three\n\nobject Outer {\n    object MdHtml {\n    }\n}\n')
        _f, _p, _d, dups2 = scan(tmp)
        if not [d for d in dups2 if d[0] == 'p.three']:
            print('ok   an indented declaration inside an object is not counted as top-level')
        else:
            print('FAIL a nested declaration was counted: %r' % (dups2,)); fails += 1
    return 0 if fails == 0 else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='app/src/main/kotlin')
    ap.add_argument('--quiet', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not os.path.isdir(a.root):
        print('dup_toplevel: %s is not a directory, so nothing was scanned' % a.root, file=sys.stderr)
        return 2
    files, packages, decls, dups = scan(a.root)
    if not a.quiet:
        print('dup_toplevel: scanned %d file(s) in %d package(s), %d top-level name(s)' % (files, len(packages), decls))
    if not dups:
        print('dup_toplevel: no package declares a top-level name twice')
        return 0
    for pkg, name, where in dups:
        print('dup_toplevel: %s is declared twice in package %r - %s' % (name, pkg, ', '.join(where)), file=sys.stderr)
    return 1


if __name__ == '__main__':
    sys.exit(main())
