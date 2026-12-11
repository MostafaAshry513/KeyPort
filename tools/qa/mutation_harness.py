#!/usr/bin/env python3
"""Every self-test in the tree must be able to fail.

WHY THIS EXISTS
  gate_entry_check.py's self-test printed "45 of 45 cases as expected" over three lines that read WRONG, and exited 0:
  its loop printed WRONG without incrementing the counter the exit read, and its final assertion read ok and buf left
  over from the last iteration. Nothing ever asked that file to fail, so it rotted in place and every run of it said
  the entries were fine. A self-test that cannot fail is worse than no self-test: it is a signature on work nobody did.

WHAT IT DOES
  For every subject - a python module with a self_test, or a *_selftest.sh - it runs the subject and requires exit 0,
  then flips one case and requires a non-zero exit, then puts the tree back. A subject where the flip does not change
  the exit is reported with the file and the case it tried, so a red points at the harness rather than at this runner.

  PYTHON: the flip is a comparison inside self_test, inverted in a copy of the module written into tools/qa (so its
  sibling imports still resolve) and removed afterwards. Candidates are tried in order until one reds the subject; the
  case that did is named by its line and its source text. A module where no comparison can red it is a finding: its
  self-test cannot fail.

  SHELL: the flip is the subject's own sabotage switch, SABOTAGE=1 (or VIOLATION=1 for the ones that spell it that
  way). A *_selftest.sh with no switch is a finding: it has no case that can be flipped, which is the constraint that
  keeps a new harness from joining untested.

WHAT IT IS NOT
  Not a coverage tool and not a proof that the cases are the right ones. It answers one question: would this file tell
  you if the thing it tests broke.

USAGE
  python3 tools/qa/mutation_harness.py                 # every subject
  python3 tools/qa/mutation_harness.py --only NAME     # one file (with or without its extension)
  python3 tools/qa/mutation_harness.py --self-test
"""
import os
import re
import sys
import ast
import glob
import shutil
import tempfile
import subprocess

QA = os.path.dirname(os.path.abspath(__file__))
PY = sys.executable or 'python3'
TIMEOUT = 180

INVERT = {
    'Eq': '!=', 'NotEq': '==', 'Lt': '>=', 'Gt': '<=', 'LtE': '>', 'GtE': '<',
    'Is': 'is not', 'IsNot': 'is', 'In': 'not in', 'NotIn': 'in',
}
ORIGINAL = {v: k for k, v in INVERT.items()}


def subjects():
    out = []
    for p in sorted(glob.glob(os.path.join(QA, '*.py'))):
        if os.path.basename(p) == os.path.basename(__file__):
            continue
        try:
            src = open(p, errors='replace').read()
        except OSError:
            continue
        if re.search(r'^def self_test\s*\(', src, re.M):
            out.append(('python', p))
    for p in sorted(glob.glob(os.path.join(QA, '*_selftest.sh'))):
        out.append(('shell', p))
    return out


def run(cmd, env=None):
    e = dict(os.environ)
    if env:
        e.update(env)
    try:
        p = subprocess.run(cmd, cwd=os.path.dirname(os.path.dirname(QA)), capture_output=True, text=True, timeout=TIMEOUT, env=e)
        return p.returncode, (p.stdout or '') + (p.stderr or '')
    except subprocess.TimeoutExpired:
        return 124, 'timeout after %ds' % TIMEOUT


def py_command(path):
    text = open(path, errors='replace').read()
    return [PY, path, '--self-test'] if '--self-test' in text else [PY, path]


def flip_candidates(src):
    """(line, text, mutated_source) for each single comparison inside self_test that can be inverted."""
    try:
        tree = ast.parse(src)
    except SyntaxError:
        return []
    fn = None
    for node in tree.body:
        if isinstance(node, ast.FunctionDef) and node.name == 'self_test':
            fn = node
            break
    if fn is None:
        return []
    out = []
    for node in ast.walk(fn):
        if not isinstance(node, ast.Compare) or len(node.ops) != 1:
            continue
        want = INVERT.get(type(node.ops[0]).__name__)
        if not want:
            continue
        seg = ast.get_source_segment(src, node)
        if not seg:
            continue
        # the operator as it is written in the segment
        cur = {'Eq': '==', 'NotEq': '!=', 'Lt': '<', 'Gt': '>', 'LtE': '<=', 'GtE': '>=',
               'Is': 'is', 'IsNot': 'is not', 'In': 'in', 'NotIn': 'not in'}[type(node.ops[0]).__name__]
        pat = re.compile(r'(?<![\w=!<>])%s(?![\w=])' % re.escape(cur)) if cur.isalpha() or cur in ('in', 'is') \
            else re.compile(re.escape(cur))
        m = pat.search(seg)
        if not m:
            continue
        mutated_seg = seg[:m.start()] + want + seg[m.end():]
        lines = src.splitlines(keepends=True)
        start = sum(len(l) for l in lines[:node.lineno - 1]) + node.col_offset
        end = start + len(seg)
        out.append((node.lineno, seg.strip()[:70], src[:start] + mutated_seg + src[end:]))
    return out


