#!/usr/bin/env python3
"""Every path a QA script sources must resolve to a file that exists.

WHY. A source line is the one line in a script whose failure is silent: `. "$(dirname "$0")/lib/dump.inc.sh"rds` is valid
syntax, `bash -n` passes it, the definition count in helper_defs_check passes it - the inline helper really was deleted -
and on a device every row in the script dies with "No such file or directory" while every check calls the patch clean.
That line reached a patch tonight. The only test that catches it is resolving the path the way bash will.

WHAT IT DOES NOT DO. It does not run the script, does not know which branch a source sits in, and does not follow a path
built from a variable it cannot see: those are counted as dynamic and reported as a number, never as a pass. A dynamic
path is not proof either, and the count is in the output so a run that skipped ten sources says so.

THE DYNAMIC COUNT IS A RATCHET, in source_path_dynamic_baseline.txt beside this file. A count nobody watches drifts up one
convenient variable at a time, and the next reader takes "141 dynamic" for a constant rather than for 141 source lines
nothing checks. More than the baseline is a red that prints the paths which grew it; fewer is a note to lower the number.

Usage: source_path_check.py [--scripts tools/qa] [--self-test]
"""
import argparse
import os
import re
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
BASELINE = os.path.join(HERE, 'source_path_dynamic_baseline.txt')

# `. path` and `source path`, at a command position, with the path quoted or bare.
SRC = re.compile(r'^\s*(?:\.|source)\s+(\S.*)$')
# The four shapes the tree uses to mean "the directory this script lives in".
DIRSELF = [
    re.compile(r'\$\(cd\s+"?\$\(dirname\s+"?\$(?:\{BASH_SOURCE\[0\]\}|0)"?\s*\)"?\s*&&\s*pwd\)'),
    re.compile(r'\$\(dirname\s+"?\$(?:\{BASH_SOURCE\[0\]\}|0)"?\s*\)'),
]


# THE COMMONEST IDIOM IN THIS TREE, AND THE READER REFUSED TO FOLLOW IT. 136 of the 145 dynamic source paths on
# 2026-12-29 were `$HERE/lib/*.inc.sh` includes, and HERE is assigned in those very files as `$(dirname "$0")` or
# `$(cd "$(dirname "$0")" && pwd)` - the same two shapes DIRSELF already knows how to turn into the script's directory
# when they appear inside the source line itself. Reading the assignment costs one regex per file and turns those 136
# from "dynamic, not checked" into paths that are actually resolved.
HERE_ASSIGN = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"?\s*(?:'
                         r'\$\(cd\s+"?\$\(dirname\s+"?\$(?:\{BASH_SOURCE\[0\]\}|0)"?\s*\)"?\s*&&\s*pwd\)|'
                         r'\$\(dirname\s+"?\$(?:\{BASH_SOURCE\[0\]\}|0)"?\s*\)'
                         r')\s*"?')


def here_assignments(lines):
    """The names this file assigns to its own directory, so a `$HERE/...` source line can be resolved."""
    names = set()
    for ln in lines:
        if ln.lstrip().startswith('#'):
            continue
        m = HERE_ASSIGN.match(ln)
        if m:
            names.add(m.group(1))
    return names


def _expand_here(target, names, script_dir):
    for n in names:
        target = re.sub(r'\$\{' + re.escape(n) + r'\}|\$' + re.escape(n) + r'(?![A-Za-z0-9_])', script_dir, target)
    return target


def _cut_comment(t):
    """Drop an unquoted trailing comment. A '#' inside quotes is part of the path, and a comment's own apostrophe must not
    make the line look quoted - which is why this walks the characters instead of counting quote marks."""
    q = None
    for i, ch in enumerate(t):
        if q:
            if ch == q:
                q = None
        elif ch in '\'"':
            q = ch
        elif ch == '#':
            return t[:i].strip()
    return t.strip()


HEREDOC_START = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")


def _heredoc_bodies(lines):
    """Line numbers inside a heredoc body: a fixture that writes a script is not a source line of this script."""
    out, term = set(), None
    for n, line in enumerate(lines, 1):
        if term:
            if line.strip() == term:
                term = None
            else:
                out.add(n)
            continue
        m = HEREDOC_START.search(line)
        if m:
            term = m.group(2)
    return out


def _resolves(path):
    """True when the path is a file - except under SABOTAGE=1, where every path resolves.

    THE SABOTAGE IS HOW THIS CHECK PROVES IT CAN FAIL. mutation_harness.py flips a subject by running its self-test with
    SABOTAGE=1 and requiring a non-zero exit; a check that ignores the switch cannot be made to fail, which the harness
    reports as "cannot be made to fail, and is in no baseline". With this, the three findings the self-test demands
    disappear under the switch and the self-test reds, which is the flip.
    """
    if os.environ.get('SABOTAGE') == '1':
        return True
    return os.path.isfile(path)


def resolve(line, script_dir, here_names=()):
    """(path or None, 'ok'|'dynamic'|'missing') for one source line."""
    m = SRC.match(line)
    if not m:
        return None, 'none', None
    target = _cut_comment(m.group(1).strip())
    for pat in DIRSELF:
        target = pat.sub(script_dir, target)
    if here_names:
        target = _expand_here(target, here_names, script_dir)
    target = target.strip().strip('"').strip("'")
    # A LINE THAT NAMES TWO PATHS, OR A PATH FOLLOWED BY A REDIRECT, IS NOT ONE PATH. `$HERE/lib/x.inc.sh" 2>/dev/null
    # || { ... }` and `. "$A/lib/a" "$B/lib/b"` both reach here as one string; before the HERE expansion they carried a
    # `$` and were counted dynamic, and expanding the variable would have turned them into four false "missing" findings.
    # Shell syntax left in the target means this reader cannot call it a single path, so it stays dynamic - which is the
    # honest answer and not a pass.
    if re.search(r'[\s|;&<>]', target):
        return target, 'dynamic', None
    if '$' in target:
        return target, 'dynamic', None
    rel = None if target.startswith('/') else target
    if rel is not None:
        target = os.path.join(script_dir, target)
    target = os.path.normpath(target)
    return target, ('ok' if _resolves(target) else 'missing'), rel


