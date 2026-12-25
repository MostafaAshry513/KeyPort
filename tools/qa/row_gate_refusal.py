#!/usr/bin/env python3
"""A refusal that exists only in the log is invisible in the artifact, and the artifact is what people read later.

WHY THIS EXISTS
    Run 51757134828's typedef arm produced a results.md containing its table header and its "Tested build" line and no
    row at all. The row gate in qa-multi.yml refused it correctly - row_population_check reds a ledger with no row, with
    a sentence naming the arm - but that sentence went to the run log and the step annotation, not into the file. So the
    artifact on disk looked like a results file, and anyone checking whether the file was there found it and moved on.

WHAT IT WRITES, AND WHY IT CANNOT BE MISTAKEN FOR A MEASURED ROW
    One row with the id GATE-REFUSAL and the verdict REFUSED. REFUSED is deliberately not one of the verdicts anything
    counts - aggregate_counts' set is PASS, MANUAL, FAIL, NO-CONTROL, NO-SIGNAL, ALLOW - and GATE-REFUSAL is not an id
    any script declares, so the population check cannot read it as a row the script wrote. It is a refusal row: it says
    the ledger measured nothing and why, in the column a reader scans.

USAGE
    python3 tools/qa/row_gate_refusal.py --results FILE [--why "..."]
    exit 0 when the file has a measured row (nothing written), 1 when it did not (row written), 2 when there is no file
"""
import argparse
import os
import re
import sys

MARK = 'GATE-REFUSAL'
VERDICT = 'REFUSED'
HEADER_PREFIXES = ('| Step |', '| --- |', '| ---', '|---')


def data_rows(text):
    """The rows of the table, header and separator excluded, comments and the provenance line not counted."""
    out = []
    for line in text.splitlines():
        s = line.strip()
        if s[:1] != '|':   # the one comparison the verdict turns on: a row is a line that starts with a pipe
            continue
        if any(s.startswith(p) for p in HEADER_PREFIXES):
            continue
        out.append(s)
    return out


def judge_wiring(root='.'):
    """The verdict a push can reach about this checker: the gate still calls it, and its row still cannot be counted.

    WHY THIS IS A MODE AND NOT A SELF-TEST. wf_lint refuses to call a checker judged when its only push route is
    --self-test, for a reason it writes down: a self-test proves the fixtures red, and a checker whose only route is its
    own self-test can be red for months and stop nothing. This checker's real input is a CI ledger, which a push does
    not have - so what a push CAN judge is the two things that made its refusal invisible in the first place: that the
    gate step still calls it, and that the row it writes is still not mistakable for a measured one. If either moves,
    the refusal goes back to living only in the log and nobody finds out.
    """
    bad = []
    wf = os.path.join(root, '.github', 'workflows', 'qa-multi.yml')
    if not os.path.isfile(wf):
        bad.append('%s is not in the tree, so nothing calls this checker on a run' % wf)
    elif 'row_gate_refusal.py' not in open(wf, errors='ignore').read():
        bad.append('%s no longer calls row_gate_refusal.py, so a ledger with no row is refused in the log only' % wf)
    ac = os.path.join(root, 'tools', 'qa', 'aggregate_counts.py')
    if not os.path.isfile(ac):
        bad.append('%s is not in the tree, so nothing here can say whether REFUSED is countable' % ac)
    else:
        m = re.search(r'ROW_DERIVED\s*=\s*\[([^\]]*)\]', open(ac, errors='ignore').read())
        if not m:
            bad.append('aggregate_counts.py no longer declares ROW_DERIVED, so the set of counted verdicts cannot be read')
        elif VERDICT in m.group(1):
            bad.append('%s is now in aggregate_counts ROW_DERIVED, so a refusal row would be counted as a measured verdict'
                       % VERDICT)
    for dirpath, _dirs, names in os.walk(os.path.join(root, 'tools', 'qa')):
        for n in names:
            if not n.endswith('.sh'):
                continue
            p = os.path.join(dirpath, n)
            if MARK in open(p, errors='ignore').read():
                bad.append('%s declares %s, the id this checker writes for a ledger that measured nothing'
                           % (os.path.relpath(p, root), MARK))
    for b in bad:
        print('::error file=tools/qa/row_gate_refusal.py::%s' % b)
    print('row gate refusal wiring: %s' % ('clean' if not bad else '%d problem(s)' % len(bad)))
    return 0 if not bad else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--results', required=True)
    ap.add_argument('--why', default='the row gate found no measured row in this ledger')
    a = ap.parse_args(argv[1:])
    try:
        text = open(a.results, encoding='utf-8', errors='replace').read()
    except OSError:
        print('row gate refusal: no %s to write into' % a.results)
        return 2
    if data_rows(text):
        return 0
    row = '| %s | the row gate refused this ledger | %s | %s: the file carried a header and no row, so no id in it was measured |' \
          % (MARK, VERDICT, a.why)
    if not text.endswith('\n'):
        text += '\n'
    open(a.results, 'w', encoding='utf-8').write(text + row + '\n')
    print(row)
    return 1


def self_test():
    import os
    import tempfile
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    d = tempfile.mkdtemp()
    header = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n\nTested build: product x, build run y\n'

    p = os.path.join(d, 'header-only.md')
    open(p, 'w').write(header)
    rc = main(['x', '--results', p])
    body = open(p).read()
    case('a header-only ledger gets a refusal row and exit 1', rc == 1 and MARK in body, (rc, body[-120:]))
    case('the refusal row is not a verdict anything counts',
         ('| %s |' % VERDICT) in body and VERDICT not in ('PASS', 'MANUAL', 'FAIL', 'NO-CONTROL', 'NO-SIGNAL', 'ALLOW'), body[-120:])
    case('the row is appended after the provenance line, not before it',
         body.index('Tested build') < body.index(MARK), body)

    p2 = os.path.join(d, 'empty.md')
    open(p2, 'w').write('')
    rc = main(['x', '--results', p2])
    case('an empty ledger gets the same row and exit 1', rc == 1 and MARK in open(p2).read(), rc)

    p3 = os.path.join(d, 'measured.md')
    open(p3, 'w').write(header + '| T1 | the feature | PASS | evidence |\n')
    rc = main(['x', '--results', p3])
    case('a ledger with a measured row is left alone and exits 0', rc == 0 and MARK not in open(p3).read(), rc)

    rc = main(['x', '--results', os.path.join(d, 'absent.md')])
    case('no file at all is exit 2, not a silent pass', rc == 2, rc)

    # THE REFUSAL MUST NOT SURVIVE INTO A COUNT. aggregate_counts owns the verdict set; if REFUSED were ever added to
    # it, a refused ledger would start counting as a measured one, which is the defect this file exists to make visible.
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import aggregate_counts
        case('REFUSED is not in the verdict set aggregate_counts counts',
             VERDICT not in getattr(aggregate_counts, 'ROW_DERIVED', ()), getattr(aggregate_counts, 'ROW_DERIVED', None))
    except Exception as e:
        case('REFUSED is not in the verdict set aggregate_counts counts', False, e)

    print('row_gate_refusal self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    if '--judge-wiring' in sys.argv:
        sys.exit(judge_wiring())
    sys.exit(main(sys.argv))
