#!/usr/bin/env python3
"""Every job in qa-rows.yml that writes a ledger gates on that ledger, and the gate is one that can refuse.

WHY THIS EXISTS
  Nineteen jobs in qa-rows.yml wrote a results.md that nothing read, so a FAIL row in any of them could not
  colour the run: run 51096543916 called job f16 success over a ledger carrying four FAIL rows. Adding the
  gate steps fixes today's tree and says nothing about the job somebody adds next week, so the absence has to
  be visible instead - the same rule wf_lint applies to a script nothing invokes, one level up.

  A gate step is also only a gate if it reads THIS job's ledger. This file already carried four steps whose
  name promised one script and whose body ran another (saveall, closeall and termzoom each said "Run
  indent_sel_rows"), which is how a copy-pasted gate ends up watching a neighbour's file and reading green
  while its own rows are red. Both directions are defects here: a ledger with no gate, and a gate on a ledger
  its job does not write.

WHAT IT CHECKS, per job
  - every '<dir>/results.md' its steps name, or '<dir>-out' its row script is given, has a gate step
  - that step reads exactly that path, so a gate cannot watch a neighbour's ledger
  - that step carries 'if: always()', because a gate that is skipped when an earlier step failed says nothing
    about the ledger, and a silent skip reads like a pass

  A gate step is a row_gate.py call, or - for the two steps termprobe carried before that script existed - an
  inline block that names its ledger and greps both '| FAIL |' and '| PASS |'. Those two keep the behaviour
  they had, so they are recognised rather than rewritten; deleting one still reds here, because the ledger
  it gated then has no gate.

WHY THIS FILE AND NOT EVERY WORKFLOW
  qa-multi.yml gates every matrix arm centrally, on one ledger path shared by the whole matrix; a rule that
  demanded a gate step per ledger would be wrong there. The rule holds where one job is one script and one
  ledger, which is what qa-rows.yml is, so that file is the subject and the check takes a path if another
  file ever earns the same shape.

USAGE
  python3 tools/qa/row_gate_wiring_check.py             judge .github/workflows/qa-rows.yml
  python3 tools/qa/row_gate_wiring_check.py FILE...     judge another copy, which is how it is shown red
  python3 tools/qa/row_gate_wiring_check.py --self-test prove it reds on each way a gate goes missing
Exit 0 clean, 1 defect, 2 the file could not be judged, 3 the self-test did not behave.
"""
import copy
import os
import re
import sys
import tempfile

try:
    import yaml
except ImportError:  # the tools box has no PyYAML; CI and the workspace box do
    yaml = None

WFDIR = os.path.join('.github', 'workflows')
# THE SUBJECTS: every workflow whose jobs are one script and one ledger, and the one job in qa-split that is. A file
# with None means every job that writes a ledger; a list names the jobs, for a workflow whose other jobs (qa-split's
# merge, which rewrites the union and reds on it itself) are a different shape.
SUBJECTS = [
    ('qa-rows.yml', None),
    ('qa-touch.yml', None),
    ('qa-fold.yml', None),
    ('qa-emulator.yml', None),
    ('capture-features.yml', None),
    ('qa-split.yml', ['split']),
]
GATE = 'row_gate.py'
LEDGER = re.compile(r'([A-Za-z0-9_.-]+)/results\.md')
OUTDIR = re.compile(r'(?:^|[\s\'"])([A-Za-z0-9_.-]+-out)(?=[\s\'"]|$)')


def _texts(job):
    """Every line of a job that could name a file: the run blocks and the emulator's script."""
    out = []
    for s in job.get('steps') or []:
        if isinstance(s.get('run'), str):
            out.append(s['run'])
        script = (s.get('with') or {}).get('script')
        if isinstance(script, str):
            out.append(script)
    return out


def ledgers(job):
    """The ledgers this job writes, as '<dir>/results.md'."""
    found = set()
    for t in _texts(job):
        for d in LEDGER.findall(t):
            found.add('%s/results.md' % d)
        for d in OUTDIR.findall(t):
            found.add('%s/results.md' % d)
    return found


INLINE = ("'| FAIL |'", "'| PASS |'")


def gates(job):
    """[(the ledgers this step gates, does it carry if: always())], one entry per gate step."""
    out = []
    for s in job.get('steps') or []:
        run = s.get('run') if isinstance(s.get('run'), str) else ''
        if not run:
            continue
        always = str(s.get('if', '')).strip() == 'always()'
        if GATE in run:
            m = LEDGER.search(run.split(GATE, 1)[1])
            out.append(({m.group(0)} if m else set(), always))
        elif all(tok in run for tok in INLINE):
            out.append(({m.group(0) for m in LEDGER.finditer(run)}, always))
    return out


def defects(doc, only=None):
    """Every job that writes a ledger nothing gates, and every gate watching a file its job does not write.

    `only` names the jobs to judge, for a workflow where some jobs are a different shape; None judges every job.
    """
    bad = []
    jobs = (doc or {}).get('jobs') or {}
    for name, job in jobs.items():
        if not isinstance(job, dict):
            continue
        if only is not None and name not in only:
            continue
        written, gated = ledgers(job), gates(job)
        reads = set()
        for gs, _ in gated:
            reads |= gs
        for f in sorted(written - reads):
            bad.append('%s: writes %s and no step gates on it, so a FAIL row there cannot colour the run'
                       % (name, f))
        for gs, always in gated:
            for g in sorted(gs - written):
                bad.append('%s: a gate step reads %s, which this job does not write - a gate on a neighbour\'s '
                           'ledger reads green whatever this job\'s rows did' % (name, g))
            if not gs:
                bad.append('%s: a gate step names no ledger at all, so nothing says which rows it judged' % name)
            if not always:
                bad.append('%s: the gate step for %s has no "if: always()", so a failed step before it skips the '
                           'gate and the skip reads like a pass' % (name, ', '.join(sorted(gs)) or 'a ledger'))
    return bad