def check_python(path):
    rc, out = run(py_command(path))
    if rc != 0:
        return False, 'baseline: the subject exits %d before any flip\n%s' % (rc, out.strip()[-600:]), None
    src = open(path, errors='replace').read()
    cands = flip_candidates(src)
    if not cands:
        return False, 'no comparison inside self_test to flip: this self-test cannot be made to fail', None
    stem = os.path.basename(path)[:-3]
    mut = os.path.join(QA, '_mut_%s.py' % stem)
    tried = []
    try:
        for line, seg, mutated in cands[:40]:
            with open(mut, 'w') as f:
                f.write(mutated)
            rc2, out2 = run(py_command(mut))
            tried.append('line %d: %s -> %s' % (line, seg, 'red %d' % rc2 if rc2 else 'still 0'))
            if rc2 != 0:
                return True, '', 'line %d: %s' % (line, seg)
    finally:
        if os.path.exists(mut):
            os.remove(mut)
    return False, 'the flip changed nothing on any of %d candidate(s): %s' % (len(tried), '; '.join(tried[:4])), None


def check_shell(path):
    rc, out = run(['bash', path])
    if rc != 0:
        return False, 'baseline: the subject exits %d before any flip\n%s' % (rc, out.strip()[-600:]), None
    text = open(path, errors='replace').read()
    switches = [v for v in ('SABOTAGE', 'VIOLATION') if v in text]
    if not switches:
        return False, 'no sabotage switch: this self-test has no case that can be flipped', None
    green = []
    # singles first, then all of them together: logcount_selftest's switch is blind on its own and only reds the case it
    # is meant to when its violation case is also on, so the pair is a real candidate rather than a special case.
    envs = [{sw: '1'} for sw in switches]
    if len(switches) > 1:
        envs.append({sw: '1' for sw in switches})
    for env in envs:
        rc2, out2 = run(['bash', path], env)
        if rc2 != 0:
            return True, '', ' '.join('%s=%s' % (k, v) for k, v in sorted(env.items()))
        green.append(' '.join('%s=%s' % (k, v) for k, v in sorted(env.items())))
    return False, '%s left it green: the switch does not red the case it is meant to' % ' and '.join(green), None


def self_test():
    """A subject that cannot fail must be reported, and one that can must be flipped - on fixtures, not the tree."""
    tmp = tempfile.mkdtemp()
    cases = []

    def subject(name, body, shell=False):
        p = os.path.join(tmp, name)
        with open(p, 'w') as f:
            f.write(body)
        return p

    good = subject('good.py', '''import sys
def self_test():
    ok = (1 + 1 == 2)
    print('ok' if ok else 'WRONG')
    return 0 if ok else 1
if __name__ == '__main__':
    sys.exit(self_test())
''')
    rc, out = run(py_command(good))
    cases.append((rc == 0, 'the fixture subject passes before any flip (rc %d)' % rc))

    src = open(good).read()
    cands = flip_candidates(src)
    cases.append((len(cands) == 1, 'one comparison found in self_test to flip (%d)' % len(cands)))
    if cands:
        with open(os.path.join(tmp, 'mut.py'), 'w') as f:
            f.write(cands[0][2])
        rc2, _ = run([PY, os.path.join(tmp, 'mut.py')])
        cases.append((rc2 != 0, 'the flipped copy exits non-zero (rc %d)' % rc2))

    dead = subject('dead.py', '''import sys
def self_test():
    print('45 of 45 cases as expected')
    return 0
if __name__ == '__main__':
    sys.exit(self_test())
''')
    cands = flip_candidates(open(dead).read())
    cases.append((cands == [], 'a self-test with nothing to flip has no candidates (%d)' % len(cands)))

    sab = subject('sab_selftest.sh', '''set -u
[ "${SABOTAGE:-0}" = 1 ] && { echo "case red under sabotage"; exit 1; }
echo "all cases pass"
exit 0
''', shell=True)
    ok, why, name = check_shell(sab)
    cases.append((ok and name == 'SABOTAGE=1', 'a shell subject with a switch is flipped by it (%r)' % (why or name)))

    dead_sh = subject('dead_selftest.sh', 'echo "all cases pass"\nexit 0\n', shell=True)
    ok, why, _ = check_shell(dead_sh)
    cases.append((not ok and 'no sabotage switch' in why, 'a shell subject with no switch is a finding (%r)' % why))

    shutil.rmtree(tmp)
    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('mutation_harness self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    subs = subjects()
    if '--kind' in argv:
        want_kind = argv[argv.index('--kind') + 1]
        subs = [s for s in subs if s[0] == want_kind]
    if '--only' in argv:
        want = argv[argv.index('--only') + 1]
        subs = [s for s in subs if os.path.basename(s[1]).split('.')[0] == want.split('.')[0]]
        if not subs:
            print('no subject named %r' % want, file=sys.stderr)
            return 2
    bad = 0
    for kind, path in subs:
        name = os.path.basename(path)
        ok, why, case = check_python(path) if kind == 'python' else check_shell(path)
        if ok:
            print('  flipped  %-34s %s' % (name, case))
        else:
            bad += 1
            print('  NO FLIP  %-34s %s' % (name, why))
    print('mutation harness: %d subject(s), %d flipped, %d could not be made to fail' % (len(subs), len(subs) - bad, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
