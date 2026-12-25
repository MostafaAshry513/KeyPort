#!/usr/bin/env python3
"""THE PASS THAT RUNS ON A TREE, AND KNOWS WHAT IT IS NOT RUNNING.

WHY THIS EXISTS. On 2026-12-25 a composed tree was reported green on every reader that had been run against it, and it was
red on single_line_count - a reader nobody had thought to include. The list was a sequence someone maintained by hand, so a
reader could be missing from it and nothing said so. A pass whose membership is whatever someone remembered is the same
defect as a check that only runs where someone remembers to run it.

WHAT IT DOES. RUN carries the readers this pass runs, by name and command, each printing its own last line. Every other
checker on disk must be accounted for by a RULE, not by silence: a checker is device-bound if its own text invokes adb or
names an APK, mutation-lane if it is a subject the mutation harness drives, or workflow-only if a workflow file names it.
The three rules are measured against the tree on every run.

WHAT IT REFUSES. A checker on disk that no rule accounts for, and a RUN entry whose file is gone, are both findings. That is
the two-way disagreement: the list may not name a file that is not there, and the tree may not carry a checker the pass
cannot explain.

USAGE
  python3 tools/qa/composed_pass.py            # run the readers, then the accounting
  python3 tools/qa/composed_pass.py --account  # the accounting only, no readers
  python3 tools/qa/composed_pass.py --list     # what runs, what each rule accounts for, and what is unaccounted
"""
import glob
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

# THE READERS. Named with the command that runs them, so the list is the whole statement of what a green pass means.
RUN = [
    ('row_cells_check',          ['python3', 'tools/qa/row_cells_check.py']),
    ('row_cells_selftest',       ['bash',    'tools/qa/row_cells_selftest.sh']),
    ('lib_closure_check',        ['python3', 'tools/qa/lib_closure_check.py']),
    ('verdict_reading_guard',    ['python3', 'tools/qa/verdict_reading_guard_check.py']),
    ('unassigned_reads_check',   ['python3', 'tools/qa/unassigned_reads_check.py']),
    ('emitter_shadow_check',     ['python3', 'tools/qa/emitter_shadow_check.py']),
    ('reader_lint',              ['python3', 'tools/qa/reader_lint.py']),
    ('fixture_lint',             ['python3', 'tools/qa/fixture_lint.py']),
    ('helper_defs_check',        ['python3', 'tools/qa/helper_defs_check.py',
                                  '--scripts', 'tools/qa', '--baseline', 'tools/qa/helper_defs_baseline.txt']),
    ('single_line_count',        ['python3', 'tools/qa/single_line_count_check.py']),
    ('derived_tables',           ['bash',    'tools/qa/derived_tables.sh', '--check']),
    ('row_gate_wiring_check',    ['python3', 'tools/qa/row_gate_wiring_check.py']),
]

CHECKER = re.compile(r'(_check\.py|_lint\.py|_check\.sh|_selftest\.sh)$')
DEVICE = re.compile(r'\b(adb|APK)\b')
MUTATION = re.compile(r'mutation_harness|helper_targets\.py')
# THE HOST RUNNER IS A RUN SURFACE TOO. tools/qa/host_all.py drives the host-side set, so a checker it names is run on a
# tree by that runner even though this pass does not run it itself. Measured against host_all.py's own text, not a list.
HOST_ALL = 'host_all.py' 


def checkers_on_disk():
    return sorted(os.path.basename(p) for p in glob.glob(os.path.join(HERE, '*'))
                  if CHECKER.search(p) and os.path.isfile(p))


def device_bound(path):
    try:
        return bool(DEVICE.search(open(path, encoding='utf-8', errors='ignore').read()))
    except OSError:
        return False


def mutation_lane(path):
    try:
        return bool(MUTATION.search(open(path, encoding='utf-8', errors='ignore').read()))
    except OSError:
        return False


def host_all_named(name):
    try:
        return name in open(os.path.join(HERE, HOST_ALL), encoding='utf-8', errors='ignore').read()
    except OSError:
        return False


def named_by_a_subject_list(name):
    """A checker named in another checker's targets or judging list is a subject of that checker, not a loose file."""
    for f in ('helper_targets.py', 'helper_targets_baseline.txt', 'judging_baseline.txt'):
        try:
            if name in open(os.path.join(HERE, f), encoding='utf-8', errors='ignore').read():
                return True
        except OSError:
            pass
    return False


def workflow_named(name):
    for wf in glob.glob(os.path.join(ROOT, '.github', 'workflows', '*.yml')):
        try:
            if name in open(wf, encoding='utf-8', errors='ignore').read():
                return True
        except OSError:
            pass
    return False


def accounting():
    running = {os.path.basename(argv[argv.index('--scripts') - 1]) if False else argv[-1] for _, argv in RUN}
    running = {os.path.basename(a) for _, argv in RUN for a in argv if a.endswith('.py') or a.endswith('.sh')}
    findings = []
    by_rule = {'run': [], 'host_all': [], 'device': [], 'mutation': [], 'subject_list': [], 'workflow': [],
               'unaccounted': []}
    for name in checkers_on_disk():
        if name in running:
            by_rule['run'].append(name); continue
        p = os.path.join(HERE, name)
        if host_all_named(name):
            by_rule['host_all'].append(name)
        elif device_bound(p):
            by_rule['device'].append(name)
        elif mutation_lane(p):
            by_rule['mutation'].append(name)
        elif named_by_a_subject_list(name):
            by_rule['subject_list'].append(name)
        elif workflow_named(name):
            by_rule['workflow'].append(name)
        else:
            by_rule['unaccounted'].append(name)
    for name, _ in RUN:
        pass
    for name in sorted(running):
        if not os.path.exists(os.path.join(HERE, name)):
            findings.append('%s is in RUN and is not on disk' % name)
    for name in by_rule['unaccounted']:
        findings.append('%s is on disk and no rule accounts for it: not run here, not device-bound by its own text, not a '
                        'mutation subject, not named by a workflow' % name)
    return by_rule, findings


def main():
    args = sys.argv[1:]
    by_rule, findings = accounting()
    if '--list' in args:
        for rule in ('run', 'host_all', 'device', 'mutation', 'subject_list', 'workflow', 'unaccounted'):
            print('%-12s %d: %s' % (rule, len(by_rule[rule]), ' '.join(by_rule[rule])))
        return 1 if findings else 0
    reds = []
    if '--account' not in args:
        for name, argv in RUN:
            try:
                r = subprocess.run(argv, cwd=ROOT, capture_output=True, text=True, timeout=300)
                last = (r.stdout.strip().split('\n') or [''])[-1] or (r.stderr.strip().split('\n') or [''])[-1]
                print('%-26s %s %s' % (name, 'ok ' if r.returncode == 0 else 'RED', last[:150]))
                if r.returncode != 0:
                    reds.append(name)
            except (OSError, subprocess.TimeoutExpired) as e:
                print('%-26s RED %s' % (name, e)); reds.append(name)
    print('composed pass: %d reader(s) run, %d red; accounting %d run / %d host_all / %d device / %d mutation / '
          '%d subject-list / %d workflow / %d unaccounted'
          % (len(RUN), len(reds), len(by_rule['run']), len(by_rule['host_all']), len(by_rule['device']),
             len(by_rule['mutation']), len(by_rule['subject_list']), len(by_rule['workflow']),
             len(by_rule['unaccounted'])))
    for f in findings:
        print('composed pass: ' + f)
    return 1 if (reds or findings) else 0


if __name__ == '__main__':
    sys.exit(main())
