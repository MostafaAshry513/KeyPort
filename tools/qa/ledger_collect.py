#!/usr/bin/env python3
"""One JSON line per row per run, appended to a ledger and never rewritten.

WHY THIS EXISTS
    A row that passed on a device can become a MANUAL row and nothing says so: resm overwrites the
    previous verdict inside results.md, and the report is per-run, so the demotion leaves no trace
    anywhere a person would look. SP10, FOLD-SCROLL, GIT-SCROLL and RT-MC were in exactly that state.

    The same defect one level up is the reason this file exists in this shape: wf_lint.py, the check
    that refuses a tools/qa script nothing invokes, was itself invoked by no workflow, so every
    self-test landed that night was a test nobody ran. Both are fixed the same way - make the absence
    visible - and this ledger is the part of it that makes a verdict a transition instead of a
    snapshot. tools/qa/qa-host.yml is the other part.

WHAT IT RECORDS
    Every verdict, not only PASS. A row that is MANUAL tonight and PASSed three nights ago appears as
    two records in order, which is what lets tools/qa/manual_guard.py see the demotion.

    The required tie is run + workflow + job + sha. apk_sha256 is optional on purpose: results.md does
    not carry the APK hash, and a column of nulls looks like a tie to a build without being one.

    source says where the record came from: "artifact" when it was derived from that run's own
    results.md, "seed:PROGRESS.md" when a person entered it. A seeded record still counts as evidence;
    the difference is what a reader needs to weigh it.

USAGE
    ledger_collect.py --repo OWNER/NAME --ledger FILE [--days 2] [--work-dir DIR] [--dry-run]
    ledger_collect.py --self-test

    --workflows names the workflows that emit row tables. A repository has hundreds of completed runs a
    day and almost all of them are builds or dispatches with no rows, so the default list is the ones
    that do, and a workflow that is not on it is counted and printed rather than silently ignored: a new
    rows workflow shows up as "not on the list" the first night it runs, which is how it gets added.

    Exit 0 clean, 1 when the API could not be read, 2 on a self-test failure.
"""
import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys

# PRECONDITION is its own state, and deliberately not SKIP: SKIP means the row did not apply to this
# build, PRECONDITION means the row ran and its setup did not hold, so it says nothing about the
# feature either way. A row that assumes its precondition is worse than one that names it.
VERDICTS = ('PASS', 'FAIL', 'MANUAL', 'NO-SIGNAL', 'NO-CONTROL', 'SKIP', 'PRECONDITION', 'INFO')
# Only files that carry row tables. aggregate.md is a per-job summary whose first cell is a job name,
# so parsing it would put job names in a ledger of rows.
ROW_FILE = re.compile(r'(^|/)(results\.md|results-[^/]+\.md|apk-check\.txt|[a-z0-9_-]+-check\.txt)$')
NOT_ROW_FILE = re.compile(r'(^|/)(aggregate\.md|README[^/]*|.*\.json)$')
HEADER_WORDS = ('row', 'step', 'job', 'feature', 'id', 'check')
TESTED_BUILD = re.compile(r'Tested build: run (\d+)')

# The workflows whose artifacts carry row tables. Extend it when a new rows workflow lands; the count of
# skipped runs per workflow is printed at the end so an omission is visible instead of silent.
ROW_WORKFLOWS = (
    'Build debug APK',
    'KeyPort split QA',
    'KeyPort full gate',
    'KeyPort QA gate',
    'KeyPort multi-script QA',
    'KeyPort pairwise matrix QA',
    'KeyPort touch and IME gate',
    'KeyPort fold QA',
    'KeyPort landscape QA',
    'KeyPort control builds',
    'KeyPort R15a QA',
    'KeyPort R16a performance QA',
    'KeyPort release checks (ABI, fresh install, upgrade, ARMv7 packaging)',
    'KeyPort two-emulator guest check',
    'KeyPort Maestro human-flow QA',
    'KeyPort rows (producers for scripts nothing ran)',
    'QA emulator regression',
)


