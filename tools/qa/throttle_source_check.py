#!/usr/bin/env python3
"""The throttle defers and the commit branch hides, asserted in the source a device row cannot always reach.

WHY THIS EXISTS
  ACCEPT-PY-THROTTLE has to make two keystrokes land inside cancelCompletionNs (70 ms, DirectAccessProps.java:180) to
  measure the deferral, and an adb input cannot promise that: on 2026-12-28 the row reported that its two characters
  arrived further apart than the window, which is a failure of the input and not a verdict about the completion. The
  honest answer to that is an abstention that prints the gap it did make (the publish line now carries gapMs), not a
  hook that widens the window until the row goes green - a row that only passes under a widened window is a row
  measuring the hook, and nothing ships with it.

  So the two facts the device row needs are asserted here, by reading the source that ships:
    * a keystroke inside the throttle window HIDES with reason require-throttle and POSTS the request again, rather than
      dropping it. Both halves matter: the hide is what the row reads, and the post is what makes the last key of a
      burst the one that produces the list.
    * the commit branch HIDES with reason commit, so a row can tell a Tab that committed from a Tab that landed in the
      editor as a newline.
  A device row still owns the timing. This check owns the shape, and it says so rather than pretending to cover both.

WHAT IT ASKS
  In sora-editor/.../EditorAutoCompletion.java, inside the branch that compares against cancelCompletionNs:
    hide("require-throttle"), a pendingCompletion assigned a lambda that calls requireCompletion(), and
    postDelayed(pendingCompletion, waitMs). Any one of the three missing is a finding, because a dropped keystroke and a
    deferred one differ by exactly the post, and a deferral with no hide is invisible to every row.
  Anywhere in the file: hide("commit"). A commit branch that hides with another reason makes ACCEPT-PY-THROTTLE-COMMIT
  unable to tell a commit from a dismissal.

Usage:
  python3 tools/qa/throttle_source_check.py              # check the tree
  python3 tools/qa/throttle_source_check.py --self-test  # prove the check can red, one case per fact
"""
import os
import sys

QA = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(QA))
SOURCE = os.path.join(
    ROOT, 'sora-editor', 'src', 'main', 'java', 'io', 'github', 'rosemoe', 'sora', 'widget', 'component',
    'EditorAutoCompletion.java')

# The comparison the throttle branch is built around. It is the anchor rather than a line number: a line number moves
# with every edit above it, and the whole point of this check is that it keeps holding as the file changes.
# The whole comparison, not the property alone: cancelCompletionNs is also read inside the wait computation a few lines
# down, and an anchor that matches twice would let a copy without the branch still find a branch.
THROTTLE_AT = 'System.nanoTime() - requestTime < editor.getProps().cancelCompletionNs'
# Where the branch ends: the post that makes the deferral real. Read from the same anchor forward, never the whole file,
# because `requireCompletion()` and `hide(` appear in many branches and a whole-file search would pass on any of them.
POST_AT = 'postDelayed(pendingCompletion, waitMs)'
# WHERE THE BRANCH ENDS: its own return. A fixed character window was the first bound here and it is the wrong kind of
# bound - it can be outgrown by a comment. Measured at 5ebbcdb2: the post sits 2793 characters after the anchor because
# the branch carries a documented local-modification marker, so a branch that defers correctly was reported as one that
# drops the keystroke. The return is structural: nothing after it belongs to the branch, and no comment can move it.
RETURN_AT = '\n            return;'
WINDOW = 8000  # fallback only, for a copy whose branch has no return at that indentation


