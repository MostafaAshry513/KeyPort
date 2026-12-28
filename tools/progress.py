#!/usr/bin/env python3
"""Compute the bar from a row's declared criteria and a certifying run's own ledger - and print the arithmetic.

THE BAR, AS THE RULE STATES IT. A step counts when every acceptance criterion in its feature row has a passing asserting
row and no failing row, on one build, in one certifying run. So this reads three things and prints what it did with each:

  the declaration  each feature row's Checks cell, "clause [ID, ID]; ..." - tools/qa/step_map.py
  the verdicts     tools/qa/ledgers/<run>.tsv, extracted from that run's own results.md artifacts
  the weights      ROADMAP.md's effort table

WHAT IT WILL NOT DO. It will not count a step it cannot measure: a step whose ids are declared but absent from the ledger
is printed as unmeasured and counted nowhere, not at zero. A step with declared ids and no weight is printed as "no weight
for <step>" and named, not dropped. A control id (-CTL, or a TSW- precondition) never satisfies a clause. A MANUAL row
satisfies nothing in the instrument total; a clause that is manual-only by its own declaration would land in a separate
"attested" subtotal, and there is no such declaration on this tree.

WHY THE OLD READER WAS WRONG, kept here because it is the defect this file exists to remove: it matched each step's
Verified cell with one token, so every step whose cell held prose was silently dropped (R11, R13, R14, R15 - 12.3 points)
and every percentage was computed over 87.7 instead of 100.
"""
import datetime
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, 'qa'))
import step_map  # the one reader of the feature table and its declared clauses

ROADMAP = os.path.join(ROOT, 'ROADMAP.md')
MATRIX = os.path.join(HERE, 'qa', 'QA_MATRIX.md')
CERT = os.path.join(HERE, 'qa', 'CERTIFICATE.md')
LEDGERS = os.path.join(HERE, 'qa', 'ledgers')
PROGRESS = os.path.join(ROOT, 'PROGRESS.md')
STATUS_RE = re.compile(r'^\| ((?:[FR]\d+[a-z]?|UX\d+)) \| ([^|]*) \| ([\d.]+) \| ([^|]*) \| ([^|]*) \|$')
# DAYS CAN BE HALF A DAY: F06b is 0.5, the frame judgement carved off F06. The int shape here silently dropped every
# row whose days were not whole, which took 5.7 points out of the denominator (100.0 -> 94.3) and made every weight in
# the bar a share of a total the plan does not have.
EFFORT_RE = re.compile(r'^\| ((?:[FR]\d+[a-z]?|UX\d+)) \| ([\d.]+) \| (\d+) \| (\d+) \| ([\d.]+) \| ([\d.]+) \|')


def status_rows():
    """[(step, name, weight, built, verified)] from ROADMAP.md's status table."""
    out = []
    for line in open(ROADMAP, encoding='utf-8'):
        m = STATUS_RE.match(line.rstrip())
        if m:
            out.append((m[1], m[2].strip(), float(m[3]), m[4].strip(), m[5].strip()))
    return out


def effort_weights():
    """{step: weight} from ROADMAP.md's effort table - the same numbers tools/weights.py writes."""
    out = {}
    for line in open(ROADMAP, encoding='utf-8'):
        m = EFFORT_RE.match(line.rstrip())
        if m:
            out[m[1]] = float(m[6])
    return out


def effort_rows(path=None):
    """[step id] for every row of ROADMAP.md's effort table - the table weights are derived from."""
    out = []
    for line in open(path or ROADMAP, encoding='utf-8'):
        m = EFFORT_RE.match(line)
        if m:
            out.append(m.group(1))
    return out