def parse_rows(text):
    """[(row, verdict, cls, evidence)] from markdown tables.

    The verdict is the first cell whose whole value is a verdict, so a three-column apk-check row
    `| AB1 | PASS | evidence |` and a four-column results row `| R1 | feature | PASS | evidence |`
    both parse without a column count being assumed. A line with no verdict cell is not a row.

    Two rows that share an id are two rows: this returns a list and never folds them together, because
    f19_pair.inc.sh writes its two directions under one id and a FAIL written before a PASS is exactly
    the pair a reader must not lose.

    evidence is the cell that follows the verdict cell, verbatim, so a caller that has to print why a row
    said what it said reads it from the reader rather than from a string the row happens to contain.

    cls is '' , 'PRECONDITION' or 'NO-SIGNAL'. It is carried beside the verdict rather than derived from it
    so the class survives the verdict. resn() writes its rows MANUAL with 'NO-SIGNAL: <why> (app alive at row
    end: yes)' at the front of the evidence cell - f19_pair_rows.sh:52 and restore_enc_rows.sh:81 - and those
    rows measured nothing. The written status stays MANUAL so a named expectation on it still reads what the
    row says; the class is what says the row is a NO-SIGNAL. The inline counter this repository used before
    counted them with grep 'NO-SIGNAL:', and without the class the NO-SIGNAL count and the red-leg refusal
    are blind on exactly the rows they exist for.
    """
    out = []
    for line in text.splitlines():
        s = line.strip()
        if not s.startswith('|'):
            continue
        cells = [c.strip() for c in s.strip('|').split('|')]
        if len(cells) < 3:
            continue
        verdict = None
        vi = 0
        for i, c in enumerate(cells[1:], 1):
            if c in VERDICTS:
                verdict = c
                vi = i
                break
        if verdict is None:
            # A row may carry its reason in the same cell - 'NO-SIGNAL: fixture never opened' is the shape
            # resn() writes, and the inline counter this repository used before counted it with grep
            # 'NO-SIGNAL:'. Exact matches are tried across every cell first, so a feature cell that starts
            # with a verdict word cannot take the verdict away from the cell that holds it.
            for i, c in enumerate(cells[1:], 1):
                head, sep, _rest = c.partition(':')
                if sep and head.strip() in VERDICTS:
                    verdict = head.strip()
                    vi = i
                    break
        if verdict is None:
            continue
        row = cells[0]
        if not row or row.lower() in HEADER_WORDS:
            continue
        if set(row) <= set('-: '):
            continue
        evidence = cells[vi + 1] if vi + 1 < len(cells) else ''
        if any(c.upper() == 'PRECONDITION' or c.upper().startswith('PRECONDITION:') for c in cells[1:]):
            cls = 'PRECONDITION'
        elif verdict == 'NO-SIGNAL' or any(c.upper().startswith('NO-SIGNAL:') for c in cells[1:]):
            cls = 'NO-SIGNAL'
        else:
            cls = ''
        out.append((row, verdict, cls, evidence))
    return out


def _gh(args, check=True):
    p = subprocess.run(['gh'] + args, capture_output=True, text=True)
    if check and p.returncode != 0:
        raise RuntimeError('gh %s failed: %s' % (' '.join(args), p.stderr.strip()[:400]))
    return p


def _ndjson(text):
    for line in text.splitlines():
        line = line.strip()
        if line:
            yield json.loads(line)


def list_runs(repo, since):
    """Completed runs created on or after `since`, newest first."""
    p = _gh(['api', '--paginate',
             'repos/%s/actions/runs?per_page=100&created=>=%s' % (repo, since),
             '--jq', '.workflow_runs[] | {id, name, head_sha, created_at, updated_at, status, conclusion}'])
    runs = [r for r in _ndjson(p.stdout)]
    return [r for r in runs if r.get('status') == 'completed']


def list_artifacts(repo, run_id):
    p = _gh(['api', 'repos/%s/actions/runs/%s/artifacts' % (repo, run_id),
             '--jq', '.artifacts[] | {name, expired}'])
    return [a for a in _ndjson(p.stdout) if not a.get('expired')]


def download(repo, run_id, name, dest):
    p = _gh(['run', 'download', str(run_id), '-R', repo, '-n', name, '-D', dest], check=False)
    return p.returncode == 0


def head_sha(repo, run_id, cache):
    if run_id not in cache:
        p = _gh(['api', 'repos/%s/actions/runs/%s' % (repo, run_id), '--jq', '.head_sha'], check=False)
        cache[run_id] = p.stdout.strip() if p.returncode == 0 else ''
    return cache[run_id]


def existing_keys(path):
    keys = set()
    if not os.path.exists(path):
        return keys
    for line in open(path, encoding='utf-8'):
        line = line.strip()
        if not line:
            continue
        try:
            rec = json.loads(line)
        except ValueError:
            continue
        keys.add((str(rec.get('run', '')), str(rec.get('job', '')), str(rec.get('row', '')),
                  str(rec.get('verdict', ''))))
    return keys


