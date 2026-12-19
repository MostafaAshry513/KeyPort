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
    'needle_witness_check.py',
    'capture_features.sh',
    'folder_open_rows.sh',
    'fold_open_probe.sh',
    'fold_rows.sh',
    'landscape_rows.sh',
    'pal_rail_rows.sh',
    'paste_rows.sh',
    # Added with its registration: the picker-guard rows write a results.md ledger, and the one line of theirs that
    # ends the run is the install abort every row script carries (55 of them, in this spelling) - a setup failure, not a
    # verdict on a row. Nothing in the script judges its own FAIL rows.
    'picker_guard_rows.sh',
    'pty_rows.sh',
    'python_lsp_rows.sh',
    'qa_features.sh',
    'qa_touch.sh',
    'r05_copy_rows.sh',
    'r15a_rows.sh',
    'r16_rows.sh',
    'restore_enc_rows.sh',
    'run_f01_f22.sh',
    # THE SEVEN THIS LINT COULD NOT SEE. They judged their own reds in two spellings the pattern below did not match, so
    # the lint printed "15 of 15" over a tree where twenty-two scripts wrote ledgers and seven of them ended in a FAIL
    # test: `[ "$FAILN" -gt 0 ] && exit 1` in accept_rows, bigfile_rows and persist_rows, and a bare `[ "$F" -eq 0 ]` as
    # the last command in bracket_rows, gate_walk, gap_rows and term_probe_rows. A rule enforced for one spelling is a
    # rule that survives only until someone writes the other one.
    'accept_rows.sh',
    'bigfile_rows.sh',
    'bracket_rows.sh',
    'gap_rows.sh',
    'gate_walk.sh',
    'persist_rows.sh',
    'term_probe_rows.sh',
]

# The exit this lint exists for: a FAIL row used as the script's own verdict, in every spelling this tree has carried.
#   1. the one-line `if grep -q "| FAIL |" ...; then ...; exit 1; fi` (eleven scripts, the shape the lint was written for);
#   2. `[ "$FAILN" -gt 0 ] && exit 1`, the counter form (accept_rows, bigfile_rows, persist_rows);
#   3. a bare `[ "$F" -eq 0 ]` as the last command, where the script's exit status is that test (bracket_rows, gate_walk,
#      gap_rows, term_probe_rows).
# The second and third are the same judgment in a different costume, and the lint read neither for as long as it knew only
# the first: it said "15 of 15" while seven declared scripts judged their own reds. The counter form is matched on any
# name, not only a FAIL-sounding one, because a row script's counters are PASS/FAIL/MANUAL/NO-SIGNAL and an exit 1 on any
# of them is the same verdict by another name.
GATES = [
    re.compile(r'grep -q "\| FAIL \|".*exit 1'),
    re.compile(r'\[\s*"\$\{?[A-Za-z_][A-Za-z0-9_]*\}?"\s+-gt\s+0\s*\]\s*&&\s*exit 1'),
    re.compile(r'^\s*\[\s*"\$\{?[A-Za-z_][A-Za-z0-9_]*\}?"\s+-eq\s+0\s*\]\s*$'),
]


def scan(path):
    """Lines of path that exit 1 on a FAIL row. A commented line is documentation, not a gate."""
    hits = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for n, line in enumerate(f, 1):
            if line.lstrip().startswith('#'):
                continue
            if any(g.search(line) for g in GATES):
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

        with open(os.path.join(qa, 'pty_rows.sh'), 'w') as f:
            f.write('#!/usr/bin/env bash\nFAILN=1\n[ "$FAILN" -gt 0 ] && exit 1\nexit 0\n')
        rc = run(d)
        cases.append(('the counter form, [ "$FAILN" -gt 0 ] && exit 1, is red too', rc == 1))

        with open(os.path.join(qa, 'pty_rows.sh'), 'w') as f:
            f.write('#!/usr/bin/env bash\nF=1\n[ "$F" -eq 0 ]\n')
        rc = run(d)
        cases.append(('a bare [ "$F" -eq 0 ] as the last command is red too', rc == 1))

        with open(os.path.join(qa, 'pty_rows.sh'), 'w') as f:
            f.write('#!/usr/bin/env bash\n# the old form was: [ "$F" -eq 0 ]\nexit 0\n')
        rc = run(d)
        cases.append(('a commented [ "$F" -eq 0 ] is documentation, not a gate', rc == 0))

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