def denominator_problems(weights, rows, efforts):
    """[problem] for every way the denominator can be wrong, with both numbers named when they disagree.

    A WRONG DENOMINATOR IS THE WORST NUMBER IN THIS FILE. Every weight in the bar is a share of it, so one missing row
    changes every figure at once - and on 2026-12-14 EFFORT_RE dropped the rows whose days were not whole and printed
    "43 steps, weights summing to 94.3" in the same voice as a right one, with no red. The three ways it goes wrong are
    checked here rather than trusted: the weights sum, every status row has a weight, and the two tables name the same
    steps.
    """
    out = []
    total = round(sum(weights.values()), 1)
    if abs(total - 100.0) > 0.05:
        out.append("the status table's weights sum to %s, not 100.0 - every weight in the bar is a share of that total"
                   % total)
    missing = [r[0] for r in rows if r[0] not in weights]
    if missing:
        out.append('%d step(s) in the status table have no weight: %s' % (len(missing), ', '.join(missing[:8])))
    if len(efforts) != len(rows):
        out.append('the effort table holds %d row(s) and the status table %d - one of them is missing a step'
                   % (len(efforts), len(rows)))
    only_effort = sorted(set(efforts) - {r[0] for r in rows})
    only_status = sorted({r[0] for r in rows} - set(efforts))
    if only_effort:
        out.append('the effort table names step(s) the status table does not: %s' % ', '.join(only_effort[:8]))
    if only_status:
        out.append('the status table names step(s) the effort table does not: %s' % ', '.join(only_status[:8]))
    return out


def certifying_runs():
    """{step: run id} for every step CERTIFICATE.md certifies, read from the entry that says so."""
    text = open(CERT, encoding='utf-8').read() if os.path.exists(CERT) else ''
    out = {}
    for m in re.finditer(r'^## .*?run (\d+)\s*$(.*?)(?=^## |\Z)', text, re.M | re.S):
        for s in re.findall(r'\*\*([FR]\d+[a-z]?) is Verified by this run\.\*\*', m.group(2)):
            out[s] = m.group(1)
    return out


def ledger_product(run):
    """the product sha a run's own ledger header names, or None when it names none."""
    path = os.path.join(LEDGERS, '%s.tsv' % run)
    if not run or not os.path.exists(path):
        return None
    for line in open(path, encoding='utf-8'):
        m = re.match(r'# build: product ([0-9a-f]{7,40}),', line)
        if m:
            return m.group(1)
    return None


def certified_product():
    """the product the newest CERTIFICATE.md entry names, or None."""
    text = open(CERT, encoding='utf-8').read() if os.path.exists(CERT) else ''
    entries = re.findall(r'^## .*?$.*?(?=^## |\Z)', text, re.M | re.S)
    for e in reversed(entries):
        m = re.search(r'Product: `([0-9a-f]{7,40})`', e)
        if m:
            return m.group(1)
    return None


def other_product_note(steps, certified, product_of, cert_product):
    """A sentence naming every counted step whose ledger was measured on a DIFFERENT product, or ''.

    THE INSTRUMENT TOTAL IS A SUM ACROSS BUILDS AND IT READ LIKE A FIGURE ABOUT ONE. R18's 1.0 was measured on product
    4879dcb4, which is not an ancestor of main and is not on the build anyone installs, while F03's 1.8 is on the
    certificate's product. Printed as a bare "2.8 of 100.0" the total was read as one build's score. The rule that a
    number carries its tree cannot be remembered at every place the number is printed, so the printer says it.
    """
    if not cert_product:
        return ''
    out = []
    for s in steps:
        p = product_of(certified.get(s))
        if p and not (cert_product.startswith(p) or p.startswith(cert_product)):
            out.append('%s was measured on product %s (run %s)' % (s, p, certified.get(s)))
    if not out:
        return ''
    return ('; '.join(out) + ' - not the product this certificate names (%s), so this total mixes two builds and is not a'
            ' figure about one' % cert_product[:8])


def ledger(run):
    """{id: verdict} for one run's own row artifacts, or None when no ledger file exists."""
    path = os.path.join(LEDGERS, '%s.tsv' % run)
    if not os.path.exists(path):
        return None
    out = {}
    for line in open(path, encoding='utf-8'):
        if line.startswith('#') or not line.strip():
            continue
        parts = line.rstrip('\n').split('\t')
        if len(parts) >= 2:
            out[parts[0]] = parts[1]
    return out


