#!/usr/bin/env python3
"""A job that runs device rows must say which build it measured.

WHY THIS EXISTS
    lib/provenance.inc.sh writes one line at the top of a ledger - "Tested build: product <sha>, build run <id>, harness
    <sha>, run <id>" - and prints "unknown" with the name of the missing variable when the job did not pass one. That makes
    the gap visible in the ledger, and visible is not the same as refused: on 2026-12-24 a row run produced a PASS whose own
    provenance line read "product unknown, build run unknown ... QA_PRODUCT_SHA is not in this job's environment", and the
    sha was only known because a person read the artifact's run afterwards. A row that cannot name the build it measured
    cannot support a verdict about the product.

    provenance_gap_check.py already reads the SCRIPT side - does the row script source the helper at all. This reads the
    other side, which that check cannot see: does the job that runs the script pass the values the helper prints.

WHAT IT REFUSES, AND HOW IT TELLS A DEVICE JOB FROM A STATIC ONE
    A job whose steps mention `adb ` or an emulator action runs rows on a device, and it must set QA_PRODUCT_SHA in its own
    env or in the env of one of its steps. The test is the emulator and the device, not the word "rows": a static job that
    reads a ledger mentions row_gate.py and runs no device, and naming it here would red the tree for a job that has no apk
    to name. That distinction is the whole reason this check can gate.

WHAT IT DOES NOT DO
    It does not check that the sha is the RIGHT one - that is build_guard.py's job, once, before an emulator is spent. It
    does not require QA_PRODUCT_SHA_SOURCE, because eleven workflows predate it and a check that reds on all of them is a
    check people switch off; the source is added where this landed and the rule can tighten once the tree carries it.

USAGE
    tools/qa/provenance_job_check.py [--workflows .github/workflows] [--self-test]
"""
import argparse
import glob
import os
import sys

DEVICE = ('adb ', 'android-emulator-runner')


def load(path):
    try:
        import yaml
    except ImportError:
        return None
    with open(path, encoding='utf-8', errors='replace') as f:
        return yaml.safe_load(f) or {}


def job_runs_device(job):
    # COMMENTS ARE NOT COMMANDS. qa-multi's prep names adb in a comment about a group and runs no device; a check that reads
    # comments called it a device job, which is how a real gate gets switched off.
    lines = []
    for step in job.get('steps') or []:
        for line in (str(step.get('run') or '') + '\n' + str(step.get('uses') or '')).split('\n'):
            if line.strip().startswith('#'):
                continue
            lines.append(line)
    blob = '\n'.join(lines)
    return any(d in blob for d in DEVICE)


def job_passes_sha(job):
    """True when the job names QA_PRODUCT_SHA anywhere it can be set.

    THERE ARE THREE WAYS AND THEY ALL CONTAIN THE NAME: a job or step `env:` mapping, a `core.exportVariable('QA_PRODUCT_SHA',
    ...)` in a github-script step - the idiom every row job in qa-rows.yml uses, because a job-level env cannot read a step's
    outputs - and an `echo QA_PRODUCT_SHA=... >> $GITHUB_ENV`. Looking only at `env:` mappings named thirty-three jobs that
    already do it, which is the false-positive shape that makes a check useless.
    """
    if 'QA_PRODUCT_SHA' in (job.get('env') or {}):
        return True
    # A COUNT, NOT `any`, SO THE HARNESS CAN BREAK IT: mutation_harness flips a comparison, and `any` is not one it can
    # invert, so the helper would be carried as unbreakable debt and nobody could tell whether it measures anything.
    # `sum(...) > 0` is the same predicate in a form that inverts, and the self-test's "a device job that passes nothing"
    # fixture catches the inverted version by reporting it as passing.
    return sum(1 for step in job.get('steps') or []
               if 'QA_PRODUCT_SHA' in (str(step.get('env') or {}) + str(step.get('run') or '') + str(step.get('with') or ''))) > 0


def findings(workflows_dir):
    out = []
    for path in sorted(glob.glob(os.path.join(workflows_dir, '*.yml'))):
        doc = load(path)
        if doc is None:
            continue
        for name, job in (doc.get('jobs') or {}).items():
            if not isinstance(job, dict):
                continue
            if job_runs_device(job) and not job_passes_sha(job):
                out.append((os.path.basename(path), name))
    return out


def self_test():
    import shutil
    import tempfile
    cases = [
        ('a device job that passes the sha', """
jobs:
  rows:
    steps:
      - run: adb install app.apk
        env:
          QA_PRODUCT_SHA: ${{ inputs.product_sha }}
""", 0),
        ('a device job that passes nothing', """
jobs:
  rows:
    steps:
      - run: adb install app.apk
""", 1),
        ('a static job that reads a ledger is not a device job', """
jobs:
  gate:
    steps:
      - run: python3 tools/qa/row_gate.py results.md
""", 0),
        ('an emulator action counts as a device job', """
jobs:
  rows:
    steps:
      - uses: reactivecircus/android-emulator-runner@v2
""", 1),
        ('the sha on the job is enough', """
jobs:
  rows:
    env:
      QA_PRODUCT_SHA: ${{ needs.build-guard.outputs.build_sha }}
    steps:
      - run: adb shell true
""", 0),
    ]
    fails = 0
    for name, body, want in cases:
        d = tempfile.mkdtemp()
        try:
            open(os.path.join(d, 'w.yml'), 'w').write(body)
            got = len(findings(d))
            if got != want:
                print('self-test %s: expected %d finding(s), got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    if fails:
        print('provenance job self-test: %d of %d case(s) wrong' % (fails, len(cases)))
        return 1
    print('provenance job self-test: %d of %d cases as expected' % (len(cases), len(cases)))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--workflows', default=os.path.join('.github', 'workflows'))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    hits = findings(a.workflows)
    for wf, job in hits:
        print('%s: job %r runs rows on a device and passes no QA_PRODUCT_SHA, so its ledger cannot name the build it measured'
              % (wf, job))
    print('provenance job check: %d device job(s), %d without a product sha' % (
        sum(1 for p in glob.glob(os.path.join(a.workflows, '*.yml'))
            for j in ((load(p) or {}).get('jobs') or {}).values()
            if isinstance(j, dict) and job_runs_device(j)), len(hits)))
    return 1 if hits else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
