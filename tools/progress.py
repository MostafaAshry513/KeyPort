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
STATUS_RE = re.compile(r'^\| ([FR]\d+[ab]?) \| ([^|]*) \| ([\d.]+) \| ([^|]*) \| ([^|]*) \|$')
EFFORT_RE = re.compile(r'^\| ([FR]\d+[ab]?) \| (\d+) \| (\d+) \| (\d+) \| ([\d.]+) \| ([\d.]+) \|')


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


def certifying_runs():
    """{step: run id} for every step CERTIFICATE.md certifies, read from the entry that says so."""
    text = open(CERT, encoding='utf-8').read() if os.path.exists(CERT) else ''
    out = {}
    for m in re.finditer(r'^## .*?run (\d+)\s*$(.*?)(?=^## |\Z)', text, re.M | re.S):
        for s in re.findall(r'\*\*([FR]\d+[ab]?) is Verified by this run\.\*\*', m.group(2)):
            out[s] = m.group(1)
    return out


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


def compute(weights, certified, declared, get_ledger, total):
    """(lines, instrument, attested) - the arithmetic, with every input a parameter so it can be tested."""
    lines = []
    instrument = 0.0
    attested = 0.0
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
        lines.append('%s (%s of %s): %d declared clause(s), ledger run %s' % (step, w, total, len(clauses), run))
        for text, ids in clauses:
            state, ok = clause_state(ids, v)
            covered += ok
            lines.append('    [%s] %s -> %s' % ('x' if ok else ' ', ', '.join(ids), state))
        for pr in problems:
            lines.append('    DECLARATION PROBLEM: %s' % pr)
        complete = bool(clauses) and covered == len(clauses) and not problems
        lines.append('    %s: %d of %d clauses covered -> %s of %s'
                     % (step, covered, len(clauses), w if complete else 0.0, total))
        if complete:
            instrument += w
    for step in sorted(declared):
        if step in weights or step in certified:
            continue
        _name, (clauses, _problems) = declared[step]
        if clauses:
            lines.append('no weight for %s: %d declared clause(s) and no weight in the effort table'
                         % (step, len(clauses)))
    return lines, instrument, attested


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
    declared = {'R18': ('r18', ([('c1', ['A-ONE']), ('c2', ['A-TWO'])], [])),
                'R19': ('r19', ([('c1', ['C-ONE'])], [])),
                'R20': ('r20', ([('c1', ['A-ONE'])], ['a clause names no id: x']))}
    lines, inst, att = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: v, 100.0)
    case('a step with every clause covered earns its weight', inst == 1.0, lines)
    case('the instrument total is the weight, not a fraction of the clauses', inst == 1.0, inst)
    lines, inst, _ = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: {'A-ONE': 'PASS'}, 100.0)
    case('one uncovered clause zeroes the step', inst == 0.0, lines)
    case('the uncovered clause is printed with the id that was not measured',
         any('A-TWO=absent' in l for l in lines), lines)
    lines, inst, _ = compute({'R18': 1.0}, {'R18': 'RUN'}, declared, lambda r: None, 100.0)
    case('a missing ledger is unmeasured and counted nowhere',
         inst == 0.0 and any('no ledger file' in l for l in lines), lines)
    lines, inst, _ = compute({}, {'R18': 'RUN'}, declared, lambda r: v, 100.0)
    case('a step with declared ids and no weight is named, not dropped and not zero',
         any('NO WEIGHT for R18' in l for l in lines) and inst == 0.0, lines)
    lines, inst, _ = compute({'R18': 1.0}, {'R18': 'RUN'}, {'R18': ('r18', ([('c1', ['A-ONE'])], ['broken']))},
                             lambda r: v, 100.0)
    case('a declaration problem zeroes the step even when every clause passes', inst == 0.0, lines)
    lines, inst, _ = compute({'R19': 0.4}, {}, declared, lambda r: v, 100.0)
    case('a declared step with no weight is named from the declaration side, weightless and uncertified alike',
         any('no weight for R18' in l for l in lines), lines)
    case('a declared step that has a weight is not named as weightless', not any('no weight for R19' in l for l in lines))
    case('a step whose clauses are all controls earns nothing',
         compute({'R18': 1.0}, {'R18': 'RUN'}, {'R18': ('r18', ([('c1', ['D-ONE-CTL'])], []))},
                 lambda r: v, 100.0)[1] == 0.0)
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

    lines, instrument, attested = compute(weights, certified, declared, get_ledger, total)
    head = ['denominator: %d steps in ROADMAP.md, weights summing to %s (tools/weights.py\'s own numbers)'
            % (len(rows), total)]
    tail = ['instrument: %s of %s - the weight of steps whose every declared clause has a passing asserting row'
            % (round(instrument, 1), total),
            'attested: %s - steps whose clauses are manual-only by their own declaration (none on this tree)' % attested]
    marked = [r for r in rows if r[4] not in ('-', '') and r[0] not in certified]
    tail.append('claimed and not re-earned: %d steps, %s points: %s'
                % (len(marked), round(sum(r[2] for r in marked), 1), ', '.join(r[0] for r in marked) or 'none'))
    body = ['# KeyPort progress', '', 'Updated: ' + datetime.date.today().isoformat(), '',
            '**The bar, computed from declared criteria and a certifying run\'s own ledger.**', '']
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
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
