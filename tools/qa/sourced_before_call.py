#!/usr/bin/env python3
"""A LIB SOURCED BELOW THE CALL THAT NEEDS IT IS A GUARD THAT LOOKS INSTALLED AND DOES NOTHING.

WHY THIS EXISTS
    land_keyboard_flow.sh got the device guard with its `. lib/device_guard.inc.sh` line below the call to
    device_guard_rows(). bash answered 127, `device_guard_rows ... && exit 0` did not fire on 127, and the script ran its
    rows with no guard at all - present, parsing, and doing nothing. bash -n cannot see it: the file is valid shell. The
    only way to see it is to compare the line that sources a lib with the first line that calls something the lib
    defines, which is a static question with a static answer.

WHAT IT CHECKS
    For every *.sh under --scripts (row scripts, selftests, libs excluded), every `.`/`source` of a file under lib/: the
    functions that lib defines, and the first line in the script that calls one of them outside a heredoc, a comment and
    the definition itself. A call on an earlier line than the source is a finding, and the sentence names both lines.

WHAT IT DOES NOT DO
    It does not judge a function that reaches the script through a second lib (a lib sourcing a lib), and it does not
    judge a call inside a function that is only ever run after the source line. Both would need the shell's own call
    graph; this is the cheap half, and the half that caught a real defect on the day it was written.
"""
import argparse
import os
import re
import sys

SRC = re.compile(r'^\s*(?:\.|source)\s+(.+)$')
# THE PATH IS FOUND INSIDE THE WORD, NOT ASSUMED TO BE THE WHOLE OF IT. The commonest form in this tree is
# . "$(dirname "$0")/lib/rows.inc.sh", whose inner quotes break any pattern that expects one quoted word - those sources
# were being skipped, so the first version of this check looked at 147 sources and could not see the form it was written
# for. It reads the /lib/ tail out of the line instead.
LIBTAIL = re.compile(r'([^\s"\']*lib/[^\s"\']+)')
DEF = re.compile(r'^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)', re.M)
HEREDOC = re.compile(r'<<-?\s*[\'"]?([A-Za-z_][A-Za-z0-9_]*)[\'"]?')


def heredoc_lines(lines):
    inside, delim, tabs = set(), None, False
    for i, l in enumerate(lines):
        if delim is None:
            m = HEREDOC.search(l)
            if m:
                delim, tabs = m.group(1), '<<-' in l
            continue
        inside.add(i)
        if (l.lstrip('\t') if tabs else l).strip() == delim:
            delim = None
    return inside


def lib_defs(root, ref):
    """The function names the sourced lib defines, or None when the lib is not on this tree."""
    tail = ref.split('/lib/', 1)[-1]
    p = os.path.join(root, 'tools', 'qa', 'lib', tail)
    if not os.path.isfile(p):
        return None
    return set(DEF.findall(open(p, errors='replace').read()))


def top_level(lines, hd):
    """Indexes of the lines that run when the script runs, rather than inside a function body.

    THE FIRST VERSION OF THIS CHECK FLAGGED 40 LINES AND ALMOST ALL OF THEM WERE FUNCTIONS. A helper defined at line 69
    that calls crashed() is not calling it at line 69 - it is calling it whenever the helper runs, which is after the
    sources at the top of the file. The defect this check exists for is a TOP-LEVEL call that runs before the source, so
    only top-level lines are judged. Depth is counted from unquoted braces, which is not a shell parse; a script this
    reader gets wrong reports a line a person can check, which is the failure mode it is allowed to have.
    """
    out, depth = set(), 0
    for i, l in enumerate(lines):
        if i in hd:
            continue
        body = re.sub(r'(?<!\\)#.*$', '', l)
        body = re.sub(r'"[^"]*"|\'[^\']*\'', '', body)
        if depth == 0 and not l[:1].isspace():
            out.add(i)
        depth += body.count('{') - body.count('}')
        if depth < 0:
            depth = 0
    return out


