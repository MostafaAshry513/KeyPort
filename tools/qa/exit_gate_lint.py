#!/usr/bin/env python3
"""A row script must not fail its own job on a FAIL row.

WHY THIS EXISTS
  A mutation leg asks its rows to go red. A script that ends in
  `if grep -q "| FAIL |" "$OUT/results.md"; then ...; exit 1; fi` kills its own job at that exit before
  control_assert.py can read the ledger, so the leg goes red on the script's opinion instead of on the assert's
  verdict. Run 47741286641 measured it on both seam legs: the expect was present (red:1), the mutation redded a row
  by design, the assert was satisfied, and the job still failed at the script's step with "a row went red against
  this build". Eleven scripts carried that line; python_lsp_rows.sh carried a twelfth form of it on the seam branch,
  and dev E's eeb87ffb removes that one.

  The line is redundant on a green leg as well: control_assert already reds a green leg that carries a FAIL row, and
  it reds it naming the row rather than grepping the file. So nothing is lost by removing it, and this lint is what
  keeps it from coming back in a new script.

WHAT IT CHECKS
  Every script named in DECLARED is on this tree, and no line of it exits 1 on a FAIL row. A commented-out line does
  not count: a script may document the rule without carrying the exit. A declared script that is missing is a
  problem too, because a population that silently shrinks is how a row stops being checked.

  The count is printed with its population - "N of M" - so a lint that read one file cannot look like a lint that
  read twelve.

USAGE
  python3 tools/qa/exit_gate_lint.py              run from the repo root
  python3 tools/qa/exit_gate_lint.py --self-test  prove it can go red
"""
import os
import re
import sys
import tempfile

# Every script that writes a results.md ledger the assert reads. Add a script here when it is added to tools/qa, and
# add python_lsp_rows.sh's cut in the commit that lands dev E's eeb87ffb on the tree this runs against.
DECLARED = [
    'capture_features.sh',
    'fold_open_probe.sh',
    'fold_rows.sh',
    'landscape_rows.sh',
    'pal_rail_rows.sh',
    'paste_rows.sh',
    'pty_rows.sh',
    'python_lsp_rows.sh',
    'qa_features.sh',
    'qa_touch.sh',
    'r05_copy_rows.sh',
    'r15a_rows.sh',
    'r16_rows.sh',
    'restore_enc_rows.sh',
    'run_f01_f22.sh',
]

# The exit this lint exists for: a FAIL row used as the script's own verdict. Both spellings seen on this tree - the
# one-line `if grep ...; then ...; exit 1; fi` and the same line with a different label - match, because the pattern
# is the grep for a FAIL row followed by exit 1 on that same line.
GATE = re.compile(r'grep -q "\| FAIL \|".*exit 1')


def scan(path):
    """Lines of path that exit 1 on a FAIL row. A commented line is documentation, not a gate."""
    hits = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for n, line in enumerate(f, 1):
            if line.lstrip().startswith('#'):
                continue
            if GATE.search(line):
                hits.append((n, line.strip()))
    return hits


def run(root):
    problems = []
    clean = 0
    for name in DECLARED:
        p = os.path.join(root, 'tools', 'qa', name)
        if not os.path.exists(p):
            problems.append('%s: declared in this lint and not on this tree' % name)
            continue
        hits = scan(p)
        if not hits:
            clean += 1
            continue
        for n, line in hits:
            problems.append('%s:%d: exits 1 on a FAIL row: %s' % (name, n, line[:140]))
    print('exit-gate lint: %d of %d declared scripts exit on what they measured, not on what they judged'
          % (clean, len(DECLARED)))
    for p in problems:
        print('  RED ' + p)
    if problems:
        print('  A row script says what it measured; control_assert.py says whether the red was the right red.')
        return 1
    return 0


def selftest():
    """A lint nobody has seen fail is a lint that cannot fail. Four fixtures: clean, gated, commented, missing."""
    cases = []
    with tempfile.TemporaryDirectory() as d:
        qa = os.path.join(d, 'tools', 'qa')
        os.makedirs(qa)
        for n in DECLARED:
            with open(os.path.join(qa, n), 'w') as f:
                f.write('#!/usr/bin/env bash\nset -u\nexit 0\n')

        rc = run(d)
        cases.append(('every declared script clean is green', rc == 0))

        with open(os.path.join(qa, 'pty_rows.sh'), 'a') as f:
            f.write('if grep -q "| FAIL |" "$OUT/results.md"; then echo "PTY FAIL rows:"; '
                    'grep "| FAIL |" "$OUT/results.md"; exit 1; fi\n')
        rc = run(d)
        cases.append(('one gated script is red, and names itself', rc == 1))

        with open(os.path.join(qa, 'pty_rows.sh'), 'w') as f:
            f.write('#!/usr/bin/env bash\n# the old form was: if grep -q "| FAIL |" "$OUT/results.md"; '
                    'then exit 1; fi\nexit 0\n')
        rc = run(d)
        cases.append(('a commented-out gate is documentation, not a gate', rc == 0))

        os.remove(os.path.join(qa, 'fold_rows.sh'))
        rc = run(d)
        cases.append(('a declared script missing from the tree is red', rc == 1))

    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('exit-gate lint self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    if '--self-test' in sys.argv[1:]:
        sys.exit(selftest())
    sys.exit(run('.'))