def is_control(i):
    return i.endswith('-CTL') or i.startswith('TSW-')


def clause_state(ids, verdicts):
    """(state, counts) for one declared clause: only a PASS asserting row satisfies it."""
    asserting = [i for i in ids if not is_control(i)]
    if not asserting:
        return 'no asserting id - controls only', 0
    if any(verdicts.get(i) == 'FAIL' for i in asserting):
        return 'FAIL: ' + ', '.join(i for i in asserting if verdicts.get(i) == 'FAIL'), 0
    if all(verdicts.get(i) == 'PASS' for i in asserting):
        return 'PASS', 1
    return ('unmeasured: ' + ', '.join('%s=%s' % (i, verdicts.get(i) or 'absent') for i in asserting
                                       if verdicts.get(i) != 'PASS'), 0)


def manual_clause_state(ids, verdicts):
    """(state, ok) for a clause a human signs: a MANUAL row in the ledger satisfies it, nothing else does.

    A PASS cannot satisfy a manual-only clause, because the declaration says no row asserts it; if a PASS is present the
    clause still counts only when a MANUAL row is there too, and the line says so rather than quietly upgrading a
    signature into a measurement.
    """
    missing = [i for i in ids if verdicts.get(i) != 'MANUAL']
    if not missing:
        return 'MANUAL (signed)', 1
    return ('attested but unsigned: ' + ', '.join('%s=%s' % (i, verdicts.get(i) or 'absent') for i in missing), 0)


def compute(weights, certified, declared, get_ledger, total):
    """(lines, instrument, attested) - the arithmetic, with every input a parameter so it can be tested."""
    lines = []
    instrument = 0.0
    attested = 0.0
    attested_steps = []
    instrument_steps = []
    for step in sorted(certified):
        run = certified[step]
        v = get_ledger(run)
        if v is None:
            lines.append('%s: certified by run %s, but no ledger file tools/qa/ledgers/%s.tsv - unmeasured, counted nowhere'
                         % (step, run, run))
            continue
        if step not in declared:
            lines.append('%s: certified, but no feature row declares its criteria - cannot compute' % step)
            continue
        if step not in weights:
            lines.append('NO WEIGHT for %s: its ids are declared and it has a certifying run, but no weight in'
                         ' ROADMAP.md\'s effort table. Named here rather than dropped or counted at zero.' % step)
            continue
        _name, (clauses, problems) = declared[step]
        w = weights[step]
        covered = 0
        manual_flags = [bool(c[2]) for c in clauses]
        lines.append('%s (%s of %s): %d declared clause(s), ledger run %s' % (step, w, total, len(clauses), run))
        for text, ids, manual in clauses:
            state, ok = manual_clause_state(ids, v) if manual else clause_state(ids, v)
            covered += ok
            lines.append('    [%s] %s -> %s%s' % ('x' if ok else ' ', ', '.join(ids), state,
                                                  '   (manual-only by declaration)' if manual else ''))
        for pr in problems:
            lines.append('    DECLARATION PROBLEM: %s' % pr)
        # THREE OUTCOMES, NEVER A SPLIT. All clauses manual-only and signed -> the weight is attested; none manual-only and
        # every clause asserted -> the weight is instrument; anything in between is reported unmeasured with the reason and
        # counted in NEITHER subtotal. The tempting version splits the weight between the two, and a reader who sees a step
        # split will add the halves and believe the sum - and the sum of a measurement and a signature is not a measurement.
        if clauses and all(manual_flags):
            complete = covered == len(clauses) and not problems
            lines.append('    %s: %d of %d manual-only clause(s) signed -> %s of %s attested'
                         % (step, covered, len(clauses), w if complete else 0.0, total))
            if complete:
                attested += w
                attested_steps.append(step)
            continue
        if any(manual_flags):
            lines.append('    %s: MIXED declaration - %d manual-only clause(s) and %d instrument clause(s). Reported'
                         ' unmeasured with this reason and counted in NEITHER subtotal: "some of it is attested" is not a'
                         ' category.' % (step, sum(manual_flags), len(manual_flags) - sum(manual_flags)))
            continue
        complete = bool(clauses) and covered == len(clauses) and not problems
        lines.append('    %s: %d of %d clauses covered -> %s of %s'
                     % (step, covered, len(clauses), w if complete else 0.0, total))
        if complete:
            instrument += w
            instrument_steps.append(step)
    for step in sorted(declared):
        if step in weights or step in certified:
            continue
        _name, (clauses, _problems) = declared[step]
        if clauses:
            lines.append('no weight for %s: %d declared clause(s) and no weight in the effort table'
                         % (step, len(clauses)))
    return lines, instrument, attested, instrument_steps, attested_steps


