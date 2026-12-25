#!/usr/bin/env python3
"""An exit status is the verdict. A pipeline's last command's status is not.

WHY THIS EXISTS
    On 2026-12-25 a check was reported as passing on a tree where it exits 1: the status had been read from
    `python3 tools/qa/env_reads_check.py 2>&1 | tail -2; echo rc=$?`, which is tail's status. The check was right
    the whole time and the harness could not see it - and the same shape, one line up, is a workflow step that
    pipes a check into a filter and then decides on the step's status. A red direction nobody has ever seen is the
    same defect as a row that cannot fail, which is what this directory exists to stop.

WHAT IT REDS ON, AS A SHAPE RATHER THAN AS TODAY'S INSTANCES
    1. `$?` read on the same line after a single pipe, in a file that does not set pipefail: the status is the
       filter's, so a failing command on the left is invisible.
    2. `X=$(cmd | filter)` whose status is then read, on the same line or the next: same thing inside a
       substitution.
    Both are always defects, in every script, whatever the command does. Neither has an instance in the tree today
    (223 shell files, 23 workflows, 2,220 piped lines), which is the cheapest moment to install the guard and the
    worst moment to trust it - so its self-test writes each shape into a scratch file and watches this file red on
    it, then deletes it and watches it go green.

WHAT IT REPORTS AND DOES NOT RED ON, AND WHY THAT IS NOT A HOLE
    3. Every function whose callers branch on its status, split into the ones whose failure paths PROPAGATE (an
       explicit `return N`, `|| return $?`, or a last statement that is a real command) and the ones that FALL
       THROUGH to success (`return 0`, `sleep`, `echo` as the last statement with nothing forcing a failure out).
       Measured on 2026-12-25: 987 such functions, 767 propagate, 220 fall through.
    It is a table because the shape is not a defect on its own. `txt()` taps and returns 0 on purpose, and half the
    tree calls it that way; reding on all 220 would be wallpaper, and a lint that reds on 220 benign sites is one
    nobody reads. What the table is for is the question that actually has an answer: when a caller DOES branch on a
    helper, can the helper ever tell it something went wrong? A name on the fall-through list is a claim to check,
    not a verdict - the `tapt` that started this file propagates correctly through `|| return $?`, and reading only
    its last line would have called it a defect.

WHAT THIS FILE TAUGHT ITS OWN AUTHOR, WRITTEN DOWN BECAUSE IT COST A DAY
    In this tree, a regex over row scripts is a way to FIND CANDIDATES, never a way to COUNT A POPULATION. The table
    below was produced by one, and the number it produced was wrong four times in one afternoon: 220 helpers became 163
    when a one-line definition stopped counting as its own caller; 37 rows that could not notice a lost text injection
    became 9 became 5 became 1 as they were read, because `rowdump` is a screen read the pattern did not know and
    `gitcmd_amend_ok "$SUBJ" "$MSG"` compares the typed text through a variable rather than a literal; and a bucket
    claimed safe because "the caller distinguishes the failure" turned out to be mostly callers that ignore it or
    swallow it with `|| true`. Every one of those numbers was shippable and every one was wrong.

    So: read the sample before acting on a count, treat a swallow (`|| true`, `|| :`, `|| ok=1`) as NOT using the
    status, do not count a comment as a call site, and know the wrappers before believing a row does not read the
    screen. A reader that does not know the tree invents defects, and an invented defect is the same failure as a
    check that cannot fail, pointing the other way.

USAGE
    python3 tools/qa/exit_status_check.py            the two shapes (red) and the table (reported)
    python3 tools/qa/exit_status_check.py --self-test  proves both directions on files it writes
"""
import argparse
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
FILTERS = r'(tail|head|grep|egrep|fgrep|cut|wc|tee|sort|uniq|awk|sed|tr|xargs)'
PIPE_INTO_FILTER = re.compile(r'(?<!\|)\|(?!\|)\s*' + FILTERS + r'\b')
STATUS_VAR = r'(?:rc|st|status|_rc)'
ASSIGN_PIPE = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)=\$\(([^)]*)\)')
ALWAYS_OK = re.compile(r'^\s*(sleep|echo|printf|true|:|return\s+0)\b')
RISKY = re.compile(r'\b(adb|python3|grep|curl|git|timeout|pkill|uiautomator|awk|sed|sha1sum|mktemp)\b')


