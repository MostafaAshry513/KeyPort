#!/usr/bin/env python3
"""Which roadmap step a row id evidences, read from the feature row that declares it.

WHY THE FEATURE ROW AND NOT THE SCRIPT. The bar's rule is per CRITERION: a step counts when every acceptance criterion has
a passing asserting row. Only the feature row can say which id asserts which clause - R18's Checks cell writes its eight
clauses out and names the asserting id in brackets after each. A per-script declaration would give row-to-step and not
criterion-to-row, so a step with eight clauses and one passing row would read complete: a column that cannot see the thing
the rule is about.

LOOKUP, NOT GUESS. This reads an id out of the criterion it is written against. It is not the Guard column's 206
"(proximity)" cells, which a 25-line rule assigned to rows that do not read them. A row id that no feature row claims is
reported as unclaimed rather than assigned to the nearest step.

WHAT IT REFUSES. Two feature rows claiming the same id is a conflict when their steps differ - one id cannot evidence two
steps - and it is reported with both steps rather than resolved by which came first in the file.

USAGE
  python3 tools/qa/step_map.py                     every id, its step, and the conflicts
  python3 tools/qa/step_map.py --step R18          one step's clauses and the ids asserting each
  python3 tools/qa/step_map.py --self-test
"""
import os
import re
import sys

MATRIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'QA_MATRIX.md')

# A ROW ID: an upper-case token with at least one hyphenated part. Anchored so a bare word in prose is not one.
ID_RE = re.compile(r'\b([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)\b')
# A CRITERION'S IDS ARE THE PARENTHESISED GROUP AFTER IT. The cell writes "clause text (ID, ID)", so the group is the
# claim and the text before it is the criterion it asserts.
GROUP_RE = re.compile(r'\(([^()]*)\)')
STEP_RE = re.compile(r'^([FR]\d{1,2}[a-z]?)\b')


def feature_rows(text):
    """(step, name, checks_cell) for every row of the matrix table, in file order."""
    out = []
    for line in (text or '').splitlines():
        if not line.startswith('|') or set(line) <= set('|-: '):
            continue
        parts = [p.strip() for p in line.split('|')]
        if len(parts) < 8:
            continue
        name, checks = parts[1], parts[6]
        m = STEP_RE.match(name)
        if not m:
            continue
        out.append((m.group(1), name, checks))
    return out


def criterion_pairs(checks):
    """[(criterion_text, [ids])] for the parenthesised claims in one Checks cell.

    A cell that is a plain list of ids has no criteria in it: it names what the row asserts but not which clause of which
    step each one answers, and that is reported as a cell with no criterion-level declaration rather than read as one
    criterion holding every id.
    """
    out = []
    pos = 0
    for m in GROUP_RE.finditer(checks or ''):
        ids = ID_RE.findall(m.group(1))
        if not ids:
            pos = m.end()
            continue
        out.append((checks[pos:m.start()].strip(' ,;'), ids))
        pos = m.end()
    return out


def step_of_id(rows):
    """({id: {steps}}, conflicts, ambiguous) - every claim, the criterion-level conflicts, and the ambiguous lists.

    ONLY A CRITERION-LEVEL CLAIM CAN CONFLICT. A cell that is a plain list of ids says "this feature row also carries
    these", not "this id's step is mine" - the same id legitimately appears in several lists (F11-BRACKET is in F07, F09,
    F11 and R04), and reading that as a conflict would red the tree for a fact about the table rather than about the bar.
    An id that appears in plain lists under more than one step is reported as ambiguous and gets no Step cell: the column
    holds a lookup, and where the lookup has two answers it says so instead of picking one.
    """
    crit_claims, list_claims = {}, {}
    for step, _name, checks in rows:
        pairs = criterion_pairs(checks)
        for _crit, ids in pairs:
            for i in ids:
                crit_claims.setdefault(i, set()).add(step)
        if not pairs:
            for i in ID_RE.findall(checks):
                list_claims.setdefault(i, set()).add(step)
    conflicts = [(i, sorted(s)) for i, s in sorted(crit_claims.items()) if len(s) > 1]
    claims = {i: set(s) for i, s in crit_claims.items()}
    ambiguous = []
    for i, s in sorted(list_claims.items()):
        if i in claims:
            claims[i] |= s
        elif len(s) > 1:
            ambiguous.append((i, sorted(s)))
        else:
            claims[i] = set(s)
    return claims, conflicts, ambiguous