def repo_root_for(script_dir):
    """The nearest ancestor that carries tools/qa: a bare relative source path is resolved by the shell against the
    working directory, and this tree's convention is the repo root (push.sh and the selftests cd there first)."""
    d = script_dir
    while True:
        if os.path.isdir(os.path.join(d, 'tools', 'qa')):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent


def scan(root):
    found, dynamic, scanned = [], [], 0
    for base, _dirs, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith('.sh'):
                continue
            path = os.path.join(base, f)
            scanned += 1
            try:
                lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
            except OSError:
                continue
            bodies = _heredoc_bodies(lines)
            here_names = here_assignments(lines)
            for n, line in enumerate(lines, 1):
                if line.lstrip().startswith('#') or n in bodies:
                    continue
                sdir = os.path.dirname(os.path.abspath(path))
                target, state, rel = resolve(line, sdir, here_names)
                if state == 'missing' and rel:
                    root = repo_root_for(sdir)
                    if root and os.path.isfile(os.path.join(root, rel)):
                        state = 'ok'
                if state == 'missing':
                    found.append((os.path.relpath(path, root), n, target))
                elif state == 'dynamic':
                    dynamic.append((os.path.relpath(path, root), n, target))
    return scanned, found, dynamic


def self_test():
    d = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(d, 'lib'))
        open(os.path.join(d, 'lib', 'ok.inc.sh'), 'w').write('# ok\n')
        # good: the two shapes the tree uses, and a bare relative path
        open(os.path.join(d, 'good.sh'), 'w').write(
            '. "$(dirname "$0")/lib/ok.inc.sh"\n'
            '. "$(cd "$(dirname "$0")" && pwd)/lib/ok.inc.sh"\n'
            '. "lib/ok.inc.sh"\n')
        # broken: the exact shape that reached a patch tonight, a missing file, and a missing relative path
        open(os.path.join(d, 'bad.sh'), 'w').write(
            '. "$(dirname "$0")/lib/ok.inc.sh"rds\n'
            '. "$(dirname "$0")/lib/nope.inc.sh"\n'
            '. "lib/nope2.inc.sh"\n')
        # A FILE THAT ASSIGNS HERE AND SOURCES $HERE/lib/... IS RESOLVED, AND ONE THAT USES A VARIABLE IT NEVER SETS IS
        # NOT. These two are the whole point of the reader change: 136 of the 145 dynamic paths on 2026-12-29 were the
        # first shape, and treating it as unreadable was the reader's habit rather than a property of the tree.
        open(os.path.join(d, 'here.sh'), 'w').write(
            'HERE=$(cd "$(dirname "$0")" && pwd)\n'
            '. "$HERE/lib/ok.inc.sh"\n'
            '. "$HERE/lib/nope3.inc.sh"\n')
        open(os.path.join(d, 'unset.sh'), 'w').write('. "$WORK/lib/ok.inc.sh"\n')
        scanned, found, dynamic = scan(d)
        ok = (scanned == 5 and len(found) == 4 and len(dynamic) == 1
              and all('nope' in f[2] or 'rds' in f[2] for f in found)
              and dynamic[0][0].endswith('unset.sh'))
        print('self-test: scanned %d script(s), %d broken path(s), %d dynamic - %s'
              % (scanned, len(found), len(dynamic), 'ok' if ok else 'FAILED'))
        for f in found:
            print('  would flag: %s:%d %s' % f)
        return 0 if ok else 1
    finally:
        shutil.rmtree(d, ignore_errors=True)


def baseline_count(path=BASELINE):
    """The recorded dynamic count, or None when the file carries no count line - a baseline that cannot be read is not a
    baseline, and the caller treats it as a failure rather than as zero."""
    try:
        for line in open(path, encoding='utf-8'):
            if line.startswith('# count:'):
                return int(line.split(':', 1)[1].strip())
    except (OSError, ValueError):
        return None
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default=HERE)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not os.path.isdir(a.scripts):
        print('missing scripts dir: ' + a.scripts)
        return 2
    scanned, found, dynamic = scan(a.scripts)
    for f in found:
        print('%s:%d sources a path that does not exist: %s' % f)
    base = baseline_count()
    over = 0
    if base is None:
        print('no dynamic baseline: %s carries no "# count:" line, so the ratchet cannot be read' % BASELINE)
        over = 1
    elif len(dynamic) > base:
        over = 1
        print('dynamic source paths grew: %d now against a baseline of %d. Each one is a source line nothing checks - '
              'resolve it, or say in the baseline why it cannot be.' % (len(dynamic), base))
        for f in dynamic[-10:]:
            print('  dynamic: %s:%d %s' % f)
    elif len(dynamic) < base:
        print('dynamic source paths fell to %d from a baseline of %d - lower the count in %s'
              % (len(dynamic), base, os.path.basename(BASELINE)))
    print('source paths: %d script(s) scanned, %d broken, %d dynamic (not checked, baseline %s)'
          % (scanned, len(found), len(dynamic), 'none' if base is None else base))
    return 1 if (found or over) else 0


if __name__ == '__main__':
    sys.exit(main())
