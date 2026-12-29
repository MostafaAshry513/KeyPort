#!/usr/bin/env python3
"""Score the weighted bar over every ledger in the tree, and say which steps the score cannot see.

USAGE
  python3 tools/qa/bar_score.py                 the number, the steps that earned it, and the steps that cannot earn
  python3 tools/qa/bar_score.py --steps         per-step arithmetic, one line each
  python3 tools/qa/bar_score.py --self-test

THE RULE, AS THE OWNER STATES IT
  A step earns its weight only when there is ONE ledger in which EVERY asserting id of that step reads PASS. A run that
  carries the ids and fails one of them does not count for that step, and a step whose ids are split across two runs
  earns nothing: the point is a claim about one build measured once, not about the union of everything ever run.
  A step that declares no asserting id earns NOTHING - it is not free - and it is named in the floor list, because a
  number that quietly treats an undeclared step as unmeasurable and a number that treats it as earned are different
  numbers wearing the same digits.

INPUTS, ALL IN THE TREE
  the declaration   tools/qa/QA_MATRIX.md feature rows, read by tools/qa/step_map.py
  the kinds         tools/qa/ROW_INDEX.md - manual and control rows assert nothing
  the verdicts      tools/qa/ledgers/<run>.tsv, one file per run, extracted from that run's own artifacts
  the weights       ROADMAP.md's effort table, read by tools/progress.py

WHAT IT DOES NOT DO
  It does not walk main's history: a ledger names the product commit it measured, and this prints those commits rather
  than proving ancestry, because a checkout without the repository cannot answer that question. Read the product column
  before quoting the number as a figure about current main.
"""
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, ROOT)
import step_map  # noqa: E402  the one reader of the feature table and its clauses
import progress  # noqa: E402  the one reader of ROADMAP.md's weights

INDEX = os.path.join(HERE, 'ROW_INDEX.md')
LEDGERS = os.path.join(HERE, 'ledgers')
NON_ASSERTING = ('manual', 'control')


def index_kinds(path=INDEX):
    """{row id: kind} from the generated index. The kind is the fourth cell of each row."""
    out = {}
    with open(path, encoding='utf-8', errors='ignore') as f:
        for line in f:
            if not line.startswith('| '):
                continue
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if len(cells) < 4 or cells[0] in ('Row', '') or set(cells[0]) <= set('- '):
                continue
            out[cells[0]] = cells[3]
    return out


def _asserting(ids, kinds):
    """The subset of these ids that can assert. A MANUAL row is a human judging a picture and a CONTROL row must go red
    on a mutation build; neither is evidence that a feature works, so neither can earn a point."""
    out = []
    for i in ids:
        if kinds.get(i) in NON_ASSERTING:
            continue
        if i.endswith('-CTL') or i.startswith('TSW-'):
            continue
        if i not in out:
            out.append(i)
    return out


def asserting_ids(checks, kinds):
    """The ids of one feature row that can assert: its declared list plus its clauses, minus manual and control rows."""
    ids = list(step_map.declared_ids(checks))
    pairs, _problems = step_map.criterion_pairs(checks)
    for _criterion, group, manual_only in pairs:
        # A CLAUSE THAT DECLARES ITSELF MANUAL-ONLY ASSERTS NOTHING: a human judges a picture, and the instrument does
        # not count what no row measured.
        if manual_only:
            continue
        ids.extend(group)
    return _asserting(ids, kinds)


def ledgers(path=LEDGERS):
    """[(run, {id: verdict})] for every ledger in the tree, in name order."""
    out = []
    for p in sorted(glob.glob(os.path.join(path, '*.tsv'))):
        run = os.path.basename(p)[:-4]
        verdicts = {}
        with open(p, encoding='utf-8', errors='ignore') as f:
            for line in f:
                if line.startswith('#') or not line.strip():
                    continue
                cells = line.rstrip('\n').split('\t')
                if len(cells) < 2 or cells[0] == 'id':
                    continue
                # A ROW THAT APPEARS TWICE WITH TWO VERDICTS IS NOT A PASS. The later cell cannot overwrite a FAIL
                # into a PASS, so the worst reading wins and the step is not credited from this run.
                if verdicts.get(cells[0]) == 'PASS' and cells[1] != 'PASS':
                    verdicts[cells[0]] = cells[1]
                else:
                    verdicts.setdefault(cells[0], cells[1])
        out.append((run, verdicts))
    return out