def self_test():
    """The arithmetic has to be able to fail, or it proves nothing. Every case below is a way it must say no."""
    bad = 0

    def case(name, cond, detail=None):
        nonlocal bad
        if not cond:
            bad += 1
            print('  FAIL  %s   %s' % (name, detail if detail is not None else ''))
        else:
            print('  PASS  %s' % name)

    v = {'A-ONE': 'PASS', 'A-TWO': 'PASS', 'B-ONE': 'FAIL', 'C-ONE': 'MANUAL', 'D-ONE-CTL': 'PASS'}
    case('all ids PASS satisfies a clause', clause_state(['A-ONE', 'A-TWO'], v) == ('PASS', 1))
    case('one FAIL reds the clause and names it', clause_state(['A-ONE', 'B-ONE'], v) == ('FAIL: B-ONE', 0))
    case('an id absent from the ledger is unmeasured, not a pass',
         clause_state(['A-ONE', 'Z-ABSENT'], v) == ('unmeasured: Z-ABSENT=absent', 0))
    case('a MANUAL row satisfies nothing in the instrument', clause_state(['C-ONE'], v) == ('unmeasured: C-ONE=MANUAL', 0))
    case('a control-only clause has no asserting id', clause_state(['D-ONE-CTL'], v) == ('no asserting id - controls only', 0))
    case('a control never satisfies a clause it shares with a failing id',
         clause_state(['B-ONE', 'D-ONE-CTL'], v) == ('FAIL: B-ONE', 0))
    declared = {'R18': ('r18', ([('c1', ['A-ONE'], False), ('c2', ['A-TWO'], False)], [])),
                'R19': ('r19', ([('c1', ['C-ONE'], False)], [])),
                'R20': ('r20', ([('c1', ['A-ONE'], False)], ['a clause names no id: x']))}
    lines, inst, att, _is, _as = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: v, 100.0)
    case('a step with every clause covered earns its weight', inst == 1.0, lines)
    case('the instrument total is the weight, not a fraction of the clauses', inst == 1.0, inst)
    lines, inst, _a, _i, _s = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: {'A-ONE': 'PASS'}, 100.0)
    case('one uncovered clause zeroes the step', inst == 0.0, lines)
    case('the uncovered clause is printed with the id that was not measured',
         any('A-TWO=absent' in l for l in lines), lines)
    lines, inst, _a, _i, _s = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: None, 100.0)
    case('a missing ledger is unmeasured and counted nowhere',
         inst == 0.0 and any('no ledger file' in l for l in lines), lines)
    lines, inst, _a, _i, _s = compute({}, {'R18': 'RUN'}, declared, lambda r: v, 100.0)
    case('a step with declared ids and no weight is named, not dropped and not zero',
         any('NO WEIGHT for R18' in l for l in lines) and inst == 0.0, lines)
    lines, inst, _a, _i, _s = compute({'R18': 1.0}, {'R18': 'RUN'}, {'R18': ('r18', ([('c1', ['A-ONE'], False)], ['broken']))},
                             lambda r: v, 100.0)
    case('a declaration problem zeroes the step even when every clause passes', inst == 0.0, lines)
    lines, inst, _a, _i, _s = compute({'R19': 0.4}, {}, declared, lambda r: v, 100.0)
    case('a declared step with no weight is named from the declaration side, weightless and uncertified alike',
         any('no weight for R18' in l for l in lines), lines)
    case('a declared step that has a weight is not named as weightless', not any('no weight for R19' in l for l in lines))
    case('a step whose clauses are all controls earns nothing',
         compute({'R18': 1.0}, {'R18': 'RUN'}, {'R18': ('r18', ([('c1', ['D-ONE-CTL'], False)], []))},
                 lambda r: v, 100.0)[1] == 0.0)
    # THE ATTESTED PATH, in the three worlds QA asked for. Before this it was a constant 0.0 that no declaration could
    # ever move, so a manual-only step would have vanished from both subtotals.
    man = {'R19': ('r19', ([('his phone grants it', ['SIGNED-1'], True)], []))}
    signed = {'SIGNED-1': 'MANUAL'}
    lines, inst, att, _i, _s = compute({'R19': 0.4}, {'R19': 'RUN'}, man, lambda r: signed, 100.0)
    case('a manual-only clause signed by a MANUAL row earns its weight into attested', att == 0.4, lines)
    case('the same step adds nothing to the instrument total', inst == 0.0, lines)
    case('the signed clause prints as MANUAL, not as a pass',
         any('MANUAL (signed)' in l for l in lines), lines)
    lines, inst, att, _i, _s = compute({'R19': 0.4}, {'R19': 'RUN'}, man, lambda r: {}, 100.0)
    case('a manual-only clause with no MANUAL row in the ledger earns nothing and names the id',
         att == 0.0 and any('SIGNED-1=absent' in l for l in lines), lines)
    lines, inst, att, _i, _s = compute({'R19': 0.4}, {'R19': 'RUN'}, man, lambda r: {'SIGNED-1': 'PASS'}, 100.0)
    case('a PASS cannot satisfy a manual-only clause - a signature is not a measurement', att == 0.0, lines)
    mixed = {'R19': ('r19', ([('his phone grants it', ['SIGNED-1'], True), ('a row asserts this', ['A-ONE'], False)], []))}
    lines, inst, att, _i, _s = compute({'R19': 0.4}, {'R19': 'RUN'}, mixed,
                                       lambda r: {'SIGNED-1': 'MANUAL', 'A-ONE': 'PASS'}, 100.0)
    case('a mixed declaration earns nothing into attested', att == 0.0, lines)
    case('a mixed declaration earns nothing into instrument either', inst == 0.0, lines)
    # THE FOURTH DECLARATION PROBLEM ZEROES AN ATTESTED STEP THROUGH THE PATH THAT ALREADY EXISTS.
    manbad = {'R19': ('r19', ([('his phone grants it', ['SIGNED-1'], True)],
                              ['the row declares SIGNED-2 and no clause names it']))}
    blines, binst, batt, _bi, _bs = compute({'R19': 0.4}, {'R19': 'RUN'}, manbad, lambda r: signed, 100.0)
    case('an attested step with a declaration problem earns nothing', batt == 0.0, blines)
    case('and the problem is printed on the step it belongs to',
         any('DECLARATION PROBLEM' in l and 'SIGNED-2' in l for l in blines), blines)
    case('a mixed declaration reports as unmeasured with the reason',
         any('MIXED declaration' in l and 'NEITHER subtotal' in l for l in lines), lines)
    # THE MIXED-PRODUCT NOTE, in both directions: a counted step measured elsewhere is named with its product, and a
    # total whose counted steps are all on this product says nothing extra.
    prods = {'RUN1': '4879dcb4', 'RUN2': '0f648853'}
    note = other_product_note(['R18', 'F03'], {'R18': 'RUN1', 'F03': 'RUN2'}, lambda r: prods.get(r), '0f648853fd77')
    case('a counted step measured on another product is named with that product',
         'R18 was measured on product 4879dcb4' in note and 'F03 was measured' not in note, note)
    case('and the note says the total is not a figure about one build', 'mixes two builds' in note, note)
    case('a total whose counted steps are all on this product carries no note',
         other_product_note(['F03'], {'F03': 'RUN2'}, lambda r: prods.get(r), '0f648853fd77') == '')
    # THE ID PATTERN, WHICH IS THE POPULATION. F06c is a step in QA_MATRIX; the two readers here accepted only [ab]?
    # suffixes, so its weight would have left the sum without a word while the file still claimed 100.
    case('the effort reader sees a step id with a suffix past b',
         bool(EFFORT_RE.match('| F06c | 1.5 | 2 | 3 | 2.2 | 0.7 | x |')))
    case('and so does the status reader',
         bool(STATUS_RE.match('| F06c | six-c | 0.7 | v1 | - |')))
    print('progress self-test: %d case(s) wrong' % bad)
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    rows = status_rows()
    weights = effort_weights()
    total = round(sum(weights.values()), 1)
    certified = certifying_runs()
    declared = {s: (name, step_map.criterion_pairs(checks)) for s, name, checks in step_map.feature_rows(MATRIX)}
    cache = {}

    def get_ledger(run):
        if run not in cache:
            cache[run] = ledger(run)
        return cache[run]

    denom = denominator_problems(weights, rows, effort_rows())
    lines, instrument, attested, instrument_steps, attested_steps = compute(weights, certified, declared, get_ledger, total)
    head = ['denominator: %d steps in ROADMAP.md, weights summing to %s (tools/weights.py\'s own numbers)'
            % (len(rows), total)]
    mix = other_product_note(instrument_steps, certified, ledger_product, certified_product())
    tail = ['instrument: %s of %s - the weight of steps whose every declared clause has a passing asserting row (%s)%s'
            % (round(instrument, 1), total, ', '.join(instrument_steps) or 'no step',
               ('; ' + mix) if mix else ''),
            'attested: %s of %s - steps whose every clause is manual-only by declaration and signed by a MANUAL row,'
            ' no date recorded on this tree (%s)'
            % (round(attested, 1), total,
               ', '.join(attested_steps) if attested_steps else
               'no step declares a manual-only clause, so the category exists and is empty')]
    marked = [r for r in rows if r[4] not in ('-', '') and r[0] not in certified]
    tail.append('claimed and not re-earned: %d steps, %s points: %s'
                % (len(marked), round(sum(r[2] for r in marked), 1), ', '.join(r[0] for r in marked) or 'none'))
    body = ['# KeyPort progress', '', 'Updated: ' + datetime.date.today().isoformat(), '',
            '**The bar, computed from declared criteria and a certifying run\'s own ledger.**', '']
    # THE DENOMINATOR ASSERTED BEFORE THE BAR IS QUOTED. A red here says the figure below is computed over a total the
    # plan does not have, which is worse than no figure: it reads exactly like a right one.
    if denom:
        body += ['- DENOMINATOR RED - the bar below is not quotable until this is fixed:'] + ['    ' + d for d in denom]
    body += ['- ' + l if not l.startswith('    ') else l for l in head + lines + tail]
    kept = []
    if os.path.exists(PROGRESS):
        keep = False
        for line in open(PROGRESS, encoding='utf-8').read().splitlines():
            if line.startswith('kp-'):
                keep = True
            if keep:
                kept.append(line)
    if kept:
        body += ['', 'Notes below the generated block are hand-written and kept by this script:', ''] + kept
    text = '\n'.join(body).rstrip() + '\n'
    open(PROGRESS, 'w', encoding='utf-8').write(text)
    print(text)
    return 1 if denom else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