def collect(repo, ledger, days, workdir, dry_run, log, workflows=ROW_WORKFLOWS):
    since = (datetime.datetime.now(datetime.timezone.utc)
             - datetime.timedelta(days=days)).strftime('%Y-%m-%dT%H:%M:%SZ')
    runs = list_runs(repo, since)
    log('runs completed since %s: %d' % (since, len(runs)))
    skipped = {}
    kept = []
    for run in runs:
        if workflows and (run.get('name') or '') not in workflows:
            skipped[run.get('name') or '(unnamed)'] = skipped.get(run.get('name') or '(unnamed)', 0) + 1
            continue
        kept.append(run)
    runs = kept
    log('runs on the rows-workflow list: %d' % len(runs))
    keys = existing_keys(ledger)
    shas = {}
    new = []
    parsed_files = 0
    for run in runs:
        arts = list_artifacts(repo, run['id'])
        if not arts:
            continue
        for art in arts:
            dest = os.path.join(workdir, str(run['id']), art['name'])
            if not download(repo, run['id'], art['name'], dest):
                log('run %s artifact %s: download failed' % (run['id'], art['name']))
                continue
            for root, _dirs, files in os.walk(dest):
                for fn in sorted(files):
                    path = os.path.join(root, fn)
                    if NOT_ROW_FILE.search(path) or not ROW_FILE.search(path):
                        continue
                    text = open(path, encoding='utf-8', errors='replace').read()
                    rows = parse_rows(text)
                    if not rows:
                        continue
                    parsed_files += 1
                    m = TESTED_BUILD.search(text)
                    build_run = m.group(1) if m else ''
                    # The sha that matters is the tree the rows were measured on. A QA run measures an
                    # APK built by another run, so when results.md names that run, its head_sha is the
                    # tree; the QA run's own head_sha is recorded beside it rather than instead of it.
                    sha = head_sha(repo, build_run, shas) if build_run else run['head_sha']
                    for row, verdict, _cls, _ev in rows:
                        key = (str(run['id']), art['name'], row, verdict)
                        if key in keys:
                            continue
                        keys.add(key)
                        rec = {
                            'ts': run.get('updated_at') or run.get('created_at') or '',
                            'row': row,
                            'verdict': verdict,
                            'run': str(run['id']),
                            'sha': sha or '',
                            'workflow': run.get('name') or '',
                            'job': art['name'],
                            'source': 'artifact',
                        }
                        if build_run:
                            rec['build_run'] = build_run
                            rec['head_sha'] = run['head_sha']
                        new.append(rec)
    log('files parsed: %d, new records: %d, already in the ledger: %d'
        % (parsed_files, len(new), len(keys) - len(new)))
    if skipped:
        log('runs skipped, by workflow (not on the rows-workflow list):')
        for name, n in sorted(skipped.items(), key=lambda kv: -kv[1])[:12]:
            log('  %-60s %d' % (name, n))
    if dry_run:
        for rec in new[:5]:
            print(json.dumps(rec, sort_keys=True))
        return new
    if new:
        os.makedirs(os.path.dirname(os.path.abspath(ledger)) or '.', exist_ok=True)
        with open(ledger, 'a', encoding='utf-8') as fh:
            for rec in new:
                fh.write(json.dumps(rec, sort_keys=True) + '\n')
    return new


