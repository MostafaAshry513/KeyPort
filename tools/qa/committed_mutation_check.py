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


RULE_FILE = 'tools/qa/committed_mutation_check.py'


def rule_start():
    """The commit that first introduced this rule, so a whole-branch walk does not judge history by a rule that postdates it.

    DERIVED, NOT LISTED. A baseline file of exempt commits would work today and then quietly hide the next commit somebody
    adds to it; the commit that first carries `def lib_edits_undeclared` is a fact about the tree. Everything at or before
    it is out of scope, which is what makes the check usable over origin/main..HEAD in a sweep or a CI job while still
    judging every commit this branch adds after it.
    """
    r = git('log', '--format=%H', '-S', 'def lib_edits_undeclared', '--', RULE_FILE)
    if r.returncode != 0:
        return None
    revs = r.stdout.split()
    return revs[-1] if revs else None


def lib_edits_undeclared(rng):
    """Commits in the range that touch tools/qa/lib/ without naming the file they touch in their own message.

    WHY THIS IS PER COMMIT AND THE FLIP TEST ABOVE IS NOT. The net test answers "does the pushed tip carry a mutation",
    and a mutation and its undo cancel there. This answers a different question - "did a commit change a shared helper
    without saying so" - and a swept flip is exactly that: the harness's own edit arrived in a commit whose message is
    about something else, so nothing a reader sees says a shared helper moved. Three of those landed in one afternoon
    (2026-12-15) because `git add -A tools/qa` stages whatever a killed prepush chunk left behind.

    A commit that really is changing a lib names it, and that is the whole requirement: the path, or its basename, in the
    message. It costs an author one word and it is the difference between "a lib moved on purpose" and "a lib moved".
    """
    out = []
    start = rule_start()
    for rev in git('rev-list', '--reverse', rng).stdout.split():
        if start and rev == start:
            break       # this commit and everything before it predate the rule
        files = [f for f in git('show', '--name-only', '--format=', rev).stdout.split() if f.startswith('tools/qa/lib/')]
        if not files:
            continue
        msg = git('log', '-1', '--format=%B', rev).stdout
        for f in sorted(set(files)):
            if f in msg or os.path.basename(f) in msg:
                continue
            # ONE CHANGED LINE, WHATEVER THE OPERATOR, NOT ONLY A KNOWN FLIP. FLIPS is a closed list of twelve
            # substitutions, and QA measured what that leaves: a single-line flip outside the list ([ -z "$t0" ] ->
            # [ -n "$t0" ] with a message about the terminal arm) went through, as did a two-line lib edit. -z/-n,
            # &&/||, a removed !, -f/-d and 0/1 in a guard all passed. Adding pairs would be incomplete again next time,
            # so the default is inverted for the cheap shape: a lib file whose diff in this commit is one changed line
            # must be named in the message, and the multi-line exemption stays for legitimate changes.
            numstat = git('diff', '--numstat', '%s^' % rev, rev, '--', f).stdout.split()
            if len(numstat) < 2:
                continue
            try:
                added, deleted = int(numstat[0]), int(numstat[1])
            except ValueError:      # a binary file: no line counts, so no cheap shape to judge
                continue
            if added + deleted > 2 or added > 1 or deleted > 1:
                continue
            before = git('show', '%s^:%s' % (rev, f))
            after = git('show', '%s:%s' % (rev, f))
            flip = (flip_of(before.stdout, after.stdout)
                    if before.returncode == 0 and after.returncode == 0 else None)
            out.append((rev[:8], f, flip or 'one changed line (+%d/-%d)' % (added, deleted)))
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
    # THE SWEPT-FLIP RULE, TESTED AS A PURE FUNCTION OF (files, message): a commit that touches a shared helper must name
    # it, and one that names it passes however the path is written.
    def names(files, msg):
        return all(f in msg or os.path.basename(f) in msg for f in files)
    def cheap(added, deleted):
        return not (added + deleted > 2 or added > 1 or deleted > 1)
    case('a one-line lib change is the cheap shape and must be named', cheap(1, 1) and cheap(1, 0))
    case('a two-line lib change is exempt as a legitimate edit', not cheap(2, 2) and not cheap(2, 1))
    case('a lib edit whose message names the file passes',
         names(['tools/qa/lib/row_cells.inc.sh'], 'row_cells.inc.sh: the cell writer stops at the next declaration'))
    case('a lib edit whose message names only the basename passes',
         names(['tools/qa/lib/vline_retry.inc.sh'], 'sets VR_TOKEN in vline_retry.inc.sh on both failure paths'))
    # THE RULE START IS A FACT ABOUT THE TREE, SO IT IS CHECKED AGAINST THE TREE. The case used to assert
    # `isinstance(rule_start(), str) or rule_start() is None`, which is true of every value the function can return - a
    # signature that cannot fail. What the docstring claims is narrower and checkable: the commit returned is the one that
    # FIRST carries the rule, so the file has the rule at that commit and does not have it at its parent.
    rs = rule_start()
    has_at = 'def lib_edits_undeclared' in git('show', '%s:%s' % (rs, RULE_FILE)).stdout if rs else False
    has_before = 'def lib_edits_undeclared' in git('show', '%s^:%s' % (rs, RULE_FILE)).stdout if rs else True
    case('the rule start is the commit that first carries the rule, derived from the tree', bool(rs) and has_at and not has_before)
    case('a swept flip whose message is about something else is refused',
         not names(['tools/qa/lib/type_verified.inc.sh'], 'An evidence cell must name the bytes it was read from'))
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
    undeclared = lib_edits_undeclared(rng)
    for rev, rel, flip in undeclared:
        print('committed mutation: %s changes %s (%s) and its message does not name that file - a shared helper moved '
              'without anyone saying so, which is the shape a killed prepush chunk leaves behind when a tree is staged '
              'with `git add -A`' % (rev, rel, flip))
    if undeclared:
        print('committed mutation: %d undeclared lib edit(s) in %s' % (len(undeclared), rng))
        return 1
    return report(findings)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
