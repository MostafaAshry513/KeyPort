#!/usr/bin/env python3
"""A Python reader defines a top-level function name once.

WHY THIS EXISTS
  On 2026-12-21 a new reader in row_population_check.py was first called ledger_data_rows, which is already the counter in
  the same file that answers whether the ledger held any row - asked at `if missing and ledger_data_rows(results) == 0:`.
  The later definition wins in Python exactly as it does in bash, so that call would have compared a GENERATOR to zero,
  always False, and the empty-ledger finding would have gone quiet. Nothing would have failed: the self-tests prove the
  comparison reds, and the mutation harness mutates the comparison, not the name. The name was changed by hand and the
  rule was written down; this is the check, because a check outranks a paragraph.

WHAT COUNTS AS A DUPLICATE
  Two `def` (or `async def`) statements with the same name DIRECTLY in the module body. Read from the parse tree, not from
  indentation: `ast.Module.body` holds exactly the statements that execute at import time, so a second definition there is
  the one that wins and the first is dead.

WHAT IS NOT A DUPLICATE, and it is listed here rather than guessed from indentation:
  - a method inside a class: a different scope, and two classes may carry the same method name;
  - a def inside a function: a closure, again a different scope;
  - a def inside a module-level `if`/`try`/`with`: a CONDITIONAL definition. Two branches defining one name is a pattern
    the tree uses on purpose, so it is REPORTED BY NAME and not red - the reader decides;
  - a `@overload` stub: a declared pattern where the last definition is the implementation.
  A name that appears both at top level and inside a module-level conditional is the case this check cannot decide. It is
  reported with both lines and does not red.

WHAT IT CANNOT TELL
  A deliberate top-level redefinition on purpose - a monkey-patch, a name rebound for one platform - is the finding here,
  not an exception to it. There is no marker for "I meant it", because the file it would appear in is the file whose
  reader is being asked to notice.

USAGE
  python3 tools/qa/py_dupdef_check.py                    check every .py under tools/qa
  python3 tools/qa/py_dupdef_check.py --dir tools/qa     the same, named
  python3 tools/qa/py_dupdef_check.py --self-test        prove each rule reds on a fixture and greens when it should
"""
import argparse
import ast
import os
import sys

COMPOUND = (ast.If, ast.Try, ast.With, ast.For, ast.While)


def _overloaded(node):
    for d in node.decorator_list:
        name = d.id if isinstance(d, ast.Name) else (d.attr if isinstance(d, ast.Attribute) else '')
        if name == 'overload':
            return True
    return False