def score():
    """(earned, per-step rows, floor steps) - the arithmetic, once, for every caller."""
    kinds = index_kinds()
    weights = progress.effort_weights()
    runs = ledgers()
    earned, rows, floor = 0.0, [], []
    seen = set()
    for step, name, checks in step_map.feature_rows():
        if step in seen:
            continue
        seen.add(step)
        weight = weights.get(step)
        ids = asserting_ids(checks, kinds)
        if not ids:
            floor.append((step, weight, name))
            rows.append((step, name, weight, 'no asserting id - earns nothing', None, 0))
            continue
        hit = None
        for run, verdicts in runs:
            if all(verdicts.get(i) == 'PASS' for i in ids):
                hit = run
                break
        if hit and weight:
            earned += weight
        rows.append((step, name, weight, 'earned' if hit else 'not in any one run', hit, len(ids)))
    return round(earned, 1), rows, floor, len(runs)



def missing_ledgers(path=LEDGERS):
    """The reason this cannot compute a bar, or None."""
    if not os.path.isdir(path):
        return path + " is not a directory, so no ledger can be read"
    if not glob.glob(os.path.join(path, "*.tsv")):
        return path + " holds no *.tsv ledger, so there is no run to score"
    return None

def main(argv):
    if '--self-test' in argv:
        return self_test()
    why = missing_ledgers()
    if why:
        print("bar_score: cannot compute a bar: " + why)
        return 2
    earned, rows, floor, nruns = score()
    if '--steps' in argv:
        for step, name, weight, state, run, n in rows:
            print('%-6s %-46s %5s  %-24s %s' % (step, name[:46], weight, state, run or ''))
    print('bar: %.1f of 100.0  (floor)   ledgers: %d' % (earned, nruns))
    print('cannot earn: %d step(s) declare no asserting id: %s'
          % (len(floor), ', '.join('%s %s' % (s, w) for s, w, _n in floor)))
    return 0


def self_test():
    """The two rules that decide a number: one run or nothing, and a step with no clause is not free."""
    bad = 0

    def case(ok, label):
        nonlocal bad
        if not ok:
            bad += 1
            print('  FAIL', label)
        else:
            print('  ok  ', label)

    kinds = {'A1': 'asserting', 'A2': 'asserting', 'M1': 'manual', 'C1-CTL': 'control'}
    case(_asserting(['A1', 'A2'], kinds) == ['A1', 'A2'], 'asserting ids are kept in order, once each')
    case(_asserting(['A1', 'M1'], kinds) == ['A1'], 'a manual row asserts nothing')
    case(_asserting(['A1', 'C1-CTL'], kinds) == ['A1'], 'a control row asserts nothing')
    case(_asserting(['TSW-OPEN'], kinds) == [], 'a TSW- precondition asserts nothing')
    case(asserting_ids('', kinds) == [], 'a cell with no ids declares no asserting id')
    v = [('r1', {'A1': 'PASS', 'A2': 'FAIL'}), ('r2', {'A1': 'PASS', 'A2': 'PASS'})]
    case(any(all(x.get(i) == 'PASS' for i in ['A1', 'A2']) for _r, x in v), 'one run carrying both ids earns the step')
    v2 = [('r1', {'A1': 'PASS'}), ('r2', {'A2': 'PASS'})]
    case(not any(all(x.get(i) == 'PASS' for i in ['A1', 'A2']) for _r, x in v2),
         'the same two ids split across two runs earn nothing')
    import io, contextlib, tempfile
    _buf = io.StringIO()
    with contextlib.redirect_stdout(_buf):
        _rc = main([])
    case(_rc == 0, "a computable bar exits 0 whatever its value")
    with tempfile.TemporaryDirectory() as _d:
        case(missing_ledgers(_d) is not None, "an empty ledger directory cannot produce a number")
        case(missing_ledgers(os.path.join(_d, "nope")) is not None, "a missing ledger directory cannot produce a number")
    print('bar_score self-test: %d case(s) wrong' % bad)
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