def scan(root, scripts):
    bad, seen = [], 0
    for dirpath, _d, names in os.walk(scripts):
        for n in sorted(names):
            if not n.endswith('.sh'):
                continue
            path = os.path.join(dirpath, n)
            lines = open(path, errors='replace').read().split('\n')
            hd = heredoc_lines(lines)
            top = top_level(lines, hd)
            sources = {}
            for i, l in enumerate(lines):
                if i in hd:
                    continue
                m = SRC.match(l)
                if not m:
                    continue
                t = LIBTAIL.search(m.group(1))
                if t:
                    sources.setdefault(t.group(1), i)
            for ref, si in sorted(sources.items(), key=lambda kv: kv[1]):
                defs = lib_defs(root, ref)
                if not defs:
                    continue
                seen += 1
                for i, l in enumerate(lines):
                    if i in hd or i >= si or i not in top:
                        continue
                    # A WORD IN A TRAILING COMMENT IS NOT A CALL. run_f01_f22.sh's source line ends "# ... it never reads a
                    # dump it did not just take", and that was the last finding this check reported on a clean tree.
                    s = re.sub(r'(?<!\\S)#.*$', '', l).strip()
                    if not s or s.startswith('#'):
                        continue
                    # A DEFINITION LINE IS NOT A CALL, even when its body sits on the same line and the braces net to
                    # zero: `texts() { _x=$(dump "$1") ...; }` is a helper being defined, and the dump inside it runs
                    # when the helper is called, not here.
                    if DEF.match(l):
                        continue
                    for fn in defs:
                        if re.search(r'(?<![\w.-])%s(?:\s|\$|\)|;|\||&|$)' % re.escape(fn), s):
                            bad.append((path, fn, ref, i + 1, si + 1))
                            break
    return bad, seen


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    ap.add_argument('--scripts', default=None)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    scripts = a.scripts or os.path.join(a.root, 'tools', 'qa')
    bad, seen = scan(a.root, scripts)
    for path, fn, ref, call, src in bad:
        print('::error file=%s::%s is called at line %d but %s - which defines it - is sourced at line %d; bash '
              'answers 127 and a guard on that call does nothing' % (path, fn, call, ref, src))
    print('sourced before called: %d lib source(s) checked, %d finding(s)' % (seen, len(bad)))
    return 0 if not bad else 1


def self_test():
    import tempfile
    d = tempfile.mkdtemp(prefix='sbc-')
    os.makedirs(os.path.join(d, 'tools', 'qa', 'lib'), exist_ok=True)
    open(os.path.join(d, 'tools', 'qa', 'lib', 'guard.inc.sh'), 'w').write('guard_rows() { :; }\n')
    cases = []

    def run(body):
        p = os.path.join(d, 'tools', 'qa', 'case_rows.sh')
        open(p, 'w').write(body)
        return scan(d, os.path.join(d, 'tools', 'qa'))[0]

    ok = run('. "$(dirname "$0")/lib/guard.inc.sh"\nguard_rows A B\n')
    cases.append(('a source above the call is clean', not ok))
    broken = run('guard_rows A B\n. "$(dirname "$0")/lib/guard.inc.sh"\n')
    cases.append(('a source below the call is a finding',
                  len(broken) == 1 and broken[0][1] == 'guard_rows' and broken[0][3] == 1 and broken[0][4] == 2))
    cases.append(('a call inside a heredoc is not a call',
                  not run('. "$(dirname "$0")/lib/guard.inc.sh"\ncat <<\'EOF\' > x\nguard_rows A\nEOF\n')))
    cases.append(('a definition is not a call',
                  not run('. "$(dirname "$0")/lib/guard.inc.sh"\nguard_rows() { :; }\n')))
    cases.append(('a lib not on this tree is skipped, not guessed',
                  not run('guard_rows A\n. "$(dirname "$0")/lib/absent.inc.sh"\n')))
    fails = 0
    for name, good in cases:
        print(('  PASS  ' if good else '  FAIL  ') + name)
        fails += 0 if good else 1
    print('sourced_before_call self-test: %d case(s) wrong' % fails)
    return 0 if not fails else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
