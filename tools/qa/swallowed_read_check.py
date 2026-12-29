#!/usr/bin/env python3
"""A read whose status was dropped, reaching a verdict.

WHY. A row that reads a file and then reports on the product is only as good as the read. The shape this checks for is the
one dev E named on 23 Dec and the fixer triaged on 24 Dec: a value taken from a command substitution whose exit status
was thrown away - `X=$(grep -c ... || true)`, `X=$(... 2>/dev/null || echo)`, or `X=${X:-0}` on top of one - and then used
to decide a row, with no test of the read's own success in between. A failed read becomes "nothing found", which is a
product fact the row never observed, and the row prints it as a verdict.

WHAT COUNTS AS A SUCCESS TEST, and it has to be one of these to clear a site:
  [ -n "$X" ]   [ -z "$X" ]   [ -s "$F" ]   [ -f "$F" ]   [ -e "$F" ]   case "$X" in
A site is a finding when the first use of the value after its assignment is a verdict use: the STATUS argument of a
res/resm call - a bare `$X`, or a test expression such as `$([ "$NL" = "$CR" ] && echo 1 || echo 0)`, where the value can
sit on either side of the comparison - or a numeric comparison on it (-eq -ne -lt -le -gt -ge) in any `[ ... ]` test on
that line. A value that is only named in the evidence argument, or echoed into a message, is not a finding: a sentence
can say the read failed, a verdict cannot.

TWO SHAPES THAT WERE INVISIBLE, and both are in the self-test so a later edit cannot quietly bring them back: a status
argument that OPENS with a command substitution was never examined at all (`res ID "f" $([ "$NL" = "$CR" ] && echo 1 ||
echo 0)` - the argument starts with `$(` and the value is inside it), and a comparison test that captures only its LEFT
operand cannot see a value on the right (`[ "$after" -gt "$before" ]`). With both fixed the census on this tree is 62
sites, and it holds the two sites this change was built to find: replace_bytes_rows.sh:189 CR and r12_rows.sh:350 R_NEW.

USAGE  swallowed_read_check.py [--scripts DIR] [--check] [--self-test]
"""
import argparse
import os
import re
import sys

