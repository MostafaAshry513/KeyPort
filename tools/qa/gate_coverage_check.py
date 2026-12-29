#!/usr/bin/env python3
"""Every checker in tools/qa, against the list the gate actually runs.

WHY THIS EXISTS
    unassigned_reads_check.py was in the tree, returned 1 on this stack, and was in no gate list: the push that would have
    stopped on it did not run it. That is landing_rows.sh one level up - a thing that exists, works, and nothing calls. A
    script nobody dispatches produces no row; a CHECK nobody gates produces no verdict, and it is worse than a missing
    check because it reads as one that is there.

WHAT IT COUNTS, AND WHAT IT DOES NOT
    It reads the gate list from tools/qa/host_all.py's CHECKS - the subjects qa-host.yml runs on every push - and the
    checker files on disk. A checker with no subject is counted and named. It does not judge whether the subject's mode is
    the right one (a `--self-test` subject runs the checker and does not judge the tree; wf_lint answers that question,
    separately, and its two numbers are meant to be read together).

    The count prints at zero as well. A line that appears only when it is non-zero makes its own absence the signal, and
    absence is what an ungated checker produces.

    THE GATE LIST HAS ONE READER. _host_entries() is wf_lint's own reading of that block, imported rather than rewritten:
    a second parser for the same list would drift, and the drift would be invisible in both directions.
"""
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import wf_lint  # noqa: E402  - one reader for the gate list, not two


def checkers():
    names = set()
    for pat in ('*_check.py', '*_check.sh'):
        names.update(os.path.basename(p) for p in glob.glob(os.path.join(HERE, pat)))
    return names


def verdict(missing, ceiling, names):
    """The decision, apart from the reading of the tree, so both directions can be proven without one.

    A COUNT ALONE CANNOT SEE A SWAP, and this baseline passed at 4 while its own prose named four checkers that were no
    longer the four: env_reads and palcmd were gated, generated_region_check and snippet_gate appeared, the number did not
    move, and the instrument that exists to catch an ungated checker said green. So the baseline carries NAMES, and both
    directions are reds:

      a name ungated now that the baseline does not list  -> a checker was added and nothing runs it
      a name the baseline lists that is not ungated now   -> the entry is stale, and a stale entry is where the next
                                                             ungated checker hides behind a count that still matches
    """
    if ceiling is None:
        return 2, ['  the baseline needs ungated=']
    if names is None:
        return 2, ['  the baseline needs names= (a count alone cannot tell a new ungated checker from a swapped one)']
    lines, bad = [], False
    for n in missing:
        if n not in names:
            lines.append('  RED %s is ungated and the baseline does not name it - a checker was added and no subject '
                         'in tools/qa/host_all.py runs it' % n)
            bad = True
    for n in names:
        if n not in missing:
            lines.append('  RED %s is named by the baseline and is not ungated now - prune it and say why in the file, '
                         'because a stale entry is where the next ungated checker hides' % n)
            bad = True
    if len(missing) > ceiling:
        lines.append('  RED %d > %d - the ceiling may only fall' % (len(missing), ceiling))
        bad = True
    if not bad and len(missing) < ceiling:
        lines.append('  baseline can drop to %d' % len(missing))
    return (1 if bad else 0), lines


def main(argv):
    base = None
    if '--baseline' in argv:
        base = argv[argv.index('--baseline') + 1]
    files = checkers()
    gated = set(wf_lint._host_entries(REPO))
    missing = sorted(files - gated)
    print('gate coverage: %d checker(s) in tools/qa, %d in the gate list, %d with no gate'
          % (len(files), len(files & gated), len(missing)))
    for m in missing:
        print('  NO GATE %-34s no subject in tools/qa/host_all.py runs this checker' % m)
    if not base:
        return 0
    ceiling, names = None, None
    for line in open(base, encoding='utf-8'):
        if line.startswith('ungated='):
            ceiling = int(line.split('=', 1)[1].split()[0])
        elif line.startswith('names='):
            names = line.split('=', 1)[1].split()
    code, lines = verdict(missing, ceiling, names)
    for line in lines:
        print(line)
    return code