def _conditional_defs(body):
    """(name, line) for defs inside a module-level compound statement, one level of nesting and deeper."""
    out = []
    for node in body:
        if isinstance(node, COMPOUND):
            for inner in node.body + getattr(node, 'orelse', []) + getattr(node, 'finalbody', []):
                if isinstance(inner, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    out.append((inner.name, inner.lineno))
                elif isinstance(inner, COMPOUND):
                    out.extend(_conditional_defs([inner]))
                elif isinstance(inner, ast.ExceptHandler):
                    out.extend(_conditional_defs(inner.body))
        elif isinstance(node, ast.ExceptHandler):
            out.extend(_conditional_defs(node.body))
    return out


def scan(path):
    """{read, defs, dups, notes, defects} for one file. dups are the reds, notes are what this check will not decide."""
    res = {'read': False, 'defs': 0, 'dups': [], 'notes': [], 'defects': []}
    try:
        with open(path, encoding='utf-8', errors='replace') as f:
            tree = ast.parse(f.read(), filename=path)
    except (SyntaxError, ValueError) as e:
        line = getattr(e, 'lineno', 0) or 0
        res['defects'].append('%s:%s cannot be read as Python (%s), so this check saw none of its definitions'
                              % (path, line, type(e).__name__))
        return res
    res['read'] = True
    top = {}
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            res['defs'] += 1
            if node.name in top:
                first = top[node.name]
                if _overloaded(node) or _overloaded(first[0]):
                    res['notes'].append('%s:%d defines %s again, already at :%d - a @overload stub and its '
                                        'implementation, which is a declaration and not a shadow'
                                        % (path, node.lineno, node.name, first[1]))
                else:
                    res['dups'].append((node.name, first[1], node.lineno))
                    res['defects'].append('%s:%d defines %s, already defined at :%d - the later definition wins, so the '
                                          'first is dead and every call runs the second' % (path, node.lineno, node.name,
                                                                                            first[1]))
                top[node.name] = (node, node.lineno)
            else:
                top[node.name] = (node, node.lineno)
    cond = _conditional_defs(tree.body)
    condnames = {}
    for name, line in cond:
        condnames.setdefault(name, []).append(line)
    for name, lines in sorted(condnames.items()):
        where = ', '.join(':%d' % n for n in lines)
        if name in top:
            res['notes'].append('%s defines %s at :%d and again conditionally at %s - a conditional definition is legal, '
                                'so this is reported and not red; the reader decides'
                                % (path, name, top[name][1], where))
        elif len(lines) > 1:
            res['notes'].append('%s defines %s conditionally %d times (%s) - legal, reported only'
                                % (path, name, len(lines), where))
    return res


def check_tree(root):
    files = sorted(os.path.join(dp, f) for dp, _dn, fn in os.walk(root) for f in fn if f.endswith('.py'))
    defs = 0
    defects, notes, unreadable = [], [], 0
    for path in files:
        r = scan(path)
        defs += r['defs']
        defects += r['defects']
        notes += r['notes']
        if not r['read']:
            unreadable += 1
    return files, defs, defects, notes, unreadable


def self_test():
    import tempfile
    ok = True
    d = tempfile.mkdtemp()

    def write(name, text):
        p = os.path.join(d, name)
        with open(p, 'w', encoding='utf-8') as f:
            f.write(text)
        return p

    clean = write('clean.py', 'def a():\n    pass\n\n\ndef b():\n    pass\n')
    dup = write('dup.py', 'def a():\n    pass\n\n\ndef b():\n    pass\n\n\ndef a():\n    pass\n')
    cond = write('cond.py', 'import sys\nif sys.platform == "win32":\n    def a():\n        pass\nelse:\n    def a():\n'
                            '        pass\n')
    cls = write('cls.py', 'class A:\n    def a(self):\n        pass\n\n\nclass B:\n    def a(self):\n        pass\n')
    mixed = write('mixed.py', 'def a():\n    pass\n\n\nif True:\n    def a():\n        pass\n')
    over = write('over.py', 'from typing import overload\n\n\n@overload\ndef a(x: int) -> int: ...\n\n\n@overload\n'
                            'def a(x: str) -> str: ...\n\n\ndef a(x):\n    return x\n')
    broken = write('broken.py', 'def a(:\n    pass\n')

    cases = [
        ('a clean file has no finding', clean, 0, 0),
        ('a name defined twice at top level is a red', dup, 1, 0),
        ('two branches defining one name are legal and reported', cond, 0, 1),
        ('a method repeated across two classes is not a duplicate', cls, 0, 0),
        ('a top-level name and a conditional one is reported, not red', mixed, 0, 1),
        ('an @overload stub and its implementation are a declaration', over, 0, 2),
        ('a file that will not parse is a red, not silence', broken, 1, 0),
    ]
    for label, path, want_defects, want_notes in cases:
        r = scan(path)
        got = (len(r['defects']), len(r['notes']))
        good = got == (want_defects, want_notes)
        print(('  ok   ' if good else '  FAIL ') + label)
        if not good:
            print('       defects/notes %s, want %s' % (got, (want_defects, want_notes)))
            print('       %s' % (r['defects'] + r['notes']))
        ok = ok and good
    # the sentence has to name the name and both lines, because a red that does not say where sends the reader looking
    r = scan(dup)
    named = bool(r['defects']) and 'defines a,' in r['defects'][0] and ':1' in r['defects'][0] \
        and ':9' in r['defects'][0]
    print(('  ok   ' if named else '  FAIL ') + 'the red names the function and both lines')
    ok = ok and named
    print('self-test %s' % ('passed' if ok else 'FAILED'))
    return 0 if ok else 2


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir', default=os.path.join(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not os.path.isdir(a.dir):
        print('py_dupdef_check: %s is not a directory, so this run read nothing' % a.dir, file=sys.stderr)
        return 2
    files, defs, defects, notes, unreadable = check_tree(a.dir)
    for n in notes:
        print('  note %s' % n)
    for x in defects:
        print('  RED %s' % x)
    print('py_dupdef_check: %d file(s) read, %d unreadable, %d top-level def(s), %d duplicate name(s), %d reported '
          'and not judged' % (len(files), unreadable, defs, len(defects), len(notes)))
    return 1 if defects else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
