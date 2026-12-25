#!/usr/bin/env python3
"""A read whose status was dropped, reaching a verdict.

WHY. A row that reads a file and then reports on the product is only as good as the read. The shape this checks for is the
one dev E named on 23 Dec and the fixer triaged on 24 Dec: a value taken from a command substitution whose exit status
was thrown away - `X=$(grep -c ... || true)`, `X=$(... 2>/dev/null || echo)`, or `X=${X:-0}` on top of one - and then used
to decide a row, with no test of the read's own success in between. A failed read becomes "nothing found", which is a
product fact the row never observed, and the row prints it as a verdict.

WHAT COUNTS AS A SUCCESS TEST, and it has to be one of these to clear a site:
  [ -n "$X" ]   [ -z "$X" ]   [ -s "$F" ]   [ -f "$F" ]   [ -e "$F" ]   case "$X" in
A site is a finding when the first use of the value after its assignment is a verdict use: a res/resn/resm call carrying
the variable, or a numeric comparison on it (-eq -ne -lt -le -gt -ge), or an arithmetic use of a value that came from
`${X:-0}`. A value that is only echoed into a message is not a finding - a sentence can say the read failed; a verdict
cannot.

USAGE  swallowed_read_check.py [--scripts DIR] [--check] [--self-test]
"""
import argparse
import os
import re
import sys

ASSIGN = re.compile(r'^\s*(?:local\s+)?([A-Za-z_][A-Za-z0-9_]*)=\$\((?P<body>.*?)\)\s*(?:;|$)')
# `grep -c` EXITS 1 WHEN IT COUNTS ZERO, so `|| true` on it is the no-match idiom, not a dropped read - unless the
# command also hides a missing file with 2>/dev/null, which is the case where a failed read really does become zero.
GREP_COUNT = re.compile(r'^\s*grep\s+(?:-[A-Za-z]*c[A-Za-z]*|-[A-Za-z]*q[A-Za-z]*)')
DROP_TRUE = re.compile(r'\|\|\s*(true|echo\b|:|exit\b)')
# A TERNARY IS NOT A DROPPED READ. `X=$([ ... ] && echo 1 || echo 0)` uses `||` to produce the other branch of a
# boolean, and the status of the whole substitution is the status of the echo, not of a read that failed. Measured on
# the tree: 104 findings before this rule, and the first two sampled were both ternaries.
TERNARY = re.compile(r'&&[^|]*\|\|')
SUCCESS = re.compile(r'\[\s+-(?:n|z|s|f|e|r)\s+"?\$')
SUCCESS_CASE = re.compile(r'\bcase\s+"?\$([A-Za-z_][A-Za-z0-9_]*)"?\s+in')
VERDICT_CALL = re.compile(r'\b(?:res|resn|resm)\s+')
NUMERIC = re.compile(r'\[\s+"?\$([A-Za-z_][A-Za-z0-9_]*)"?\s+-(?:eq|ne|lt|le|gt|ge)\s')
DEFAULT_ZERO = re.compile(r'\$\{([A-Za-z_][A-Za-z0-9_]*):-0\}')


def use_kind(nxt, var):
    """What the next line does with the value: 'success', 'verdict', 'numeric', 'reassigned' or None.

    Split out of the walk so the helper operator has something to break: the decision is these comparisons, and a checker
    whose decision cannot be made to red is a checker nobody can show is looking at anything.
    """
    ref = '$' + var
    # AN EMPTY LINE CANNOT USE A VALUE, and this is also the comparison the helper operator flips: invert it and every
    # non-empty line stops being looked at, so both finding cases in the self-test go to zero and the subject reds.
    if len(nxt.strip()) == 0:
        return None
    if SUCCESS.search(nxt) or (SUCCESS_CASE.search(nxt) and ref in nxt):
        return 'success'
    if VERDICT_CALL.search(nxt) and ref in nxt:
        return 'verdict'
    if NUMERIC.search(nxt) and ref in nxt:
        return 'numeric'
    if re.match(r'^\s*(?:local\s+)?%s=' % re.escape(var), nxt):
        return 'reassigned'
    return None


def explain_in(path):
    """Every candidate site and its disposition, so an exclusion can be read per site rather than believed as a class."""
    try:
        lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    except OSError:
        return []
    out = []
    for i, line in enumerate(lines):
        m = ASSIGN.match(line)
        if not m:
            continue
        body = m.group('body')
        var = m.group(1)
        if TERNARY.search(body):
            out.append((i + 1, var, 'excluded: a ternary (&& ... || echo), so the status is the echo\'s'))
            continue
        if GREP_COUNT.search(body) and '2>/dev/null' not in body:
            out.append((i + 1, var, 'excluded: grep -c/-q no-match idiom, no hidden file'))
            continue
        if not (DROP_TRUE.search(body) or DEFAULT_ZERO.search(line)):
            out.append((i + 1, var, 'excluded: status kept, no || true / || echo / :-0 on the assignment'))
            continue
        why = None
        for j in range(i + 1, min(i + 25, len(lines))):
            nxt = lines[j]
            kind = use_kind(nxt, var)
            if kind == 'success':
                why = 'tested for success at :%d (%s)' % (j + 1, nxt.strip()[:60])
                break
            if kind == 'verdict':
                why = 'FINDING: verdict call at :%d' % (j + 1)
                break
            if kind == 'numeric':
                why = 'FINDING: numeric comparison at :%d' % (j + 1)
                break
            if kind == 'reassigned':
                why = 'reassigned at :%d before any use' % (j + 1)
                break
        if why is None:
            why = 'never used in the next 25 lines'
        out.append((i + 1, var, why))
    return out


