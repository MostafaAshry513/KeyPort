#!/usr/bin/env python3
"""How long each JOB of each run took, written where the run's records already live.

WHY THIS EXISTS. Nothing in the tree recorded how long a run took. The ledger's ts is the collection time - all 100 rows
of one qa-emulator run carry the same ts - and the workflow carries no timing note, so the question "can this job carry one
more script inside 45 minutes?" could not be answered from the repository at all. The budget is PER JOB, not per workflow,
so a workflow-level duration would not answer it either.

WHAT IT READS. GitHub's own record: the run list for the window the collector already uses, then each run's jobs, whose
started_at and completed_at are the runner's answer rather than an estimate. Nothing is timed here and nothing is guessed:
a job with no completed_at (still running, or cancelled before it finished) gets seconds null, and so does a job with no
started_at, rather than 0 - a zero would read as "instant" and a missing number is the truth.

WHERE IT WRITES. The same file family as the ledger, one JSON line per job, deduped on (run, job) so a second collection
writes nothing twice. It is written beside ledger.jsonl on the qa-ledger branch, which is the record a budget question
already looks at.

USAGE
  python3 tools/qa/run_timings.py --repo O/N [--days 2] [--out PATH] [--dry-run]
  python3 tools/qa/run_timings.py --self-test
"""
import argparse
import datetime
import json
import os
import subprocess
import sys

def _gh(args):
    return subprocess.run(['gh'] + args, capture_output=True, text=True)


def _gh_json(args):
    p = _gh(args)
    if p.returncode != 0:
        raise RuntimeError('gh %s failed: %s' % (' '.join(args), (p.stderr or '').strip()[:300]))
    out = (p.stdout or '').strip()
    if not out:
        return []
    # gh --jq prints one JSON object per line when the jq filter emits a stream
    rows = []
    for line in out.splitlines():
        line = line.strip()
        if line:
            rows.append(json.loads(line))
    return rows


def list_runs(repo, since):
    """Completed runs created on or after `since`, newest first."""
    runs = _gh_json(['api', '--paginate',
                     'repos/%s/actions/runs?per_page=100&created=>=%s' % (repo, since),
                     '--jq', '.workflow_runs[] | {id, name, head_sha, created_at, updated_at, status, conclusion}'])
    return [r for r in runs if r.get('status') == 'completed']


def list_jobs(repo, run_id):
    return _gh_json(['api', '--paginate', 'repos/%s/actions/runs/%s/jobs' % (repo, run_id),
                     '--jq', '.jobs[] | {name, started_at, completed_at, status, conclusion}'])


def seconds_between(started, completed):
    """Whole seconds between two GitHub timestamps, or None when either is missing.

    None rather than 0 for a missing timestamp: a job that never completed has no duration, and a 0 here would be read as
    a job that took no time.
    """
    if not started or not completed:
        return None
    def parse(s):
        s = s.strip().replace('Z', '+00:00')
        return datetime.datetime.fromisoformat(s)
    try:
        delta = parse(completed) - parse(started)
    except ValueError:
        return None
    return int(delta.total_seconds())


def record(run, job):
    started = job.get('started_at') or ''
    completed = job.get('completed_at') or ''
    return {
        'run': str(run['id']),
        'workflow': run.get('name') or '',
        'sha': run.get('head_sha') or '',
        'job': job.get('name') or '',
        'started': started,
        'completed': completed,
        'seconds': seconds_between(started, completed),
        'status': job.get('status') or '',
        'conclusion': job.get('conclusion') or '',
    }


def collect(repo, days, out, dry_run=False, log=print):
    since = (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)).strftime('%Y-%m-%dT%H:%M:%SZ')
    seen = set()
    if os.path.exists(out):
        for line in open(out, encoding='utf-8', errors='ignore'):
            line = line.strip()
            if not line:
                continue
            try:
                rec = json.loads(line)
            except ValueError:
                continue
            seen.add((str(rec.get('run')), str(rec.get('job'))))
    new = []
    for run in list_runs(repo, since):
        for job in list_jobs(repo, run['id']):
            rec = record(run, job)
            key = (rec['run'], rec['job'])
            if key in seen:
                continue
            seen.add(key)
            new.append(rec)
    if new and not dry_run:
        os.makedirs(os.path.dirname(os.path.abspath(out)) or '.', exist_ok=True)
        with open(out, 'a', encoding='utf-8') as fh:
            for rec in new:
                fh.write(json.dumps(rec, sort_keys=True) + '\n')
    log('run timings: %d job(s) recorded, %d already present' % (len(new), len(seen) - len(new)))
    return new