def shell_files(root):
    out = []
    for base, _dirs, files in os.walk(os.path.join(root, 'tools', 'qa')):
        for f in files:
            if f.endswith('.sh') or f.endswith('.inc.sh'):
                out.append(os.path.join(base, f))
    return sorted(out)


def sets_pipefail(lines):
    for l in lines:
        if l.lstrip().startswith('#'):
            continue
        if re.search(r'set\s+-[a-z]*o\s+pipefail', l) or 'set -o pipefail' in l:
            return True
    return False


def status_shapes(path, text):
    """[(line, sentence)] for the two shapes that are always defects."""
    lines = text.split('\n')
    pf = sets_pipefail(lines)
    out = []
    for i, l in enumerate(lines, 1):
        s = l.strip()
        if not s or s.startswith('#') or not PIPE_INTO_FILTER.search(s):
            continue
        # 2 BEFORE 1: a substitution whose status is read IS also "a $? after a pipe" on the same line, and the
        # specific shape is the one worth naming - the reader has to see that the status is the assignment's.
        m = ASSIGN_PIPE.match(s)
        if m and PIPE_INTO_FILTER.search(m.group(2)):
            nxt = lines[i].strip() if i < len(lines) else ''
            reads_it = (re.search(r'%s=\$\?' % STATUS_VAR, s) or
                        re.match(r'^%s=\$\?' % STATUS_VAR, nxt) or
                        re.match(r'^%s=' % STATUS_VAR, nxt))
            if reads_it and not pf:
                out.append((i, 'reads the status of a substitution whose last command is %s, so a failure on the '
                               'left of the pipe never reaches the status it reads, and this file sets no pipefail'
                            % PIPE_INTO_FILTER.search(m.group(2)).group(1)))
                continue
        # 1. status read on the same line after the pipe
        after = s[PIPE_INTO_FILTER.search(s).end():]
        if not pf and re.search(r';\s*%s=\$\?' % STATUS_VAR, after):
            out.append((i, 'reads $? after a pipe into %s, so the status is the filter\'s, and this file sets no '
                           'pipefail: the command on the left can fail and the line still reads success'
                        % PIPE_INTO_FILTER.search(s).group(1)))
    return out


