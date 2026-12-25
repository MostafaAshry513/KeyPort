#!/usr/bin/env python3
"""Every instrument one list runs must be named by the other, or be named debt.

WHY THIS EXISTS
  host_all.py carries the label table of checks a host run executes, and qa-gate.yml carries the steps a workflow
  executes. They are two lists of the same kind of thing - a tool that decides something about the tree - and nothing
  asserted that they overlap. So single_line_count_check.py lived in the workflow and not in host_all, which is why a
  red it produced sat unnoticed: the gate that would have caught it does not fire, and the suite that fires does not
  run it. That is composed_pass.py's failure one level up: a person maintaining a list by hand, with no reader to say
  what fell off it.

WHAT IT DOES
  Parses both lists out of the files that hold them - no third copy of the names - and reports four numbers: how many
  instruments each side names, how many both name, and how many only one side names. A one-sided instrument is a
  finding unless it is named in the debt file, which is where a reviewed exception lives with its reason.

WHAT IT IS NOT
  Not a claim that both lists should be identical. A workflow step and a host subject are not the same job: a row
  script needs an emulator, a lint needs nothing. The finding is not "these differ", it is "this one is named by
  neither of the places that decide what runs" - and the debt file is how a difference that is deliberate says so.

USAGE
  python3 tools/qa/instrument_overlap_check.py                # report and judge
  python3 tools/qa/instrument_overlap_check.py --report       # the population, no verdict
  python3 tools/qa/instrument_overlap_check.py --self-test
"""
import argparse
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HOST_ALL = os.path.join(HERE, 'host_all.py')
GATE = os.path.join(ROOT, '.github', 'workflows', 'qa-gate.yml')
DEBT = os.path.join(HERE, 'instrument_overlap_debt.txt')

INSTRUMENT = re.compile(r'tools/qa/[A-Za-z0-9_./-]+\.(?:py|sh)')


