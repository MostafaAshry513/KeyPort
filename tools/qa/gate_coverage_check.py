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
    ceiling = None
    for line in open(base, encoding='utf-8'):
        if line.startswith('ungated='):
            ceiling = int(line.split('=', 1)[1].split()[0])
    if ceiling is None:
        print('  the baseline needs ungated=')
        return 2
    if len(missing) > ceiling:
        print('  RED %d > %d - a checker was added and no subject runs it; the ceiling may only fall'
              % (len(missing), ceiling))
        return 1
    if len(missing) < ceiling:
        print('  baseline can drop to %d' % len(missing))
    return 0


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
    finally:
        import shutil
        shutil.rmtree(root, ignore_errors=True)
    print('gate coverage self-test: %d failed' % failed)
    return 0 if failed == 0 else 2


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    sys.exit(main(sys.argv[1:]))
