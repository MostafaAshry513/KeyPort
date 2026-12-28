#!/usr/bin/env python3
"""The editor's line numbering and the python side's must be the same numbering.

WHY THIS EXISTS. The editor counts lines by '\\n' and sends those numbers across the bridge; str.splitlines() and parso also
break on a stray '\\r', on '\\x0b', '\\x0c', '\\x1c'-'\\x1e', '\\x85', '\\u2028' and '\\u2029'. One stray '\\r' anywhere in
a buffer made every line number one higher on the python side, so a request about line N was answered for line N-1 - and
because the clamp kept the position inside the source, it did not fail: it answered about the wrong line. On a device that
reads as a plausible list of globals where the members after a dot were asked for (ACCEPT-PY-MEMBER-DOT).

WHAT IT CHECKS, AND WHY EACH ONE. The fixtures are the four ways the two numberings disagree, so a module that reverts to
splitlines reds here rather than on a phone. The source scan is the second half: a caller that splits the source itself
brings the defect back without touching the module, which is what the original code did at completer.py:40.

Usage: completer_lines_check.py [--selftest]
"""
import importlib.util
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
MODULE = os.path.join(ROOT, 'app/src/main/python/keyport_lines.py')
COMPLETER = os.path.join(ROOT, 'app/src/main/python/completer.py')

FIXTURES = {
    'clean': "a = 1\nb = 2\nc = 3",
    'stray carriage return': "a = 1\nb = 2\rc = 3",
    'crlf': "a = 1\r\nb = 2\r\nc = 3",
    'form feed': "a = 1\nb = 2\x0cc = 3",
    'line separator': "a = 1\nb = 2\u2028c = 3",
    'paragraph separator': "a = 1\nb = 2\u2029c = 3",
    'vertical tab': "a = 1\nb = 2\x0bc = 3",
}


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def check(module_path=MODULE, completer_path=COMPLETER):
    """[] when the two numberings agree and the callers do not re-split, else one sentence per disagreement."""
    out = []
    if not os.path.exists(module_path):
        return ['%s does not exist, so the python side counts lines with splitlines again' % module_path]
    mod = load(module_path, 'keyport_lines_under_test')
    for label, text in FIXTURES.items():
        editor = text.count('\n') + 1
        got = len(mod.lines_of(text))
        if got != editor:
            out.append('%s: the editor counts %d line(s) and lines_of counts %d' % (label, editor, got))
        norm = mod.one_line_break(text)
        if len(norm) != len(text):
            out.append('%s: one_line_break changed the length (%d -> %d), so a column no longer points at its character'
                       % (label, len(text), len(norm)))
        if norm.count('\n') + 1 != editor:
            out.append('%s: one_line_break leaves %d line(s) where the editor counts %d'
                       % (label, norm.count('\n') + 1, editor))
    if not os.path.exists(completer_path):
        out.append('%s does not exist' % completer_path)
        return out
    src = open(completer_path, encoding='utf-8').read()
    if re.search(r'source\s*\.\s*splitlines\s*\(', src):
        out.append('%s splits the source with splitlines(), which is the numbering this check exists to forbid'
                   % completer_path)
    for fn in ('complete', 'signature'):
        body = function_body(src, fn)
        if body is None:
            out.append('%s has no %s()' % (completer_path, fn))
        elif 'one_line_break(source)' not in body:
            out.append('%s: %s() hands the raw source on, so jedi counts lines the editor did not count'
                       % (completer_path, fn))
    return out


def function_body(src, name):
    m = re.search(r'^def %s\(.*?(?=^def |\Z)' % re.escape(name), src, re.S | re.M)
    return m.group(0) if m else None


def selftest():
    cases = []
    cases.append(('the tree as it stands', check(), 0))
    with tempfile.TemporaryDirectory() as d:
        bad = os.path.join(d, 'keyport_lines.py')
        open(bad, 'w').write('def one_line_break(t):\n    return t\n\n'
                             'def lines_of(t):\n    return t.splitlines() or [""]\n')
        cases.append(('a module that splits with splitlines', check(module_path=bad), 3))
        good = os.path.join(d, 'completer.py')
        open(good, 'w').write('def complete(source, line, column):\n    return source.splitlines()\n\n'
                              'def signature(source, line, column):\n    return []\n')
        cases.append(('a caller that splits the source itself', check(completer_path=good), 2))
    bad = 0
    for label, found, want in cases:
        ok = len(found) >= want if want else not found
        print('  %s %s%s' % ('ok  ' if ok else 'FAIL', label,
                             '' if ok else ' -> %d finding(s): %s' % (len(found), found[:2])))
        bad += 0 if ok else 1
    print('completer lines self-test: %d case(s), %d failed' % (len(cases), bad))
    return 1 if bad else 0


def main():
    if '--selftest' in sys.argv:
        return selftest()
    findings = check()
    for f in findings:
        print('LINES: %s' % f)
    print('completer lines check: %d finding(s); the editor and the python side count the same lines' % len(findings)
          if not findings else 'completer lines check: %d finding(s)' % len(findings))
    return 1 if findings else 0


if __name__ == '__main__':
    sys.exit(main())
