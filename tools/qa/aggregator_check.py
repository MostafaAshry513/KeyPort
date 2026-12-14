#!/usr/bin/env python3
"""The refresh may excuse an id a gate member declares but does not write only if someone else verifiably computes it.

WHY. Run 49368943197 could not re-certify gate_walk.sh: its ledger lacks W13-GAP-ROWS and W14-REGRESSION because gate mode
(GATE_WALK_ONLY) leaves them to other jobs. An excuse list nobody verifies is a hand-list, so tools/qa/aggregator_computed.txt
is read against the workflow that actually does the computing, in both directions.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))


def read_table(path):
    out = []
    for line in open(path, encoding='utf-8'):
        line = line.split('#', 1)[0].strip()
        if line:
            parts = line.split()
            if len(parts) == 3:
                out.append(tuple(parts))
    return out


def excused(script, path=None):
    """The ids the refresh may excuse for one script (used by gate_entry_check)."""
    path = path or os.path.join(HERE, 'aggregator_computed.txt')
    if not os.path.exists(path):
        return set()
    return {i for s, i, _ in read_table(path) if s == script}


def problems(table, workflow_text):
    out = []
    # the --except lists, per script, at every site the workflow writes one
    excepts = {}
    for m in re.finditer(r'(\S+\.sh)\)\s*EX="--except ([A-Z0-9,_-]+)"', workflow_text):
        excepts.setdefault(m.group(1), set()).add(frozenset(m.group(2).split(',')))
    for m in re.finditer(r'\[ "\$j" = (\S+\.sh) \] && EX="--except ([A-Z0-9,_-]+)"', workflow_text):
        excepts.setdefault(m.group(1), set()).add(frozenset(m.group(2).split(',')))
    named = {}
    for s, i, k in table:
        named.setdefault(s, set()).add(i)
    for s, ids in named.items():
        sites = excepts.get(s)
        if not sites:
            out.append('%s names %s but the workflow excepts nothing for it' % (s, ', '.join(sorted(ids))))
            continue
        for site in sites:
            if set(site) != ids:
                out.append('%s: the workflow excepts %s but this file names %s'
                           % (s, ', '.join(sorted(site)), ', '.join(sorted(ids))))
    for s in excepts:
        if s not in named:
            out.append('%s is excepted by the workflow and this file names none of its ids' % s)
    matrix = re.search(r'script: \[([^\]]*)\]', workflow_text)
    matrix_scripts = set(x.strip() for x in (matrix.group(1).split(',') if matrix else []))
    for s, i, k in table:
        if k == 'aggregator':
            if not re.search(r"printf '\\n%s: " % re.escape(i), workflow_text):
                out.append('%s %s says the aggregator computes it, but the workflow prints no "%s:" verdict line' % (s, i, i))
        elif k.startswith('job:'):
            if k[4:] not in matrix_scripts:
                out.append('%s %s says %s computes it, but that script is not in the gate matrix' % (s, i, k[4:]))
        else:
            out.append('%s %s has computed-by %r, which is neither "aggregator" nor "job:<script>"' % (s, i, k))
    return out


def self_test():
    wf = ('script: [gate_walk.sh, gap_rows.sh]\n gate_walk.sh) EX="--except W13-GAP-ROWS,W14-REGRESSION" ;;\n'
          ' [ "$j" = gate_walk.sh ] && EX="--except W13-GAP-ROWS,W14-REGRESSION"\n printf \'\\nW14-REGRESSION: %s.\'\n')
    good = [('gate_walk.sh', 'W14-REGRESSION', 'aggregator'), ('gate_walk.sh', 'W13-GAP-ROWS', 'job:gap_rows.sh')]
    fails = 0

    def case(name, ok):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        fails += 0 if ok else 1
    case('a consistent table is quiet', problems(good, wf) == [])
    case('an id the workflow does not except reds', problems(good + [('gate_walk.sh', 'W99-X', 'aggregator')], wf) != [])
    case('an id the workflow excepts and the table omits reds', problems(good[:1], wf) != [])
    case('an aggregator id with no printed verdict line reds',
         problems([('gate_walk.sh', 'W14-REGRESSION', 'aggregator'), ('gate_walk.sh', 'W13-GAP-ROWS', 'aggregator')], wf) != [])
    case('a job: script outside the matrix reds',
         problems([('gate_walk.sh', 'W14-REGRESSION', 'aggregator'), ('gate_walk.sh', 'W13-GAP-ROWS', 'job:nope.sh')], wf) != [])
    print('aggregator_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    table = read_table(os.path.join(HERE, 'aggregator_computed.txt'))
    wf = open(os.path.join(ROOT, '.github', 'workflows', 'qa-full-gate.yml'), encoding='utf-8').read()
    got = problems(table, wf)
    for g in got:
        print('aggregator ids: ' + g)
    print('aggregator ids: %d id(s) named, %d problem(s)' % (len(table), len(got)))
    return 1 if got else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
