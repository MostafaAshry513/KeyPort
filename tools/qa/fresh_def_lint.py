#!/usr/bin/env python3
"""One fresh(), one cold start, and a member comment that describes the member.

WHY THIS EXISTS
  kp-178 moved the cold start into lib/ready.inc.sh and converted twelve members. Forty files still carry their own copy,
  and a member that keeps its own copy silently overrides the include - the include's fresh() is never called, the row
  keeps returning 0 on a cold start that never arrived, and the change looks landed. The count in kp-178's message is a
  reading on the day it was cut; this is the check that keeps it true.

  The second half is the same defect one level up. kp-161's include line said "row_flatten(), res(), resm()" in files
  that define their own res() and resm() after the source line, so the comment described a file that does not exist -
  and the next person to add a member copies the comment, not the behaviour. The kp-165 batch was supposed to correct
  two of those and landed without either, which is why a comment is now checked rather than trusted.

WHAT IT REFUSES
  1. A fresh() definition outside lib/ready.inc.sh, unless the file is a named entry in fresh_def_baseline.txt. The
     baseline is debt with a name and a line, and the list may only shrink: an entry whose file no longer defines
     fresh() reds until the entry is deleted, so "converted" cannot be claimed without removing the debt.
  2. A source line for a lib whose comment - trailing, or the comment line immediately after it - names a helper that
     the file defines itself LATER in the file. That is a comment claiming something the file does not do.

  It does not judge whether a member's own res() is right. It judges whether the file says what it does.

USAGE
  python3 tools/qa/fresh_def_lint.py              check the tree
  python3 tools/qa/fresh_def_lint.py --self-test  prove each rule reds on a fixture and greens when it should
"""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = 'lib/ready.inc.sh'
BASELINE = os.path.join(HERE, 'fresh_def_baseline.txt')
DEF = re.compile(r'^\s*fresh\s*\(\)\s*\{')
SRC = re.compile(r'^\.\s+.*?(lib/[\w.]+\.inc\.sh)"?(.*)$')
HELPER = re.compile(r'\b([a-z_][a-z0-9_]*)\(\)')
NAMEDEF = re.compile(r'^\s*([a-z_][a-z0-9_]*)\s*\(\)\s*\{')


def read(p):
    try:
        return open(p, encoding='utf-8', errors='replace').read().splitlines()
    except OSError:
        return []


def baseline(path=BASELINE):
    out = {}
    for n, line in enumerate(read(path), 1):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split()
        if len(parts) < 2:
            raise SystemExit('%s:%d: an entry is "<file> <line> [fresh]"' % (path, n))
        out[parts[0]] = (int(parts[1]) if parts[1].isdigit() else 0)
    return out


def defs(lines):
    """name -> first line number defining it as a function."""
    out = {}
    for n, line in enumerate(lines, 1):
        m = NAMEDEF.match(line)
        if m and m.group(1) not in out:
            out[m.group(1)] = n
    return out


def scan(root):
    """Return (violations, stale_baseline). A violation is a printable line."""
    bad, seen = [], set()
    bl = os.path.join(root, 'tools/qa/fresh_def_baseline.txt')
    listed = baseline(bl) if os.path.exists(bl) else {}
    for dirpath, dirnames, files in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ('.git', 'build', '.gradle')]
        for f in sorted(files):
            if not f.endswith('.sh'):
                continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, os.path.join(root, 'tools/qa'))
            lines = read(p)
            if not lines:
                continue
            d = defs(lines)
            if 'fresh' in d and not rel.endswith(LIB):
                if rel in listed:
                    seen.add(rel)
                else:
                    bad.append('%s:%d: defines its own fresh() - lib/ready.inc.sh owns the cold start (kp-178); '
                               'either source it or add a named entry to fresh_def_baseline.txt' % (rel, d['fresh']))
            for n, line in enumerate(lines, 1):
                m = SRC.match(line)
                if not m:
                    continue
                lib, tail = m.group(1), m.group(2)
                # Only the names in the LIST the comment opens with - before the first colon - are a claim about what
                # the include provides. A comment that goes on to say the file keeps its own res() is describing the
                # file correctly, and a check that reds on it would teach people to delete the explanation.
                def names(t):
                    return HELPER.findall(t.split('#', 1)[1].split(':', 1)[0]) if '#' in t else []
                claimed = names(tail)
                if not claimed and n < len(lines) and lines[n].lstrip().startswith('#'):
                    claimed = HELPER.findall(lines[n].split(':', 1)[0])
                for name in claimed:
                    if name in d and d[name] > n:
                        bad.append('%s:%d: the comment says %s comes from %s, but the file defines %s() itself at %d, '
                                   'so that definition wins - the comment describes a file that does not exist'
                                   % (rel, n, name, lib, name, d[name]))
    stale = sorted(set(listed) - seen)
    return bad, stale


def main():
    if '--self-test' in sys.argv:
        return self_test()
    bad, stale = scan(os.path.dirname(os.path.dirname(HERE)))
    for b in bad:
        print(b)
    for s in stale:
        print('%s: fresh_def_baseline.txt lists this file but it no longer defines fresh() - delete the entry, '
              'the list may only shrink' % s)
    if bad or stale:
        print('fresh defs: %d violation(s), %d stale baseline entr(ies)' % (len(bad), len(stale)))
        return 1
    n = len([l for l in read(BASELINE) if l.strip() and not l.startswith('#')])
    print('fresh defs: one definition, in %s; %d named file(s) still carry their own copy (the kp-178 debt)' % (LIB, n))
    return 0


def self_test():
    cases = []

    def fixture(files):
        d = tempfile.mkdtemp(prefix='freshdef-')
        os.makedirs(os.path.join(d, 'tools/qa/lib'), exist_ok=True)
        for name, body in files.items():
            p = os.path.join(d, 'tools/qa', name)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'w').write(body)
        return d

    lib = 'fresh() { return 0; }\n'
    # 1. a second definition, unlisted -> red
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'fresh() { :; }\n'})
    bad, _ = scan(d)
    cases.append(('a second fresh() reds', bool(bad) and 'defines its own fresh()' in bad[0]))
    # 2. the same, listed -> green, and the entry is kept (not stale)
    open(os.path.join(d, 'tools/qa/fresh_def_baseline.txt'), 'w').write('m_rows.sh 1 fresh\n')
    bad, stale = scan(d)
    cases.append(('a listed copy is named debt, not a red', not bad and not stale))
    # 3. a listed file that no longer defines fresh() -> red until the entry goes
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write('. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\n')
    bad, stale = scan(d)
    cases.append(('a stale entry reds', not bad and stale == ['m_rows.sh']))
    # 4. a comment claiming an include the file overrides -> red
    d = fixture({'lib/row_cells.inc.sh': 'row_flatten() { :; }\nres() { :; }\n',
                 'm_rows.sh': '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()\n'
                              'res() { :; }\n'})
    bad, _ = scan(d)
    cases.append(('a comment naming an overridden include reds', any('describes a file that does not exist' in b for b in bad)))
    # 5. the same claim on the line after the source line -> also red (the shape qa_touch had)
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"\n# row_flatten(), res(), resm(): the cells\nres() { :; }\n')
    bad, _ = scan(d)
    cases.append(('the claim on the next comment line reds too', any('describes a file' in b for b in bad)))
    # 6. a member that takes the include and does not override -> green
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()\n')
    bad, _ = scan(d)
    cases.append(('a true comment is green', not bad))

    failed = 0
    for name, ok in cases:
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        failed += 0 if ok else 1
    print('fresh def lint self-test: %d passed, %d failed' % (len(cases) - failed, failed))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