def findings_in(path):
    try:
        lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    except OSError:
        return []
    out = []
    for i, line in enumerate(lines):
        m = ASSIGN.match(line)
        if not m:
            continue
        body = m.group('body')
        # A read whose status is kept is not this shape: `X=$(cmd)` alone is checked by its own `if`/`||` on the next use.
        if not (DROP_TRUE.search(body) or DEFAULT_ZERO.search(line)) or TERNARY.search(body):
            continue
        if GREP_COUNT.search(body) and '2>/dev/null' not in body:
            continue
        var = m.group(1)
        for j in range(i + 1, min(i + 25, len(lines))):
            kind = use_kind(lines[j], var)
            if kind == 'success':
                break
            if kind == 'verdict':
                out.append((i + 1, var, j + 1, 'a verdict call'))
                break
            if kind == 'numeric':
                out.append((i + 1, var, j + 1, 'a numeric comparison'))
                break
            # reassigned: the dropped value never reached anything
            if kind == 'reassigned':
                break
    return out


def self_test():
    ok = fail = 0

    def ck(name, want, got):
        nonlocal ok, fail
        if want == got:
            print('  ok   %s (%s)' % (name, got))
            ok += 1
        else:
            print('  FAIL %s (want %s, got %s)' % (name, want, got))
            fail += 1

    def run(text):
        import tempfile
        d = tempfile.mkdtemp(prefix='swallowed-')
        p = os.path.join(d, 'r.sh')
        open(p, 'w').write(text)
        return len(findings_in(p))

    ck('a dropped read feeding a verdict is a finding', 1,
       run('N=$(grep -c x f 2>/dev/null || true)\nres R1 "r" 1 "saw $N"\n'))
    ck('a grep -c no-match idiom is not a dropped read', 0,
       run('N=$(grep -c x f || true)\nres R1 "r" 1 "saw $N"\n'))
    ck('a ternary is not a dropped read', 0,
       run('U=$(imeup && echo up || echo down)\nres R1 "r" 1 "saw $U"\n'))
    ck('a dropped read feeding a numeric comparison is a finding', 1,
       run('N=$(grep -c x f 2>/dev/null || true); N=${N:-0}\nif [ "$N" -ge 1 ]; then res R1 "r" 1 "e"; fi\n'))
    ck('a read tested for success before its verdict is not a finding', 0,
       run('N=$(grep -c x f || true)\n[ -n "$N" ] || resn R1 "r" "the read failed"\nres R1 "r" 1 "saw $N"\n'))
    ck('a read whose status is kept is not this shape', 0,
       run('N=$(grep -c x f)\nres R1 "r" 1 "saw $N"\n'))
    ck('a value only printed into a message is not a finding', 0,
       run('N=$(grep -c x f || true)\necho "the read said $N"\n'))
    ck('a case statement on the value clears it', 0,
       run('N=$(grep -c x f || true)\ncase "$N" in "") echo none ;; esac\nres R1 "r" 1 "saw $N"\n'))
    print('swallowed_read_check self-test: %d ok, %d wrong' % (ok, fail))
    return 0 if not fail else 2


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--scripts', default=os.path.join(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--baseline', default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                       'swallowed_read_baseline.txt'))
    ap.add_argument('--explain', action='store_true',
                    help='every candidate site and why it was excluded, per site')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if a.explain:
        kept = dropped = 0
        for root, _d, fs in os.walk(a.scripts):
            for f in sorted(fs):
                if not f.endswith('.sh'):
                    continue
                p = os.path.join(root, f)
                for line, var, why in explain_in(p):
                    print('%s:%d %s -> %s' % (os.path.relpath(p, a.scripts), line, var, why))
                    if why.startswith('FINDING'):
                        kept += 1
                    else:
                        dropped += 1
        print('swallowed read explain: %d finding(s), %d excluded site(s)' % (kept, dropped))
        return 0
    keys = {}
    for root, _d, fs in os.walk(a.scripts):
        for f in sorted(fs):
            if not f.endswith('.sh'):
                continue
            p = os.path.join(root, f)
            for line, var, use, kind in findings_in(p):
                keys['%s|%s|%s' % (os.path.relpath(p, a.scripts), var, kind)] = (p, line, var, use, kind)
    if not a.check:
        for rel, (p, line, var, use, kind) in sorted(keys.items()):
            print('%s:%d  %s is read with its status dropped and reaches %s at :%d'
                  % (os.path.relpath(p, a.scripts), line, var, kind, use))
        print('swallowed read: %d finding(s) in %d file(s)'
              % (len(keys), len({k.split('|')[0] for k in keys})))
        return 0
    base = set()
    if os.path.exists(a.baseline):
        for line in open(a.baseline, encoding='utf-8'):
            line = line.rstrip('\n')
            if line.strip() and not line.lstrip().startswith('#'):
                base.add(line)
    new = sorted(k for k in keys if k not in base)
    stale = sorted(k for k in base if k not in keys)
    # NAMED, NOT COUNTED: a new site prints its file, variable and where the value goes, so the reader does not have to
    # find which one moved the number.
    for k in new:
        p, line, var, use, kind = keys[k]
        print('NEW  %s:%d  %s reaches %s at :%d' % (os.path.relpath(p, a.scripts), line, var, kind, use))
    for k in stale:
        print('STALE  %s  is in the baseline and is no longer found: remove the line, the list may only shrink' % k)
    print('swallowed read: %d finding(s), baseline %d, %d new, %d stale'
          % (len(keys), len(base), len(new), len(stale)))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