# EVERY ASSIGNMENT ON THE LINE, NOT ONLY THE FIRST. The pattern used to anchor at the start of the line with
# re.match, so `A=$(...); B=$(... || true)` hid B entirely - and B was the value the row judged with. Measured on
# the tree 2026-12-25: two sites, r12_rows.sh:350 and replace_bytes_rows.sh:189, both real and both invisible.
ASSIGN = re.compile(r'(?:local\s+)?([A-Za-z_][A-Za-z0-9_]*)=\$\((?!\()(?P<body>.*?)\)(?=\s*(?:;|$))')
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
# THE STATUS ARGUMENT, NOT THE LINE. `res ID FEATURE STATUS EVIDENCE`: a value that appears in the evidence sentence is a
# sentence about the read, which this module says is not a finding - and the old test was `ref in nxt`, so once more
# assignments were examined it called six evidence uses findings. resn carries no status argument at all, so a value in a
# resn is evidence by construction.
VERDICT_CALL = re.compile(r'\b(?:res|resm)\s+(?:"[^"]*"|\S+)\s+(?:"[^"]*"|\S+)\s+"?\$\{?([A-Za-z_][A-Za-z0-9_]*)')
# A COMPARISON IS A VERDICT USE, WHEREVER IT SITS. The most common status argument in this tree is a test expression -
# `res ID FEATURE $([ "$NL" = "$CR" ] && echo 1 || echo 0) EVIDENCE` - so a value compared inside it decides the row and
# never starts the argument. Without this, rule 3 lost replace_bytes_rows.sh:189 CR, the second of the two sites the
# change was built to find: the census reported it as gone and the tree had not changed at all.
COMPARISON = re.compile(r'\[\s+"?\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?(?::-[0-9]+)?\}?"?\s+(?:-(?:eq|ne|lt|le|gt|ge)|!?=)\s')
NUMERIC = re.compile(r'\[\s+"?\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?(?::-?[0-9]+)?\}?"?\s+-(?:eq|ne|lt|le|gt|ge)\s')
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
    # THE COMPARED VALUE HAS TO BE THIS ONE. `res ID "f" $OTHER "saw $X"` and `[ "$NEB" -gt 0 ]` on a line that merely
    # mentions X both used to count, because the test was "the pattern matched somewhere" plus "X is on the line". That
    # is the same false positive as the eleven-of-nine census: a pattern about one variable, credited to another.
    if re.search(r'\b(?:res|resm)\s+(?:"[^"]*"|\S+)\s+(?:"[^"]*"|\S+)\s+"?\$\{?'
                 + re.escape(var) + r'(?![A-Za-z0-9_])', nxt):
        return 'verdict'
    # EITHER SIDE, THE SAME AS THE STATUS ARGUMENT. `[ "$after" -gt "$before" ]` decides with `before`, and a test that
    # captures the left operand only cannot see it - which dropped rotate_rows.sh before and run_f01_f22.sh RFCH from the
    # census while the code that reads them had not changed at all.
    for blk in re.finditer(r'\[[^\]]*\]', nxt):
        seg = blk.group(0)
        if (re.search(r'\$\{?' + re.escape(var) + r'\}?(?![A-Za-z0-9_])', seg)
                and re.search(r'-(?:eq|ne|lt|le|gt|ge)\b', seg)):
            return 'numeric'
    # A COMPARISON INSIDE THE STATUS ARGUMENT IS THE STATUS ARGUMENT. `res ID FEATURE $([ "$NL" = "$CR" ] && echo 1 || echo 0)`
    # decides the row with CR, and the argument starts with `$(` rather than with the value. Narrow on purpose: the test
    # applies only to a comparison that sits inside a res/resm call on this line, which is what the status argument is -
    # a comparison in an ordinary `if` elsewhere is a branch, not this row's verdict.
    vm = re.search(r'\b(?:res|resm)\s', nxt)
    if vm and '$(' in nxt[vm.end():]:
        # EVERY comparison in the argument, not only the first: a status expression chains them, and the value this site
        # is about is usually the third or fourth - `[ "$B" = 1 ] && [ "$EX" = 1 ] && [ "$NL" = "$CR" ]`.
        # EITHER SIDE OF THE COMPARISON. `[ "$NL" = "$CR" ]` decides the row with CR, and CR is the right operand - a
        # pattern that captures only the left one loses exactly the site this change was built to find.
        for blk in re.finditer(r'\[[^\]]*\]', nxt[vm.end():]):
            seg = blk.group(0)
            if (re.search(r'\$\{?' + re.escape(var) + r'\}?(?![A-Za-z0-9_])', seg)
                    and re.search(r'-(?:eq|ne|lt|le|gt|ge)\b|!?=', seg)):
                return 'numeric'
    # `X=${X:-0}` CARRIES THE VALUE; IT DOES NOT REPLACE IT. This used to answer 'reassigned', which ended the walk, so
    # the idiom the module docstring names was excluded whenever an author wrote the default on its own line - and found
    # when the same two statements shared a line. Same semantics, opposite verdicts, decided by a newline.
    if re.match(r'^\s*(?:local\s+)?%s=\$\{%s:-' % (re.escape(var), re.escape(var)), nxt):
        return None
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
        # EVERY MATCH ON THE LINE, the same walk findings_in does: an explanation that looks at a different population
        # than the check is an explanation of something else.
        for m in ASSIGN.finditer(line):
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
        # EVERY MATCH ON THE LINE: a second assignment on the same line is a site like any other.
        for m in ASSIGN.finditer(line):
            body = m.group('body')
            var = m.group(1)
            # A read whose status is kept is not this shape: `X=$(cmd)` alone is checked by its own `if`/`||` on the next
            # use. A defaulting step (`X=${X:-0}`) on the assignment line is the same dropped read with the default
            # written next to it, which is why it counts as a site rather than as a status.
            if not (DROP_TRUE.search(body) or DEFAULT_ZERO.search(line)) or TERNARY.search(body):
                continue
            if GREP_COUNT.search(body) and '2>/dev/null' not in body:
                continue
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
       run('N=$(grep -c x f 2>/dev/null || true)\nres R1 "r" $([ "$N" -ge 1 ] && echo 1 || echo 0) "saw $N"\n'))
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
    # THE TWO SHAPES THIS CHANGE WAS BUILT ON, plus the three ways a widened rule could lie about a line.
    ck('a value on the right of a comparison inside a $( status argument is a finding', 1,
       run('N=$(grep -c x f 2>/dev/null || true)\nres R1 "r" $([ "$B" = 1 ] && [ "$N" = 0 ] && echo 1 || echo 0) "e"\n'))
    ck('a || echo 0 fallback feeding a numeric comparison is a finding', 1,
       run('N=$(grep -c x f 2>/dev/null || echo 0)\n[ "$N" -ge 1 ] && ok=1\n'))
    ck('an arithmetic assignment is not a dropped read', 0,
       run('N=$((1+2))\nres R1 "r" $([ "$N" -ge 1 ] && echo 1 || echo 0) "e"\n'))
    ck('a value only named in the evidence argument is not a finding', 0,
       run('N=$(grep -c x f 2>/dev/null || true)\nres R1 "r" 1 "saw $N"\n'))
    ck('a comparison on another value on the same line is not this one', 1,
       run('A=$(grep -c x f 2>/dev/null || true); B=$(grep -c y f 2>/dev/null || true)\n[ "$B" -gt 0 ] && ok=1\n'))
    print('swallowed_read_check self-test: %d ok, %d wrong' % (ok, fail))
    return 0 if not fail else 2


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--scripts', default=os.path.join(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--baseline', default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                       'swallowed_read_check_baseline.txt'))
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
                # THE KEY IS FILE|VARIABLE. NOT THE LINE, AND NOT THE KIND. A line number moves whenever anything above
                # it is edited; the kind moves whenever a rule learns to see the same site a better way, and on this tree
                # 2026-12-25 that alone would have reported 12 sites as new and 12 as stale without one line of app-side
                # code changing. A third field may follow the variable in the baseline and is read as a note, so an
                # existing line keeps the wording it was recorded with.
                keys['%s|%s' % (os.path.relpath(p, a.scripts), var)] = (p, line, var, use, kind)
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
                # FILE|VARIABLE, whatever note follows: a line recorded before this key was simplified still counts.
                base.add('|'.join(line.split('|')[:2]))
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