def self_test():
    cases = []
    def case(name, want, got):
        cases.append((name, want, got))

    # THE ARITHMETIC, INCLUDING THE TWO SHAPES THAT MUST NOT BE 0. A job that never completed has no duration, and a
    # job with no start has no duration either; both are None, and a 0 would read as a job that took no time.
    case('a minute of wall clock', 60, seconds_between('2026-12-29T10:00:00Z', '2026-12-29T10:01:00Z'))
    case('no completion is not zero', None, seconds_between('2026-12-29T10:00:00Z', ''))
    case('no start is not zero', None, seconds_between('', '2026-12-29T10:01:00Z'))
    case('a cancelled job keeps what it ran', 90,
         seconds_between('2026-12-29T10:00:00Z', '2026-12-29T10:01:30Z'))

    # THE RECORD CARRIES THE JOB, THE RUN AND THE WORKFLOW, so a budget question can be asked per job and answered from
    # the file: which job, in which workflow, on which tree, and how long.
    rec = record({'id': 7, 'name': 'KeyPort QA rows', 'head_sha': 'abc'},
                 {'name': 'r06', 'started_at': '2026-12-29T10:00:00Z',
                  'completed_at': '2026-12-29T10:02:00Z', 'status': 'completed', 'conclusion': 'success'})
    case('the record names its job', 'r06', rec['job'])
    case('the record names its workflow', 'KeyPort QA rows', rec['workflow'])
    case('the record carries the seconds', 120, rec['seconds'])

    # THE COLLECTION DEDUPES ON (run, job) and writes one line per job, so a second pass over the same window adds nothing.
    import tempfile
    d = tempfile.mkdtemp(prefix='run-timings-selftest-')
    out = os.path.join(d, 'run-timings.jsonl')
    saved = (globals()['list_runs'], globals()['list_jobs'])
    def fake_runs(repo, since):
        return [{'id': 1, 'name': 'W', 'head_sha': 'a'},
                {'id': 2, 'name': 'W', 'head_sha': 'b'}]
    def fake_jobs(repo, run_id):
        if int(run_id) == 1:
            return [{'name': 'a', 'started_at': '2026-12-29T10:00:00Z', 'completed_at': '2026-12-29T10:00:30Z'},
                    {'name': 'b', 'started_at': '2026-12-29T10:00:00Z', 'completed_at': ''}]
        return [{'name': 'a', 'started_at': '2026-12-29T11:00:00Z', 'completed_at': '2026-12-29T11:01:00Z'}]
    try:
        globals()['list_runs'], globals()['list_jobs'] = fake_runs, fake_jobs
        first = collect('O/N', 2, out, log=lambda *_: None)
        lines = [json.loads(l) for l in open(out) if l.strip()]
        second = collect('O/N', 2, out, log=lambda *_: None)
    finally:
        globals()['list_runs'], globals()['list_jobs'] = saved
    case('one line per job, including the unfinished one', 3, len(first))
    case('the file holds what was collected', 3, len(lines))
    case('a second pass adds nothing', 0, len(second))
    case('the unfinished job is null, not zero', None,
         [l for l in lines if l['job'] == 'b' and l['run'] == '1'][0]['seconds'])

    bad = [(n, w, g) for n, w, g in cases if w != g]
    for n, w, g in bad:
        print('  FAIL %s (want %r, got %r)' % (n, w, g))
    print('run_timings self-test: %d case(s), %d wrong' % (len(cases), len(bad)))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--repo')
    ap.add_argument('--days', type=int, default=2)
    ap.add_argument('--out', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'run-timings.jsonl'))
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.repo:
        ap.error('--repo is required unless --self-test is given')
    collect(a.repo, a.days, a.out, dry_run=a.dry_run)
    return 0


if __name__ == '__main__':
    sys.exit(main())