def self_test():
    """A tree with three checkers and a gate list naming one of them."""
    import tempfile
    root = tempfile.mkdtemp()
    failed = 0
    try:
        qa = os.path.join(root, 'tools', 'qa')
        os.makedirs(qa)
        for n in ('gated_check.py', 'ungated_check.py', 'ungated_shell_check.sh'):
            open(os.path.join(qa, n), 'w').write('#!/usr/bin/env python3\n')
        # A CHECKER NAMED IN A COMMENT IS NOT GATED. The gate list is read without comments, so a file that mentions a
        # checker in prose cannot satisfy this check by being talked about.
        open(os.path.join(qa, 'host_all.py'), 'w').write(
            'CHECKS = [\n'
            "    ('the one that runs', [PY, 'tools/qa/gated_check.py'], {}),\n"
            '    # tools/qa/ungated_check.py is not here, and neither is tools/qa/ungated_shell_check.sh\n'
            ']\n')
        global HERE, REPO
        old = (HERE, REPO)
        HERE, REPO = qa, root
        try:
            files, gated = checkers(), set(wf_lint._host_entries(REPO))
            missing = sorted(files - gated)
        finally:
            HERE, REPO = old
        cases = [
            ('every checker in the tree is in the population', len(files), 3),
            ('the gate list names one of them', sorted(files & gated), ['gated_check.py']),
            ('the two nobody runs are named', missing, ['ungated_check.py', 'ungated_shell_check.sh']),
        ]
        for label, got, want in cases:
            ok = got == want
            print('%-58s %s' % (label, 'ok' if ok else 'FAIL (got %r want %r)' % (got, want)))
            failed += 0 if ok else 1
        # THE TWO DIRECTIONS, AND THE SWAP A COUNT CANNOT SEE. These drive the decision directly, so each case is one
        # sentence about what the baseline means rather than a tree that has to be built to say it.
        v = [
            ('a baseline that names exactly the ungated set passes',
             verdict(['a.py', 'b.py'], 2, ['a.py', 'b.py'])[0], 0),
            ('a new ungated checker reds even when the count is unchanged',
             verdict(['a.py', 'b.py', 'c.py'], 3, ['a.py', 'b.py'])[0], 1),
            ('a new ungated checker reds when the count rises too',
             verdict(['a.py', 'b.py', 'c.py'], 2, ['a.py', 'b.py'])[0], 1),
            ('a stale name reds even when the count is unchanged',
             verdict(['a.py'], 2, ['a.py', 'b.py'])[0], 1),
            ('a count with no names is refused, because it cannot see a swap',
             verdict(['a.py'], 1, None)[0], 2),
            ('a paid debt with the baseline lowered passes',
             verdict(['a.py'], 1, ['a.py'])[0], 0),
        ]
        for label, got, want in v:
            ok = got == want
            print('%-58s %s' % (label, 'ok' if ok else 'FAIL (got %r want %r)' % (got, want)))
            failed += 0 if ok else 1
        # THE SWAP ITSELF: two checkers gated and two new ungated ones, the same count, and the old rule green on it.
        swap_old = len(['a.py', 'b.py']) > 2
        swap_new = verdict(['a.py', 'b.py'], 2, ['c.py', 'd.py'])[0]
        ok = (swap_old is False) and swap_new == 1
        print('%-58s %s' % ('the swap that read green under a count reds under names', 'ok' if ok else 'FAIL'))
        failed += 0 if ok else 1
    finally:
        import shutil
        shutil.rmtree(root, ignore_errors=True)
    print('gate coverage self-test: %d failed' % failed)
    return 0 if failed == 0 else 2


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    sys.exit(main(sys.argv[1:]))
