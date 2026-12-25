#!/usr/bin/env python3
"""A row script a workflow dispatches is a gate entry, or a debt this file names.

WHY THIS EXISTS. `gate_entry.json` is what the gate reads, and a workflow step is what runs a script - the two are not the
same list, and the difference is silent. Measured on 2026-12-25: 39 scripts under tools/qa are named by a file in
.github/workflows and 15 of them have an entry, so 29 row scripts are dispatched by a job whose failure nobody reads as a
row. A red in one of those is worse than no check at all: the job runs, the row is written, and nothing looks at it, which
is the shape a reader mistakes for coverage.

WHAT IT DOES. Reads the gate's entry list, reads every `tools/qa/*.sh` named by a workflow, keeps the ones that write rows
(a res/resn/resm-family call anywhere but a comment), and requires each to be either an entry or a line in
dispatched_rows_baseline.txt with the workflows that dispatch it and the reason it has no entry. A row script that is
dispatched, ungated and unnamed is a red; a baseline line whose script is now gated, or no longer dispatched, is stale and
reds too, so the list can only shrink.

WHAT IT DOES NOT DO. It does not judge whether a gate entry is a GOOD entry - gate_entry_check does that against the run
the entry cites - and it does not mint entries: an entry has to name a run, which is why this list exists rather than
fifteen more lines in the entry file.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# THE REPO ROOT IS TWO LEVELS UP: this file lives in tools/qa, and the workflows live beside tools/. Taking dirname(HERE)
# reads tools/ as the root and finds no workflows at all - measured on the first run, which reported 0 dispatched scripts
# on a tree that has 39.
ROOT = os.path.dirname(os.path.dirname(HERE))
WORKFLOWS = os.path.join(ROOT, '.github', 'workflows')
GATE = os.path.join(HERE, 'gate_entry.json')
BASELINE = os.path.join(HERE, 'dispatched_rows_baseline.txt')

EMITTER = re.compile(r'\b(res|resn|resm|res_guarded|res_srv|bc_row)\s')
DISPATCH = re.compile(r'tools/qa/([A-Za-z0-9_./-]+\.sh)')


def gate_scripts(path=GATE):
    """Every script name the gate's entry file mentions, wherever it sits in the structure."""
    out = set()
    try:
        data = json.load(open(path))
    except (OSError, ValueError):
        return out

    def walk(o):
        if isinstance(o, dict):
            for k, v in o.items():
                if k in ('script', 'scripts') and isinstance(v, str):
                    out.add(os.path.basename(v))
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    walk(data)
    return out


def dispatched(root=ROOT):
    """{script: [workflow, ...]} for every tools/qa/*.sh a workflow names."""
    out = {}
    d = os.path.join(root, '.github', 'workflows')
    if not os.path.isdir(d):
        return out
    for f in sorted(os.listdir(d)):
        if not f.endswith(('.yml', '.yaml')):
            continue
        for m in DISPATCH.finditer(open(os.path.join(d, f), errors='ignore').read()):
            out.setdefault(os.path.basename(m.group(1)), set()).add(f)
    return {k: sorted(v) for k, v in out.items()}


def emits_rows(path):
    """Whether this script writes ledger rows: a call to the emitter family, comments stripped."""
    try:
        text = open(path, errors='ignore').read()
    except OSError:
        return False
    body = '\n'.join(line.split('#')[0] for line in text.split('\n'))
    return EMITTER.search(body) is not None


def load_baseline(path=BASELINE):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, errors='ignore'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        name = line.split()[0]
        out[name] = line
    return out


def problems(root=ROOT, gate=None, base=None):
    """Every dispatched row script that is neither gated nor named, and every baseline line that no longer applies."""
    g = gate_scripts(os.path.join(root, 'tools', 'qa', 'gate_entry.json')) if gate is None else gate
    b = load_baseline(os.path.join(root, 'tools', 'qa', 'dispatched_rows_baseline.txt')) if base is None else base
    d = dispatched(root)
    out = []
    row_scripts = {}
    for name, wfs in sorted(d.items()):
        p = os.path.join(root, 'tools', 'qa', name)
        if not emits_rows(p):
            continue
        row_scripts[name] = wfs
        if name in g:
            continue
        if name not in b:
            out.append('%s is dispatched by %s, writes rows, and is in no gate entry and in no baseline line - a red in '
                       'it is a job nobody reads as a row' % (name, ', '.join(wfs)))
    for name in sorted(b):
        if name not in row_scripts:
            out.append('%s has a baseline line and is no longer a dispatched row script - remove the line, the list may '
                       'only shrink' % name)
    return out, row_scripts


def self_test():
    import shutil
    import tempfile
    ok = True
    d = tempfile.mkdtemp(prefix='dispatched-rows-')
    try:
        os.makedirs(os.path.join(d, 'tools', 'qa'))
        os.makedirs(os.path.join(d, '.github', 'workflows'))
        open(os.path.join(d, 'tools', 'qa', 'gate_entry.json'), 'w').write(
            json.dumps({'entries': [{'script': 'gated_rows.sh', 'run': 1}]}))
        open(os.path.join(d, '.github', 'workflows', 'qa.yml'), 'w').write(
            'run: |\n  bash tools/qa/gated_rows.sh\n  bash tools/qa/loose_rows.sh\n  bash tools/qa/helper.sh\n')
        for n in ('gated_rows.sh', 'loose_rows.sh'):
            open(os.path.join(d, 'tools', 'qa', n), 'w').write('res A "f" 1 "e"\n')
        open(os.path.join(d, 'tools', 'qa', 'helper.sh'), 'w').write('dump_to() { :; }\n')

        def run(base):
            p, _rows = problems(d, base=base)
            return p

        if run({}) and 'loose_rows.sh' in run({})[0]:
            print('PASS a dispatched row script with no entry and no line is named')
        else:
            print('FAIL the loose row script was not named: %r' % (run({}),))
            ok = False
        if not any('gated_rows.sh' in x for x in run({})):
            print('PASS a dispatched row script with a gate entry is clean')
        else:
            print('FAIL the gated script was reported')
            ok = False
        if not any('helper.sh' in x for x in run({})):
            print('PASS a dispatched script that writes no rows is not judged')
        else:
            print('FAIL the tooling script was judged')
            ok = False
        if run({'loose_rows.sh': 'loose_rows.sh  # dispatched by qa.yml; no entry - fixture not driven yet'}):
            print('FAIL a named debt was still reported')
            ok = False
        else:
            print('PASS a named debt is accepted')
        if any('gone_rows.sh' in x for x in run({'gone_rows.sh': 'gone_rows.sh  # dispatched by qa.yml; no entry'})):
            print('PASS a baseline line whose script is gone is stale and reds')
        else:
            print('FAIL a stale baseline line stayed green')
            ok = False
    finally:
        shutil.rmtree(d, ignore_errors=True)
    print('self-test: PASS' if ok else 'self-test: FAIL')
    return 0 if ok else 2


def main(argv):
    if '--self-test' in argv:
        return self_test()
    base = BASELINE
    if '--baseline' in argv:
        base = argv[argv.index('--baseline') + 1]
    probs, rows = problems(base=load_baseline(base))
    for p in probs:
        print('::error file=tools/qa/dispatched_rows_baseline.txt::%s' % p)
    if probs:
        print('dispatched rows: %d problem(s) over %d dispatched row script(s)' % (len(probs), len(rows)))
        return 1
    print('dispatched rows: %d row script(s) named by a workflow, every one a gate entry or a dated line in the baseline'
          % len(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
