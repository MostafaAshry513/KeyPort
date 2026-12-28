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
import datetime
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import step_map  # noqa: E402

# A CLAUSE WITH NO POPULATION IS A RED, AND THESE FOUR ARE THE WHOLE ALLOWANCE.
# A cell that writes criteria and declares no id list names them against nothing: this file compares its two readers
# only once declared_ids() returns something, and doc_rows_check never reads a bracketed id, so until now such a cell
# passed every check in the tree and produced no signal anywhere. F03 sat in that state with ten clauses and its
# seventeen ids inside a parenthetical note both readers strip.
# THE ALLOWANCE NAMES A COUNT, NOT A CELL. An entry covers a cell only while it writes exactly that many clauses, so a
# sixth clause-only cell reds the moment it appears and a listed one that grows reds too: the list cannot quietly grow,
# which is the failure a bare name list would have invited. The date is the review, not the expiry of the finding: past
# it the entry stops covering the cell and the red returns, so the exception has to be looked at rather than inherited.
CLAUSE_ONLY_ALLOWANCE = {
    # R07 WRITES NINE CLAUSES SINCE THE TWO-CARET ARROW ROW WAS SPLIT OUT OF IT: the ninth is AR-ARROW-OFFSET-MC,
    # which measures the arrow with two carets live and the status line reporting the caret Add Cursor made primary.
    # The count moves with the cell, in the same patch that added the clause.
    'R07': (9, '2027-01-10'),
    'R09': (14, '2027-01-10'),
    'R14': (8, '2027-01-10'),
    'R18': (8, '2027-01-10'),
}