def self_test():
    import tempfile
    d = tempfile.mkdtemp(prefix='ledger-selftest-')
    results = (
        '| Row | Feature | Result | Evidence |\n'
        '| --- | --- | --- | --- |\n'
        '| R1 | a feature | PASS | seen |\n'
        '| R2 | a feature | FAIL | seen |\n'
        '| R3 | a feature | MANUAL | needs eyes |\n'
        '| R1 | a feature | PASS | seen again |\n'
        '| a line with no verdict at all |\n'
    )
    apk = (
        '| AB1 | PASS | abis in apk |\n'
        '| DBG1 | NO-CONTROL | no release apk supplied |\n'
    )
    agg = '| Job | Verdict | PASS | MANUAL | FAIL | NO-CONTROL | Tested build |\n| --- | --- | --- | --- | --- | --- | --- |\n| apk-static | OK | 1 | 0 | 0 | 0 | 12345 |\n'
    # The two shapes control_assert.py got wrong on 2026-12-07: a cell that contains a pipe, and an id
    # written twice with the FAIL first. parse_rows read both correctly then and still does; these cases
    # hold it to that, because control_assert now reads through this function.
    pipe = "| P1 | the status line reads 'CP1252|CRLF' after the restart | PASS | seen |\n"
    pre = '| ENV-KVM | /dev/kvm present | PRECONDITION | not read |\n'
    # resn() writes its rows MANUAL with the reason at the front of the evidence cell (f19_pair_rows.sh:52,
    # restore_enc_rows.sh:81). Those rows measured nothing, and before this cut the reader classified none of
    # them: the exact MANUAL match won and the 'NO-SIGNAL:' prefix was never reached.
    resn = (
        '| F19 | Line Endings -> CRLF writes one CRLF per line | MANUAL | NO-SIGNAL: the picker never opened '
        '(app alive at row end: yes) |\n'
        '| BR-OPEN | the bracket opens the picker | MANUAL | NO-SIGNAL: the dump could not be proved newer |\n'
    )
    os.makedirs(os.path.join(d, 'a'), exist_ok=True)
    open(os.path.join(d, 'a', 'results.md'), 'w').write(results)
    open(os.path.join(d, 'a', 'apk-check.txt'), 'w').write(apk)
    open(os.path.join(d, 'a', 'aggregate.md'), 'w').write(agg)

    cases = [
        ('results.md rows, duplicate collapsed', len(parse_rows(results)), 4),
        ('apk-check.txt rows', len(parse_rows(apk)), 2),
        ('aggregate.md is not a row table', len(parse_rows(agg)), 0),
        ('a header row is not a row', len([r for r in parse_rows(results) if r[0].lower() == 'row']), 0),
        ('the MANUAL verdict is kept, not folded into FAIL', len([r for r in parse_rows(results) if r[1] == 'MANUAL']), 1),
        ('an id written twice is two rows, not one', len([r for r in parse_rows(results) if r[0] == 'R1']), 2),
        ('a pipe inside a cell still yields that row\'s verdict', len([r for r in parse_rows(pipe) if r[1] == 'PASS']), 1),
        ('a PRECONDITION row is classed, not left as a bare verdict', len([r for r in parse_rows(pre) if r[2] == 'PRECONDITION']), 1),
        ('a resn row is classed NO-SIGNAL although its status cell says MANUAL',
         len([r for r in parse_rows(resn) if r[1] == 'MANUAL' and r[2] == 'NO-SIGNAL']), 2),
        ('the evidence cell travels out of the reader',
         len([r for r in parse_rows(resn) if r[3].startswith('NO-SIGNAL:')]), 2),
    ]
    sabotage = os.environ.get('SABOTAGE') == '1'
    failed = 0
    for name, got, want in cases:
        if sabotage:
            got = want + 1
        ok = got == want
        print('%-52s got %-3s want %-3s %s' % (name, got, want, 'ok' if ok else 'RED'))
        failed += 0 if ok else 1
    # The file filter is the other half: a directory of artifacts yields only row files.
    picked = [os.path.basename(p) for p in
              (os.path.join(r, f) for r, _d, fs in os.walk(d) for f in fs)
              if ROW_FILE.search(p) and not NOT_ROW_FILE.search(p)]
    want_picked = ['apk-check.txt', 'results.md']
    ok = sorted(picked) == want_picked
    if sabotage:
        ok = False
    print('%-52s got %-3s want %-3s %s' % ('file filter', len(picked), len(want_picked), 'ok' if ok else 'RED'))
    failed += 0 if ok else 1
    shutil.rmtree(d, ignore_errors=True)
    if sabotage:
        print('SABOTAGE=1: %d case(s) red, as required' % failed)
        return 0 if failed else 2
    print('self-test: %d case(s) failed' % failed)
    return 0 if failed == 0 else 2


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--repo', help='OWNER/NAME')
    ap.add_argument('--ledger', help='JSONL file to append to')
    ap.add_argument('--days', type=int, default=2, help='how far back to look for completed runs')
    ap.add_argument('--work-dir', default='/tmp/ledger-work')
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--workflows', default=','.join(ROW_WORKFLOWS),
                    help="comma list of workflow names that emit rows; empty means every workflow")
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    if not a.repo or not a.ledger:
        ap.error('--repo and --ledger are required')
    def log(msg):
        print(msg, flush=True)
    try:
        wf = tuple(x.strip() for x in a.workflows.split(',') if x.strip())
        collect(a.repo, a.ledger, a.days, a.work_dir, a.dry_run, log, wf)
    except RuntimeError as e:
        log('ERROR %s' % e)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
