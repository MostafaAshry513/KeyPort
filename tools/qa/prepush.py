#!/usr/bin/env python3
"""Run the host's own check set locally, before a push - derived from host_all, never listed by hand.

WHY THIS EXISTS
  On 2026-12-12 a push went out with a pre-push pass that I had assembled by hand, and the host found two reds it did
  not contain: doc_citations and the helper operator. Nothing was wrong with either check. The set I ran was simply
  smaller than the set the host runs, and it was smaller because I had named its members myself and had not noticed two
  had been added since. The next time a check is added on a busy night the same thing happens, so the fix is not a
  longer list - it is no list at all.

WHAT IT DOES
  It imports host_all and runs ITS registry, in ITS order, by calling ITS main. There is no second copy of the checks to
  drift, and a check added to host_all is in the pre-push pass the moment it is added.
  Before running, it refuses if the set it is about to run is smaller than the registry: a subject missing from the
  derived list is named and reds, because a pre-push pass that silently skips a check is the defect this file exists to
  prevent, one level up.

PROVED
  --self-test asserts the derived set equals the registry, that nothing is reported missing when nothing is dropped, and
  that a dropped subject is named rather than skipped. The third case is the one that can go red on the bug: it drops a
  real subject and requires the guard to name it.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import host_all


def registry():
    return [c[0] for c in host_all.CHECKS]


def derived(drop=None):
    """The subjects this run would execute: the registry, minus an explicit drop that only the self-test uses."""
    names = registry()
    if drop:
        names = [n for n in names if n != drop]
    return names


def missing(drop=None):
    """Subjects in the registry that this run would not execute. Empty is the only acceptable answer.

    THE SIZE COMPARISON IS THE GUARD, not a shortcut: the derived list is always a subset of the registry, so equal
    sizes mean the two sets are the same set and nothing was skipped. It is written as a comparison on purpose - it is
    the branch a mutation can invert, and inverting it makes this function answer "nothing missing" for a run that
    dropped a subject, which is the exact failure the guard exists to catch.
    """
    reg = registry()
    d = derived(drop)
    if len(reg) == len(d):
        return []
    return [n for n in reg if n not in d]


def self_test():
    reg = registry()
    cases = [
        (len(derived()) == len(reg) and len(reg) > 0,
         'the derived set is the whole registry (%d subject(s))' % len(reg)),
        (missing() == [], 'nothing is reported missing when nothing is dropped'),
        (missing(reg[0]) == [reg[0]],
         'a dropped subject is named, not silently skipped (%r)' % (reg[0],)),
        (derived() == reg, 'the order is the registry order, so a red points where the host would point'),
    ]
    failed = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        if not ok:
            failed += 1
    print('prepush self-test: %d passed, %d failed' % (len(cases) - failed, failed))
    return 1 if failed else 0


def chunk(reg, start=None):
    """The subjects from `start` onwards, for a pass too long to finish in one window.

    A RESUMED PASS IS NOT A COMPLETE ONE, so it says where it started and how many it did not run: the caller is
    expected to have run the earlier chunk, and the count is printed so a reader can see the whole set was covered.
    """
    if not start:
        return reg, 0
    if start not in reg:
        return None, 0
    i = reg.index(start)
    return reg[i:], i


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--list-checks' in argv:
        for n in derived():
            print(n)
        print('prepush: %d subject(s), derived from host_all.CHECKS' % len(derived()))
        return 0
    start = None
    if '--from' in argv:
        i = argv.index('--from')
        start = argv[i + 1] if i + 1 < len(argv) else ''
        names, skipped = chunk(registry(), start)
        if names is None:
            print('prepush: %r is not a subject in the registry' % start)
            return 2
        print('prepush: resuming at %s - %d subject(s) before it are NOT run here; the full set is %d'
              % (start, skipped, len(registry())))
    gone = missing()
    if gone:
        print('prepush: RED - %d subject(s) in host_all.CHECKS would not run here: %s'
              % (len(gone), ', '.join(gone)))
        return 1
    if start:
        # A CHUNK RUNS EXACTLY ITS CHUNK. host_all.main([]) runs the whole registry, so a resumed pass that called it
        # would print a start point and then quietly run everything - the same "smaller set than you think" defect this
        # file exists to stop, pointing the other way. Each subject is invoked on its own, in registry order.
        for n in names:
            rc = host_all.main(['--only', n])
            if rc != 0:
                print('prepush: RED at %s (chunk started at %s)' % (n, start))
                return rc
        print('prepush: chunk %s..end passed %d subject(s); %d before it were run in an earlier chunk'
              % (start, len(names), skipped))
        return 0
    print('prepush: running all %d subject(s) from host_all.CHECKS, in its order' % len(derived()))
    return host_all.main([])


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