def _load(path):
    if yaml is None:
        return None, 'PyYAML is not installed, so nothing was checked'
    try:
        doc = yaml.safe_load(open(path, encoding='utf-8'))
    except Exception as e:
        return None, '%s: %s' % (path, e)
    if not isinstance(doc, dict) or not isinstance(doc.get('jobs'), dict):
        return None, '%s: no jobs mapping, so there is nothing to judge' % path
    return doc, None


def pick_subject(jobs, with_gates):
    """The job the cases mutate: the rows job this tree ships, or the first job with a gate when there is no f16.

    A FUNCTION SO BOTH BRANCHES CAN BE ASKED. Written inline as a conditional expression, the fallback was never taken on
    this tree - f16 is a job - so flipping the membership test changed nothing observable. Asked directly, each branch has
    an answer, and the branch that no longer gets used still has to be right.
    """
    return 'f16' if 'f16' in jobs else with_gates[0]


def self_test(path=os.path.join(WFDIR, 'qa-rows.yml')):
    """Four ways a gate goes missing, each built from the real file so the cases cannot drift from it.

    Every case is a mutation of the document this tree ships, judged by the same defects() the check runs, so
    a case that stops being constructible is a named failure rather than a silent pass.
    """
    doc, err = _load(path)
    if err:
        print('row_gate_wiring_check self-test: %s' % err)
        return 3
    jobs = doc['jobs']
    with_gates = [n for n, j in jobs.items() if gates(j)]
    if not with_gates:
        print('row_gate_wiring_check self-test: %s has no %s step to mutate, so no case can be built' % (path, GATE))
        return 3
    subject = pick_subject(jobs, with_gates)
    tmp = tempfile.mkdtemp()

    def case(name, ok):
        print('%s %s' % ('ok  ' if ok else 'FAIL', name))
        return 0 if ok else 1

    def run(name, mutate, want):
        d = copy.deepcopy(doc)
        mutate(d['jobs'])
        p = os.path.join(tmp, re.sub(r'\W+', '_', name) + '.yml')
        open(p, 'w', encoding='utf-8').write(yaml.safe_dump(d))
        got = defects(yaml.safe_load(open(p, encoding='utf-8')))
        ok = bool(got) == want
        print('%s %s (%d defect(s))%s' % ('ok  ' if ok else 'FAIL', name, len(got),
                                          '' if ok else '\n  ' + '\n  '.join(got)))
        return 0 if ok else 1

    bad = 0
    bad += run('the tree as it is', lambda j: None, False)
    # The two branches of the subject choice, asked directly: the rows job when the tree has one, the first gated job when
    # it does not. Without this the fallback was decoration - nothing on this tree ever took it.
    bad += case('the mutated job is the rows job when the tree has one', pick_subject({'f16': {}}, ['f16']) == 'f16')
    bad += case('and the first gated job when it does not',
                pick_subject({'other': {}}, ['other']) == 'other')

    def drop(j):
        j[subject]['steps'] = [s for s in j[subject]['steps'] if GATE not in (s.get('run') or '')]

    def retarget(j):
        for s in j[subject]['steps']:
            if GATE in (s.get('run') or ''):
                s['run'] = re.sub(LEDGER, 'ux2-out/results.md', s['run'], count=1)

    def conditional(j):
        for s in j[subject]['steps']:
            if GATE in (s.get('run') or ''):
                s['if'] = 'success()'

    def newjob(j):
        j['newrow'] = {'runs-on': 'ubuntu-latest', 'steps': [
            {'name': 'Run new_rows on the pinned APK', 'run': 'bash tools/qa/new_rows.sh apk/app-debug.apk newrow-out'},
            {'name': 'Summary', 'run': 'cat newrow-out/results.md'},
        ]}

    bad += run('a gate step deleted', drop, True)
    bad += run('a gate pointed at another job\'s ledger', retarget, True)
    bad += run('a gate without if: always()', conditional, True)
    bad += run('a new job with a ledger and no gate', newjob, True)
    if bad:
        print('row_gate_wiring_check self-test: %d case(s) did not behave' % bad)
        return 3
    print('row_gate_wiring_check self-test: 7 cases, and the four ways a gate goes missing each went red')
    return 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    paths = [a for a in argv[1:] if not a.startswith('-')]
    subjects = [(p, None) for p in paths] if paths else [(os.path.join(WFDIR, f), only) for f, only in SUBJECTS]
    rc = 0
    for p, only in subjects:
        doc, err = _load(p)
        if err:
            print(err)
            return 2
        bad = defects(doc, only)
        for b in bad:
            print(b)
        print('%s: %d job(s) judged, %d gate step(s), %d defect(s)' % (
            p, len(only) if only else len(doc['jobs']), sum(len(gates(j)) for j in doc['jobs'].values()), len(bad)))
        rc = 1 if bad else rc
    return rc


if __name__ == '__main__':
    sys.exit(main(sys.argv))