def findings_in(text):
    """The findings for one copy of the source. Pure, so a case can hand it a mutated copy and see it red."""
    out = []
    i = text.find(THROTTLE_AT)
    if i < 0:
        return ['the throttle branch is gone: no comparison against cancelCompletionNs in this file, so a burst is '
                'neither deferred nor reported and both throttle rows measure nothing']
    branch = text[i:i + WINDOW]
    stop = branch.find(RETURN_AT)
    if stop >= 0:
        branch = branch[:stop]
    end = branch.find(POST_AT)
    if end < 0:
        # THE POST IS THE DEFERRAL. Without it the branch hides and returns, which is the defect the row was written
        # for: the last key of a burst produces no request and the list waits for some later key.
        out.append('the throttle branch does not post the deferred request: no %s after the cancelCompletionNs '
                   'comparison, so a throttled keystroke is dropped again' % POST_AT)
    else:
        branch = branch[:end]
        if 'hide("require-throttle")' not in branch:
            out.append('the throttle branch does not hide with reason require-throttle, so no row can see that a '
                       'keystroke was deferred rather than dropped')
        if 'requireCompletion()' not in branch:
            out.append('the deferred request never calls requireCompletion(), so the burst produces no list')
    if 'hide("commit")' not in text:
        out.append('the commit branch does not hide with reason commit, so a row cannot tell a commit from a dismissal')
    return out


def read(path):
    with open(path, 'r', encoding='utf-8') as f:
        return f.read()


def report(findings, label):
    for f in findings:
        print('FINDING %s: %s' % (label, f))
    return 1 if findings else 0


def self_test():
    """The control first, then one case per fact. A check that cannot red is not a check, and a case that reds for the
    wrong reason is worse than one that does not: each case below names the fact it removed and requires that fact in
    the finding."""
    base = read(SOURCE)
    cases = []

    clean = findings_in(base)
    cases.append(('the shipped source', clean == [], 'the tree itself reds: %s' % clean))

    # EACH CASE REMOVES ONE FACT AND REQUIRES THE FINDING THAT NAMES IT. Removing a fact and accepting any finding at all
    # would let a case pass on a finding about a different fact, which is the same mistake as a test asserting only that
    # something failed.
    def without(fragment, why):
        if fragment not in base:
            return None
        return base.replace(fragment, '', 1)

    for fragment, want, label in [
        ('hide("require-throttle");', 'require-throttle', 'no throttle hide'),
        (POST_AT + ';', 'deferred request', 'no post'),
        ('hide("commit");', 'reason commit', 'no commit hide'),
    ]:
        mutated = without(fragment, label)
        if mutated is None:
            cases.append((label, False, 'the fragment %r is not in the source, so this case proves nothing' % fragment))
            continue
        got = findings_in(mutated)
        cases.append((label, any(want in f for f in got),
                      'removing %r did not produce a finding naming %r: %s' % (fragment, want, got)))

    # THE ANCHOR ITSELF. A copy with the comparison removed must be named as the throttle branch being gone, not as three
    # unrelated findings - the difference between "this file no longer has the branch" and "the branch is broken".
    anchorless = base.replace('cancelCompletionNs', 'someOtherProperty')
    got = findings_in(anchorless)
    cases.append(('no anchor', len(got) == 1 and 'throttle branch is gone' in got[0],
                  'a copy with no cancelCompletionNs comparison should name exactly that: %s' % got))

    # A COMMENT MUST NOT BE ABLE TO RED IT. The bound used to be a character count, and a documented marker inside the
    # branch pushed the post past it: the tree's own branch was reported as one that drops the keystroke while the post
    # was there, 2793 characters after the anchor. This case inserts more prose than the old window and requires the
    # shipped shape to stay clean.
    padded = base.replace(POST_AT, ('// a comment line that belongs to nobody\n' * 80) + POST_AT, 1)
    got = findings_in(padded)
    cases.append(('prose inside the branch', got == [],
                  'a long comment before the post was read as a missing post: %s' % got))

    bad = [c for c in cases if not c[1]]
    for label, ok, why in cases:
        print('%-4s %s%s' % ('ok' if ok else 'FAIL', label, '' if ok else ': ' + why))
    print('self-test: %d of %d cases held' % (len(cases) - len(bad), len(cases)))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    path = SOURCE
    if '--file' in argv:
        path = argv[argv.index('--file') + 1]
    if not os.path.exists(path):
        print('FINDING the source is not at %s, so nothing about the throttle or the commit branch was read' % path)
        return 1
    return report(findings_in(read(path)), os.path.basename(path))


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
