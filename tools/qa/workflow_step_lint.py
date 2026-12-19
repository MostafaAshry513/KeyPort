#!/usr/bin/env python3
"""Every workflow step must do something: a step with neither `run` nor `uses` makes the whole file invalid.

WHY. On 2026-12-20 every run of qa-control-builds.yml came back with ZERO jobs - not a red step, not a failed leg,
nothing at all - on four branches and going back at least half an hour. GitHub does not report that as a step failure
and it does not put the reason in a log a script can read: it records a run whose name is the file's own path, with no
check runs, no annotations and no log archive, so every reader that asks "did it pass?" gets "failure" and every reader
that asks "what failed?" gets nothing.

The cause was one duplicated step block at the end of `prepare`:

    - name: git-command row predicate self-test
      run: bash tools/qa/gitcmd_selftest.sh
    ...
    - name: git-command row predicate self-test        <-- no run, no uses

A step with neither key is invalid at the workflow-file level, so GitHub discards the entire file rather than the one
step. A landing that duplicated a block while resolving a merge produced it, and nothing in this repository could see
it: wf_lint reads the scripts a workflow names, not the workflow's own structure.

WHAT IT CHECKS, and nothing else:
  - every entry of every job's `steps:` list has `run:` or `uses:` (a step may also carry `with:`, `env:`, `if:`,
    `name:`, `id:` - none of those make it do anything);
  - no two steps in the same job carry the same `name:` - the duplicate is what produced the run-less copy, and a
    reader who sees two identical names cannot tell which one ran;
  - a job's `steps:` is a list, not a mapping, because a mapping parses fine and runs nothing.

WHAT IT DOES NOT DO. It does not run the workflow, judge its expressions, or say whether a step can fail. A workflow
that passes here can still be red for every real reason; it can no longer be red because it does not exist.

Usage:
  workflow_step_lint.py [--workflows DIR] [--self-test]
"""
import argparse
import os
import sys

try:
    import yaml
except ImportError:  # pragma: no cover - the gate host has PyYAML; this says so rather than passing
    print('workflow_step_lint: PyYAML is not importable, so no workflow could be read')
    print('workflow_step_lint: an absent reader is not a pass')
    sys.exit(2)

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
DEFAULT_DIR = os.path.join(ROOT, '.github', 'workflows')


def check_doc(doc, name):
    """Return the defects in one parsed workflow document."""
    problems = []
    jobs = (doc or {}).get('jobs')
    if not isinstance(jobs, dict):
        problems.append('%s: no jobs mapping, so nothing in this file can run' % name)
        return problems
    for job_name, job in jobs.items():
        if not isinstance(job, dict):
            problems.append('%s: job %s is not a mapping' % (name, job_name))
            continue
        steps = job.get('steps')
        if steps is None:
            # A job may be a reusable-workflow call (`uses:`) instead of a list of steps.
            if 'uses' in job:
                continue
            problems.append('%s: job %s has no steps' % (name, job_name))
            continue
        if not isinstance(steps, list):
            problems.append('%s: job %s steps is a %s, not a list' % (name, job_name, type(steps).__name__))
            continue
        seen = {}
        for i, step in enumerate(steps):
            if not isinstance(step, dict):
                problems.append('%s: job %s step %d is not a mapping' % (name, job_name, i))
                continue
            label = step.get('name') or step.get('uses') or step.get('run') or 'step %d' % i
            if 'run' not in step and 'uses' not in step:
                problems.append('%s: job %s step %d (%s) has neither run nor uses, which makes the whole file '
                                'invalid and the run has no jobs at all' % (name, job_name, i, label))
            if 'name' in step:
                if step['name'] in seen:
                    problems.append('%s: job %s has two steps named %r (indices %d and %d)'
                                    % (name, job_name, step['name'], seen[step['name']], i))
                else:
                    seen[step['name']] = i
    return problems


def check_file(path):
    name = os.path.basename(path)
    try:
        with open(path, encoding='utf-8') as fh:
            doc = yaml.safe_load(fh)
    except Exception as exc:  # a file that does not parse is the same class of defect
        return ['%s: does not parse: %s' % (name, exc)]
    return check_doc(doc, name)


def run(directory=DEFAULT_DIR, out=sys.stdout):
    if not os.path.isdir(directory):
        print('workflow_step_lint: no workflow directory at %s' % directory, file=out)
        return 2
    files = sorted(f for f in os.listdir(directory) if f.endswith(('.yml', '.yaml')))
    problems = []
    for f in files:
        problems.extend(check_file(os.path.join(directory, f)))
    for p in problems:
        print('workflow_step_lint: ' + p, file=out)
    print('workflow_step_lint: %d file(s), %d defect(s)' % (len(files), len(problems)), file=out)
    return 1 if problems else 0


CASES = [
    # name, document, want_defects
    ('a step with run is fine',
     {'jobs': {'a': {'steps': [{'name': 'x', 'run': 'echo hi'}]}}}, 0),
    ('a step with uses is fine',
     {'jobs': {'a': {'steps': [{'uses': 'actions/checkout@v4'}]}}}, 0),
    ('a step with neither is the defect this exists for',
     {'jobs': {'a': {'steps': [{'name': 'x', 'run': 'echo hi'}, {'name': 'y'}]}}}, 1),
    ('a duplicated step name is a defect even when both run',
     {'jobs': {'a': {'steps': [{'name': 'x', 'run': 'a'}, {'name': 'x', 'run': 'b'}]}}}, 1),
    ('steps as a mapping is a defect',
     {'jobs': {'a': {'steps': {'name': 'x', 'run': 'echo'}}}}, 1),
    ('a reusable-workflow job needs no steps',
     {'jobs': {'a': {'uses': 'o/r/.github/workflows/x.yml@v1'}}}, 0),
]


def self_test(out=sys.stdout):
    wrong = 0
    for name, doc, want in CASES:
        got = len(check_doc(doc, 'f.yml'))
        ok = (got == want)
        if not ok:
            wrong += 1
        print('  %-58s %s (expected %d defect(s), got %d)'
              % (name, 'ok' if ok else 'WRONG', want, got), file=out)
    print('workflow_step_lint self-test: %d case(s), %d wrong' % (len(CASES), wrong), file=out)
    return 1 if wrong else 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--workflows', default=DEFAULT_DIR)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return run(a.workflows)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