def _progress():
    spec = importlib.util.spec_from_file_location('kp_progress', os.path.join(ROOT, 'tools', 'progress.py'))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def reader_problems(step, cell, today=None):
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
    # CLAUSES AND NO POPULATION IS THE FOURTH WAY A CLAIM IS LOST, and the only one that used to be silent in both
    # readers at once. Allowed only for the cells named above, at the count named above, before the review date.
    if not declared:
        allowed = CLAUSE_ONLY_ALLOWANCE.get(step)
        if allowed is None:
            out.append('%s: the cell writes %d clause(s) and declares no id list, so its criteria are named against no '
                       'population' % (step, len(clauses)))
        elif len(clauses) != allowed[0]:
            out.append('%s: allowed as a clause-only cell at %d clause(s) and now writes %d - the allowance names a '
                       'count, so it cannot grow' % (step, allowed[0], len(clauses)))
        elif today and today > allowed[1]:
            out.append('%s: the clause-only allowance was due for review on %s and the cell still declares no id list'
                       % (step, allowed[1]))
        return out, 0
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
    today = datetime.date.today().isoformat()
    allowed_cells = []
    for step, _name, cell in step_map.feature_rows(matrix):
        probs, und = reader_problems(step, cell, today)
        problems += probs
        undeclared += und
        declared = step_map.declared_ids(cell)
        clauses, _p = step_map.criterion_pairs(cell)
        entry = CLAUSE_ONLY_ALLOWANCE.get(step)
        if clauses and not declared and entry and len(clauses) == entry[0] and today <= entry[1]:
            allowed_cells.append((step, entry[0]))
    return problems, undeclared, allowed_cells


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
    # THE MESSAGES ARE JOINED AND THE JOINED TEXT IS READ. `any('a' in p or 'b' in p for p in bad)` was a form whose
    # inversion the case could not see: flipping the membership still found the phrase through the other alternative, so
    # the harness counted it as a flip that changed nothing. The phrases are asserted on the joined list now, so an
    # inverted membership moves the value and the case fails.
    case('a denominator short of 100 names the total it found',
         '60.0, not 100.0' in '\n'.join(bad) and 'have no weight: F02' in '\n'.join(bad), bad)
    case('a step with no weight is named', any('F02' in p for p in dp({'F01': 100.0}, rows, ['F01', 'F02'])))
    case('an effort table missing a row is a red',
         'holds 1 row(s) and the status table 2' in '\n'.join(dp(weights, rows, ['F01'])),
         dp(weights, rows, ['F01']))

    case('a cell whose two readers agree is quiet',
         reader_problems('F06', 'GT5, HF4; a real shell [GT5, HF4]') == ([], 0),
         reader_problems('F06', 'GT5, HF4; a real shell [GT5, HF4]'))
    case('a declared id no clause names is a disagreement',
         'the clauses do not name: HF4' in '\n'.join(reader_problems('F06', 'GT5, HF4; a real shell [GT5]')[0]),
         reader_problems('F06', 'GT5, HF4; a real shell [GT5]'))
    case('a clause id outside the population is a disagreement',
         'the population does not hold: HF4' in '\n'.join(reader_problems('F06', 'GT5; a real shell [GT5, HF4]')[0]),
         reader_problems('F06', 'GT5; a real shell [GT5, HF4]'))
    case('a cell with a population and no clause is COUNTED, not failed - that is the pass in progress',
         reader_problems('F06', 'GT5, HF4') == ([], 1), reader_problems('F06', 'GT5, HF4'))
    case('a cell with clauses and no population is a red, and it names the count it found',
         any('declares no id list' in x for x in reader_problems('F04', 'a clause [F04-FIND]')[0]),
         reader_problems('F04', 'a clause [F04-FIND]'))
    # THE COUNT AND THE REVIEW DATE COME FROM THE ALLOWANCE THE CHECK READS, NOT FROM THIS FIXTURE. Hardcoding eight meant
    # that moving R07's allowance to nine broke three cases that had nothing to do with the patch that moved it, and the
    # next person would have met a red about a number in a test. Derived, the cases test the rule: at the count the
    # allowance names, one above it, and one day past its review date.
    allow_n, allow_until = CLAUSE_ONLY_ALLOWANCE['R07']
    pool = ['GT5', 'HF4', 'TXT0', 'F06-FOCUS', 'FO-OPEN', 'MA08', 'KFLOW-OPEN', 'R16a-QUICKOPEN', 'TREE', 'F01-TYPING',
            'KFLOW-SAVE', 'R16a-GOTO', 'F08-PALETTE', 'F04-GOTO']
    at_allowance = '; '.join('%s [%s]' % (chr(ord('a') + i % 26), pool[i % len(pool)]) for i in range(allow_n))
    # the extra clause names an id the same pool uses, so the only rule it can trip is the count
    over_allowance = at_allowance + '; zz [%s]' % pool[0]
    _y, _m, _d = (int(x) for x in allow_until.split('-'))
    import datetime
    _before = (datetime.date(_y, _m, _d) - datetime.timedelta(days=30)).isoformat()
    _after = (datetime.date(_y, _m, _d) + datetime.timedelta(days=1)).isoformat()
    case('an allowed clause-only cell at its allowed count is quiet (%d clauses, the count R07 declares)' % allow_n,
         reader_problems('R07', at_allowance, _before) == ([], 0),
         reader_problems('R07', at_allowance, _before))
    case('an allowed cell that grows a clause reds - the allowance names a count, not a cell',
         'cannot grow' in '\n'.join(reader_problems('R07', over_allowance, _before)[0]),
         reader_problems('R07', over_allowance, _before))
    case('an allowance past its review date stops covering the cell (read on %s, one day past %s)' % (_after, allow_until),
         any('due for review' in x for x in reader_problems('R07', at_allowance, _after)[0]),
         reader_problems('R07', at_allowance, _after))
    case('a cell with neither is quiet, because it declares nothing to disagree about',
         reader_problems('F06', 'prose only, with no ids at all') == ([], 0))
    print('declaration_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    problems, undeclared, allowed = run()
    for p in problems:
        print('DECLARATION: ' + p)
    print('declaration check: %d reader disagreement(s), %d cell(s) declared with no clause answering them (the '
          'declaration pass, counted and not failed)' % (len(problems), undeclared))
    if allowed:
        print('clause-only allowances in force: %d (%s), each naming its clause count and due for review on its own '
              'date; a fifth such cell reds' % (len(allowed), ', '.join('%s %d' % (s, n) for s, n in allowed)))
    return 0 if not problems else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