def host_instruments(path):
    """The instruments host_all.py RUNS, read from its own CHECKS table by importing it.

    THE TEXT IS NOT THE TABLE. Scanning the file's text counted 128 instruments where the table names 107: a path
    mentioned in a comment, in a baseline or in a sentence about a check is not a subject, and treating it as one
    inflates the population this check reports - a count that overstates itself, which is the same defect as one that
    understates it. The table is the fact, so the table is read.

    Both spellings count: an entry naming the file as its own argument and a bash() entry naming one or more inside its
    command line.
    """
    import importlib.util
    here = os.path.dirname(os.path.abspath(path))
    if here not in sys.path:
        sys.path.insert(0, here)
    spec = importlib.util.spec_from_file_location('host_all_subjects', path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    out = set()
    for entry in getattr(mod, 'CHECKS', []):
        cmd = entry[1] if len(entry) > 1 else ''
        text = ' '.join(str(x) for x in cmd) if isinstance(cmd, (list, tuple)) else str(cmd)
        out |= set(INSTRUMENT.findall(text))
    return out


def workflow_instruments(path):
    """The instruments a workflow names in its steps, read from the yml as text."""
    text = open(path, encoding='utf-8').read()
    return set(INSTRUMENT.findall(text))


def split_debt(lines):
    """{side: set(paths)} from debt lines written `left|tools/qa/x.py  # reason` (or `right|...`)."""
    out = {'left': set(), 'right': set()}
    for line in lines:
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        side, _, path = line.partition('|')
        side, path = side.strip(), path.strip()
        if side in out and path:
            out[side].add(path)
    return out


def compare(left, right, debt):
    """(both, left_only, right_only, undeclared) - the population, and what nobody has declared."""
    both = left & right
    left_only = left - right
    right_only = right - left
    undeclared = sorted((left_only - debt['left'])) + sorted((right_only - debt['right']))
    return both, left_only, right_only, undeclared


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   %s' % (detail,)))
        if not ok:
            fails += 1

    # A synthetic pair, so the reader is judged on a tree this file controls: one instrument on both sides, one on the
    # left only, one on the right only.
    d = tempfile.mkdtemp()
    left = os.path.join(d, 'host_all.py')
    right = os.path.join(d, 'qa-gate.yml')
    with open(left, 'w', encoding='utf-8') as fh:
        fh.write("PY = 'python3'\n"
                 "CHECKS = [('both', [PY, 'tools/qa/both_check.py'], {}),\n"
                 "          ('left', [PY, 'tools/qa/left_only_check.py'], {}),\n"
                 "          ('bash', 'bash tools/qa/bash_only_selftest.sh', {})]\n"
                 "# a path named in a comment is not a subject: tools/qa/comment_only.py\n")
    with open(right, 'w', encoding='utf-8') as fh:
        fh.write("      - run: |\n          python3 tools/qa/both_check.py\n"
                 "          python3 tools/qa/right_only_check.py\n")
    got_left = host_instruments(left)
    got_right = workflow_instruments(right)
    case('the left list is read from the subject table, in both spellings, and a comment is not a subject',
         got_left == {'tools/qa/both_check.py', 'tools/qa/left_only_check.py', 'tools/qa/bash_only_selftest.sh'},
         got_left)
    case('the right list is read from the workflow steps',
         got_right == {'tools/qa/both_check.py', 'tools/qa/right_only_check.py'}, got_right)
    both, left_only, right_only, undeclared = compare(got_left, got_right, {'left': set(), 'right': set()})
    case('an instrument both sides name is not a finding', both == {'tools/qa/both_check.py'}, both)
    case('an instrument only one side names is a finding, on the side that names it',
         (left_only, right_only) == ({'tools/qa/left_only_check.py', 'tools/qa/bash_only_selftest.sh'},
                                     {'tools/qa/right_only_check.py'}), (left_only, right_only))
    case('and it is undeclared until the debt file says otherwise', len(undeclared) == 3, undeclared)
    debt = split_debt(['left|tools/qa/left_only_check.py  # needs an emulator, so host only',
                       '# a comment line', '', 'right|tools/qa/right_only_check.py'])
    both, left_only, right_only, undeclared = compare(got_left, got_right, debt)
    case('a declared exception is carried and named by its side', undeclared == ['tools/qa/bash_only_selftest.sh'],
         undeclared)
    case('a debt line with no reason after the path is still read', 'tools/qa/left_only_check.py' in debt['left'],
         debt['left'])
    case('a blank line or a comment is not a debt entry', debt['right'] == {'tools/qa/right_only_check.py'},
         debt['right'])
    print('instrument overlap self-test: %d passed, %d failed' % (9 - fails, fails))
    return 0 if fails == 0 else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description='every instrument one list runs is named by the other, or is named debt')
    ap.add_argument('--left', default=HOST_ALL, help='the file whose subjects are the left list (default host_all.py)')
    ap.add_argument('--right', default=GATE, help='the file whose steps are the right list (default qa-gate.yml)')
    ap.add_argument('--debt', default=DEBT)
    ap.add_argument('--report', action='store_true', help='print the population and exit 0 without judging it')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    left = host_instruments(a.left)
    right = workflow_instruments(a.right)
    if not left or not right:
        # AN EMPTY SIDE IS NOT AN EMPTY DIFFERENCE. A parser that stops reading one of these files would report a clean
        # overlap of zero against zero, which is the shape this whole check exists to catch.
        print('instrument overlap: could not read a list - %s names %d instrument(s), %s names %d'
              % (a.left, len(left), a.right, len(right)))
        return 2
    debt = split_debt(open(a.debt, encoding='utf-8').read().splitlines()) if os.path.exists(a.debt) else \
        {'left': set(), 'right': set()}
    both, left_only, right_only, undeclared = compare(left, right, debt)
    print('instrument overlap: %s names %d, %s names %d, %d named by both, %d only by the left, %d only by the right'
          % (os.path.basename(a.left), len(left), os.path.basename(a.right), len(right), len(both),
             len(left_only), len(right_only)))
    print('  declared: %d left, %d right   undeclared: %d'
          % (len(left_only & debt['left']), len(right_only & debt['right']), len(undeclared)))
    for path in sorted(left_only - debt['left']):
        print('ONE SIDE left  %s  (host_all runs it, the workflow does not, and no debt line says why)' % path)
    for path in sorted(right_only - debt['right']):
        print('ONE SIDE right %s  (the workflow runs it, host_all does not, and no debt line says why)' % path)
    if a.report:
        return 0
    return 1 if undeclared else 0


if __name__ == '__main__':
    sys.exit(main())