def criteria_of_step(rows, step):
    """[(criterion, [ids])] declared for one step, in cell order."""
    out = []
    for s, _name, checks in rows:
        if s == step:
            out.extend(criterion_pairs(checks))
    return out


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    text = ('| Row | What | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n'
            '| R18 the step | what it does | y | - | y | clause one (SUB-OPEN), clause two (RD-SWITCH, RD-RESTART), clause three (TERM-NEWROOT) |\n'
            '| F06 terminal | ids only | y | - | - | PWD-SHOWN, LS-SHOWN |\n')
    rows = feature_rows(text)
    case('the table is read by row name, with its Checks cell', [r[0] for r in rows] == ['R18', 'F06'], rows)
    pairs = criterion_pairs(rows[0][2])
    case('a clause with one id is one criterion', pairs[0][1] == ['SUB-OPEN'], pairs)
    case('a clause with two ids is one criterion holding both', pairs[1][1] == ['RD-SWITCH', 'RD-RESTART'], pairs)
    case('the criterion text is what precedes its group', 'clause two' in pairs[1][0], pairs)
    case('a plain id list declares no criterion', criterion_pairs(rows[1][2]) == [], rows[1][2])
    claims, conflicts, ambiguous = step_of_id(rows)
    case('an id is claimed by the step whose clause names it', claims.get('TERM-NEWROOT') == {'R18'}, claims)
    case('an id in a plain list is still claimed, by that row', claims.get('PWD-SHOWN') == {'F06'}, claims)
    case('one id under two different steps at criterion level is a conflict naming both',
         step_of_id([('R18', 'a', 'x (SUB-OPEN)'), ('F06', 'b', 'y (SUB-OPEN)')])[1] == [('SUB-OPEN', ['F06', 'R18'])])
    case('the same id under the same step twice is not a conflict',
         step_of_id([('R18', 'a', 'x (SUB-OPEN)'), ('R18', 'b', 'y (SUB-OPEN)')])[1] == [])
    case('the same id in plain lists under two steps is ambiguous, not a conflict',
         step_of_id([('F07', 'a', 'SUB-OPEN'), ('F09', 'b', 'SUB-OPEN')])
         == ({}, [], [('SUB-OPEN', ['F07', 'F09'])]),
         step_of_id([('F07', 'a', 'SUB-OPEN'), ('F09', 'b', 'SUB-OPEN')]))
    case('a step name is not a row id', ID_RE.findall('the row ids are named here, R18 is not an id') == [])
    print('step_map self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    text = open(MATRIX, encoding='utf-8').read()
    rows = feature_rows(text)
    if '--step' in argv:
        step = argv[argv.index('--step') + 1]
        crit = criteria_of_step(rows, step)
        for c, ids in crit:
            print('%-12s %s -> %s' % (step, c[:90] or '(no criterion text)', ', '.join(ids)))
        if not crit:
            print('%s declares no criterion-level ids in its Checks cell' % step)
        return 0
    claims, conflicts, ambiguous = step_of_id(rows)
    print('step map: %d feature row(s), %d id(s) claimed, %d criterion-level conflict(s), %d ambiguous list id(s)'
          % (len(rows), len(claims), len(conflicts), len(ambiguous)))
    for i, steps in conflicts:
        print('  CONFLICT %-24s claimed at criterion level by %s' % (i, ' and '.join(steps)))
    for i, steps in ambiguous[:10]:
        print('  AMBIGUOUS %-23s in the plain lists of %s, so no Step cell' % (i, ' and '.join(steps)))
    by_step = {}
    for i, steps in claims.items():
        for s in steps:
            by_step[s] = by_step.get(s, 0) + 1
    print('  steps with claimed ids: %s' % ', '.join('%s=%d' % (k, by_step[k]) for k in sorted(by_step)))
    return 1 if conflicts else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
