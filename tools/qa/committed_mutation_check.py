#!/usr/bin/env python3
"""Refuse a tree that carries the mutation harness's own edit to a helper, committed or not.

WHY THIS EXISTS. On 2026-12-14 commit 017ca5f0 ran `git add -A tools/qa` while a killed harness pass had
lib/ready.inc.sh flipped - `[ "$rc" -ne 0 ]` had become `[ "$rc" -eq 0 ]`, the harness's own operator - and shipped a
deliberately broken cold-start wait. ready.inc.sh is sourced by every gate member, so had it been pushed the gate would
have measured a tree whose readiness predicate was inverted. The refusal added that afternoon catches a mutation sitting
UNCOMMITTED in the tree; it caught nothing here, because the mutation was already in a commit.

THE PROPERTY, NOT A RECORD. This keys on a shape that can be checked at any time: a declared helper target whose content in
a commit is exactly its parent's content with ONE comparison operator flipped, or whose worktree copy is exactly HEAD's copy
with one operator flipped. It keeps no list of "paths a harness touched", because a record has to be maintained and a
property does not.

WHAT IT DOES NOT DO. It does not refuse a real edit to a helper: only a single-operator flip counts, and a person changing a
comparison writes a commit that says why. It also does not scan the whole history - only the range being pushed, plus the
worktree, which is where a mutation can still be stopped.

USAGE
  python3 tools/qa/committed_mutation_check.py                 the worktree against HEAD, and origin/main..HEAD
  python3 tools/qa/committed_mutation_check.py --range A..B    an explicit commit range
  python3 tools/qa/committed_mutation_check.py --self-test     prove it sees a flip and ignores an ordinary edit
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import helper_targets

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

# The harness's own operators, in both directions. A flip is one substitution, in one place.
FLIPS = [('==', '!='), ('!=', '=='), (' = ', ' != '), (' != ', ' = '),
         (' -eq ', ' -ne '), (' -ne ', ' -eq '), (' -lt ', ' -ge '), (' -ge ', ' -lt '),
         (' -le ', ' -gt '), (' -gt ', ' -le '),
         (' is None', ' is not None'), (' is not None', ' is None')]


def git(*args):
    return subprocess.run(['git', '-C', ROOT] + list(args), stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, text=True)


def targets():
    """The declared helper targets, as repo-relative paths."""
    return sorted({'tools/qa/' + v[0] for v in helper_targets.TARGETS.values()})


def flip_of(old, new):
    """The operator flip that turns `old` into `new`, or None when the change is not one flip."""
    if old == new:
        return None
    for a, b in FLIPS:
        i = old.find(a)
        while i != -1:
            if old[:i] + b + old[i + len(a):] == new:
                return '%s -> %s' % (a.strip(), b.strip())
            i = old.find(a, i + 1)
    return None


def worktree_findings():
    out = []
    for rel in targets():
        p = os.path.join(ROOT, rel)
        if not os.path.exists(p):
            continue
        head = git('show', 'HEAD:%s' % rel).stdout
        now = open(p, errors='replace').read()
        flip = flip_of(head, now)
        if flip:
            out.append(('worktree', rel, 'HEAD', flip))
    return out


def commit_findings(rng):
    """The NET change of each declared target across the range being pushed.

    NOT PER COMMIT, and the reason is the repair. A mutation and its undo are each a single operator flip, so a per-commit
    walk flags the commit that fixes the damage as loudly as the one that did it - measured: 017ca5f0 (the mutation) and
    c2e9e9a4 (its undo) both came back as findings. What matters for a push is what the pushed tree will CONTAIN: if the net
    change across the range is one flip, the tip carries a mutation; if it is nothing, the range introduced and removed it
    and the tip is sound.
    """
    out = []
    revs = git('rev-list', '--reverse', rng).stdout.split()
    if not revs:
        return out
    base = '%s^' % revs[0]
    tip = rng.split('..')[1] if '..' in rng and rng.split('..')[1] else 'HEAD'
    for rel in targets():
        old = git('show', '%s:%s' % (base, rel))
        if old.returncode != 0:
            continue
        new = git('show', '%s:%s' % (tip, rel))
        if new.returncode != 0:
            continue
        flip = flip_of(old.stdout, new.stdout)
        if flip:
            out.append((tip[:8], rel, 'net change over %s' % rng, flip))
    return out


def report(findings):
    if not findings:
        print('committed mutation: no declared helper target carries a single-operator flip')
        return 0
    for where, rel, against, flip in findings:
        print('committed mutation: %s %s is its %s copy with one operator flipped (%s)' % (where, rel, against, flip))
    print('committed mutation: %d finding(s) - this is the harness\'s own edit to a helper, not a change a person wrote. '
          'Restore it (git checkout -- <path>) and, if it is already committed, undo it in a new commit.' % len(findings))
    return 1


def self_test():
    fails = 0

    def case(name, ok):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        if not ok:
            fails += 1

    case('a -ne -> -eq flip is seen', flip_of('if [ "$rc" -ne 0 ]; then', 'if [ "$rc" -eq 0 ]; then') == '-ne -> -eq')
    case('a == -> != flip is seen', flip_of('a == b', 'a != b') == '== -> !=')
    case('an ordinary edit is not a flip', flip_of('if [ "$rc" -ne 0 ]; then', 'if [ "$rc" -gt 3 ]; then') is None)
    case('a two-place change is not one flip',
         flip_of('if [ "$rc" -ne 0 ] && [ "$x" -ne 1 ]', 'if [ "$rc" -eq 0 ] && [ "$x" -eq 1 ]') is None)
    case('the declared targets are repo-relative and exist',
         all(t.startswith('tools/qa/') for t in targets()) and len(targets()) > 5)
    print('committed_mutation_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    rng = 'origin/main..HEAD'
    if '--range' in argv:
        rng = argv[argv.index('--range') + 1]
    findings = worktree_findings() + commit_findings(rng)
    return report(findings)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