def functions(text):
    """[(name, body, line)] with braces matched, because a one-line function is the common shape here."""
    out = []
    for m in re.finditer(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{', text, re.M):
        i, depth = m.end() - 1, 0
        while i < len(text):
            if text[i] == '{':
                depth += 1
            elif text[i] == '}':
                depth -= 1
                if depth == 0:
                    break
            i += 1
        out.append((m.group(1), text[m.end():i], text[:m.start()].count('\n') + 1, m.start(), i + 1))
    return out


def callers_branch(name, text, start=None, end=None):
    """Does anything OUTSIDE this function branch on its status?

    THE DEFINITION IS NOT A CALLER. A one-line function is the common shape here, so `run() { tap || echo failed; }`
    matched its own body against `\brun\b...\|\|` and every function that guards on anything counted as a caller of
    itself. The span is cut out before the search.
    """
    if start is not None and end is not None:
        text = text[:start] + text[end:]
    n = re.escape(name)
    return any(re.search(p, text, re.M) for p in (
        r'\b%s\b[^;\n]*\|\|' % n, r'\b%s\b[^;\n]*&&' % n, r'\bif\s+(?:!\s+)?%s\b' % n,
        r'\b%s\b[^;\n]*;\s*%s=\$\?' % (n, STATUS_VAR)))


def helper_table(root):
    """(propagate, fall_through) lists of (file, line, name, last statement)."""
    prop, fall = [], []
    for p in shell_files(root):
        text = open(p, errors='replace').read()
        for name, body, line, start, end in functions(text):
            stmts = [s.strip() for s in re.split(r';\n|;\s|\n', body) if s.strip() and not s.strip().startswith('#')]
            if not stmts or not callers_branch(name, text, start, end):
                continue
            propagates = (re.search(r'\|\|\s*return\b|return\s+\$\?|return\s+[1-9]', body) is not None or
                          ALWAYS_OK.match(stmts[-1]) is None)
            (prop if propagates else fall).append((os.path.relpath(p, root), line, name, stmts[-1][:70]))
    return prop, fall


def self_test():
    import tempfile
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, 'tools', 'qa'))

    def write(body):
        p = os.path.join(d, 'tools', 'qa', 'x.sh')
        open(p, 'w').write(body)
        return status_shapes(p, body)

    # THE TWO SHAPES, EACH ONE ON ITS OWN, AND THE CLEAN FILE BETWEEN THEM. A guard that cannot be made to red on
    # the shape it names is not a guard, so each case below is the shape and nothing else.
    r = write('out=$(python3 tools/qa/x.py | tail -1); rc=$?\n')
    case('a substitution whose status is read after a pipe is a red',
         len(r) == 1 and 'substitution' in r[0][1], r)
    r = write('python3 tools/qa/x.py | tail -1; rc=$?\n')
    case('$? read after a pipe is a red',
         len(r) == 1 and 'after a pipe' in r[0][1], r)
    r = write('set -o pipefail\nout=$(python3 tools/qa/x.py | tail -1); rc=$?\n')
    case('the same line under pipefail is not a red', r == [], r)
    r = write('out=$(python3 tools/qa/x.py)\nrc=$?\n')
    case('a substitution with no pipe is not a red', r == [], r)
    r = write('# a comment: python3 tools/qa/x.py | tail -1; rc=$?\nout=$(python3 tools/qa/x.py | head -1)\n')
    case('a piped command whose status is not read is not a red', r == [], r)
    # THE TABLE, ON A FILE WRITTEN TO HAVE BOTH KINDS IN IT.
    p = os.path.join(d, 'tools', 'qa', 'y.sh')
    open(p, 'w').write(
        'tap() { adb shell input tap 1 1; sleep 1; return 0; }\n'
        'good() { adb shell input tap 1 1 || return $?; sleep 1; return 0; }\n'
        'run() { tap || echo failed; }\n'
        'run2() { good || echo failed; }\n')
    prop, fall = helper_table(d)
    case('a helper whose failure falls through is on the fall-through list',
         [x[2] for x in fall] == ['tap'], fall)
    case('a helper that propagates is on the other list', [x[2] for x in prop] == ['good'], prop)
    case('a helper nobody branches on is in neither list',
         'run' not in [x[2] for x in prop] + [x[2] for x in fall] and
         'run2' not in [x[2] for x in prop] + [x[2] for x in fall], (prop, fall))
    print('exit_status_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--repo', default=ROOT)
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--quiet-table', action='store_true', help='the two shapes only, no helper table')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    bad = 0
    for p in shell_files(a.repo):
        rel = os.path.relpath(p, a.repo)
        for line, why in status_shapes(p, open(p, errors='replace').read()):
            print('DEFECT: %s:%d %s' % (rel, line, why))
            bad += 1
    prop, fall = ([], []) if a.quiet_table else helper_table(a.repo)
    if not a.quiet_table:
        # THE TABLE IS PRINTED, NOT COUNTED. A fall-through helper is a claim to check, not a verdict: txt() returns 0
        # on purpose and 220 of these exist, so reding on them would be the wallpaper this lane refuses.
        print('helpers whose callers branch on their status: %d propagate, %d fall through'
              % (len(prop), len(fall)))
        for rel, line, name, last in fall:
            print('  FALLS THROUGH %s:%d %s  (last: %s)' % (rel, line, name, last))
    print('exit status: %d defect(s) in the two shapes; %d helper(s) reported, none counted'
          % (bad, len(fall)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
