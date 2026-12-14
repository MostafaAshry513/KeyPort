#!/usr/bin/env python3
"""Two checks that would have caught three reader defects in one pass, and a fourth number that was wrong for a day.

WHY THIS EXISTS
  2026-12-14, one declaration pass, three readers failed the same way - silently:
    - step_map.declared_ids() read 10 ids from a cell declaring 50, because ID_RE required a hyphen;
    - criterion_pairs() read the same cell and reded it as "a clause names no id", so two readers of one cell disagreed
      and each was quiet in a different direction;
    - progress.py's EFFORT_RE read days as \\d+ and dropped every row that was not whole, so the denominator printed
      "43 steps, weights summing to 94.3" in the same voice as a right one, and every weight became a share of a total
      the plan does not have.
  None of the three was a wrong verdict. Each was a reader that could not see something and said nothing. A fix to any
  one of them leaves the class in place, so this file checks the property rather than the three instances.

WHAT IT CHECKS
  1. The denominator. The status table's weights sum to 100.0, the effort table has one row per status row, and both
     name the same steps. A mismatch is red with both numbers named, because a wrong denominator changes every figure
     in the bar at once and prints like a right one.
  2. The two readers of a Checks cell agree about which ids it names. declared_ids() is the population and
     criterion_pairs() is the clauses; every declared id must be named by exactly one clause and every clause id must be
     in the population. The comparison is by set AND by count, so a reader that loses an id quietly reds here.

USAGE
  python3 tools/qa/declaration_check.py            both checks, exit 1 on any red
  python3 tools/qa/declaration_check.py --self-test  prove each red fires on a fixture and a clean cell stays quiet
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import step_map  # noqa: E402


def _progress():
    spec = importlib.util.spec_from_file_location('kp_progress', os.path.join(ROOT, 'tools', 'progress.py'))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def reader_problems(step, cell):
    """([problem], undeclared) for one cell.

    TWO DIFFERENT THINGS, AND ONLY ONE OF THEM IS A RED.
    A cell that declares ids and answers none of them with a clause is the declaration gap this pass exists to close: 40
    of the 43 steps are in it today, and reding them would make the host suite red for days while the pass runs - a red
    that means "work in progress" is a red people learn to ignore, which is the failure this whole file is about. So that
    is counted and printed, not failed.
    A cell that HAS clauses and whose two readers disagree about which ids it names is a defect in a reader, and that is
    a red: the cell is declared, so the disagreement changes what the instrument thinks the step says.
    """
    declared = step_map.declared_ids(cell)
    clauses, problems = step_map.criterion_pairs(cell)
    named = [i for _t, ids, _m in clauses for i in ids]
    out = ['%s: %s' % (step, p) for p in problems]
    if not clauses:
        return out, (1 if declared else 0)
    if declared:
        unnamed = [i for i in declared if i not in named]
        if unnamed:
            out.append('%s: declared_ids names %d id(s) the clauses do not name: %s'
                       % (step, len(unnamed), ', '.join(unnamed[:8])))
        extra = [i for i in named if i not in declared]
        if extra:
            out.append('%s: the clauses name %d id(s) the population does not hold: %s'
                       % (step, len(extra), ', '.join(extra[:8])))
    if len(set(named)) != len(named):
        dupes = sorted({i for i in named if named.count(i) > 1})
        out.append('%s: %d id(s) named by more than one clause: %s' % (step, len(dupes), ', '.join(dupes[:8])))
    return out, 0


def run(matrix=None, roadmap=None):
    matrix = matrix or os.path.join(HERE, 'QA_MATRIX.md')
    p = _progress()
    if roadmap:
        p.ROADMAP = roadmap
    problems = p.denominator_problems(p.effort_weights(), p.status_rows(), p.effort_rows())
    undeclared = 0
    for step, _name, cell in step_map.feature_rows(matrix):
        probs, und = reader_problems(step, cell)
        problems += probs
        undeclared += und
    return problems, undeclared


p = _progress()


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    weights = {'F01': 60.0, 'F02': 40.0}
    rows = [('F01', 'a', 60.0, 'v1', '-'), ('F02', 'b', 40.0, 'v1', '-')]
    dp = p.denominator_problems
    case('a denominator that sums to 100 is quiet', dp(weights, rows, ['F01', 'F02']) == [])
    bad = dp({'F01': 60.0}, rows, ['F01'])
    case('a denominator short of 100 names the total it found',
         any('94.3' in p or '60.0, not 100.0' in p for p in bad), bad)
    case('a step with no weight is named', any('F02' in p for p in dp({'F01': 100.0}, rows, ['F01', 'F02'])))
    case('an effort table missing a row is a red',
         any('holds 1 row(s) and the status table 2' in p for p in dp(weights, rows, ['F01'])),
         dp(weights, rows, ['F01']))

    case('a cell whose two readers agree is quiet',
         reader_problems('F06', 'GT5, HF4; a real shell [GT5, HF4]') == ([], 0),
         reader_problems('F06', 'GT5, HF4; a real shell [GT5, HF4]'))
    case('a declared id no clause names is a disagreement',
         any('the clauses do not name' in p for p in reader_problems('F06', 'GT5, HF4; a real shell [GT5]')[0]),
         reader_problems('F06', 'GT5, HF4; a real shell [GT5]'))
    case('a clause id outside the population is a disagreement',
         any('the population does not hold' in p for p in reader_problems('F06', 'GT5; a real shell [GT5, HF4]')[0]),
         reader_problems('F06', 'GT5; a real shell [GT5, HF4]'))
    case('a cell with a population and no clause is COUNTED, not failed - that is the pass in progress',
         reader_problems('F06', 'GT5, HF4') == ([], 1), reader_problems('F06', 'GT5, HF4'))
    case('a cell with clauses and no population is quiet - a clause-only cell declares no list to disagree with',
         reader_problems('F03', 'a clause [KFLOW-OPEN]') == ([], 0))
    case('a cell with neither is quiet, because it declares nothing to disagree about',
         reader_problems('F06', 'prose only, with no ids at all') == ([], 0))
    print('declaration_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    problems, undeclared = run()
    for p in problems:
        print('DECLARATION: ' + p)
    print('declaration check: %d reader disagreement(s), %d cell(s) declared with no clause answering them (the '
          'declaration pass, counted and not failed)' % (len(problems), undeclared))
    return 0 if not problems else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
