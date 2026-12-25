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

    sha names the tree the rows were measured on: the product build's commit when results.md names the
    build run, and the run's own head_sha when it does not. FOR RECORDS COLLECTED BEFORE 2026-12-21 IT IS
    UNKNOWN WHICH OF THE TWO A RECORD'S sha IS when the header named no build run: the reader matched only
    the older "Tested build: run <id>" shape, so the newer "product <sha>, build run <id>, harness <sha>,
    run <id>" fell through and the field was filled from head_sha instead. It is not known to be the wrong
    commit - head_sha and the checkout are the same commit unless the branch moved in between - and it is
    not known to be the right one either. A record from before that date whose header named no build run
    should be read as "this tree is unresolved", not as a checkout and not as a ref tip. Those records are
    left exactly as the run wrote them: rewriting a historical record would invent provenance for a run
    whose artifact has aged out, and a field that is right for new records and absent for old ones reads as
    "this old one is fine".

    harness, collected from 2026-12-21, is the commit the job checked out, read from the header's own
    words. It is the field to check a gate entry's run_commit against. cause, collected from the same
    date, is the token a NO-SIGNAL row named; a record from before it has the verdict and not the cause,
    which is why the entries written from those runs recorded three gaps and no causes between them.

USAGE
    ledger_collect.py --repo OWNER/NAME --ledger FILE [--days 2] [--work-dir DIR] [--dry-run]
    ledger_collect.py --self-test

    --workflows names the workflows that emit row tables. A repository has hundreds of completed runs a
    day and almost all of them are builds or dispatches with no rows, so the default list is the ones
    that do, and a workflow that is not on it is counted and printed rather than silently ignored: a new
    rows workflow shows up as "not on the list" the first night it runs, which is how it gets added.

    Exit 0 clean, 1 when the API could not be read, 2 on a self-test failure.

WHEN A CALL FAILS
    On 2026-12-16 the nightly collector had read 116 runs when one artifacts call came back as
    "unexpected end of JSON input". It exited 1 with nothing written, because records were only written
    after the whole loop, and nothing said how far it had got - a night's reading indistinguishable from
    a night with no rows. Three things changed:

    Every gh call is retried, bounded (ATTEMPTS), because a truncated body and a 500 are the same
    failure to this program and both are usually gone on the next call. The retries are logged.

    Records are written per run and flushed, so a collection that stops leaves every record read before
    the stop. The ledger is append-only and deduped on (run, job, row, verdict), so a partial night is
    completed by the next one without reading anything twice.

    A call that still fails after every attempt ends the run with a STOPPED line naming the run and the
    artifact it stopped at and a second line carrying runs read of runs listed, files parsed and records
    appended. Exit stays 1: the collection did not finish, and a reader must not mistake it for one that
    did.
"""
import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import time

# PRECONDITION is its own state, and deliberately not SKIP: SKIP means the row did not apply to this
# build, PRECONDITION means the row ran and its setup did not hold, so it says nothing about the
# feature either way. A row that assumes its precondition is worse than one that names it.
VERDICTS = ('PASS', 'FAIL', 'MANUAL', 'NO-SIGNAL', 'NO-CONTROL', 'SKIP', 'PRECONDITION', 'INFO')
# Only files that carry row tables. aggregate.md is a per-job summary whose first cell is a job name,
# so parsing it would put job names in a ledger of rows.
ROW_FILE = re.compile(r'(^|/)(results\.md|results-[^/]+\.md|apk-check\.txt|[a-z0-9_-]+-check\.txt)$')
NOT_ROW_FILE = re.compile(r'(^|/)(aggregate\.md|README[^/]*|.*\.json)$')
HEADER_WORDS = ('row', 'step', 'job', 'feature', 'id', 'check')
# Bounded, and short: a transient failure heals in seconds or not at all. Three attempts cost ~6s when
# the failure is permanent, which is cheaper than the night it costs to give up on the first one.
ATTEMPTS = 3
RETRY_BACKOFF = 2.0
# The seam the self-test uses to drive the retry without waiting for it.
SLEEP = time.sleep
# THE HEADER'S OWN WORDS, IN BOTH SHAPES IT HAS BEEN WRITTEN IN. It used to be "Tested build: run <id>"; it is now
# "Tested build: product <sha>, build run <id>, harness <sha>, run <id>". The narrow regex matched neither the new build
# run nor the harness, so a record fell through to run['head_sha'] - the tip of the ref at dispatch time, which is not
# what the job checked out - and then looked like provenance while naming a commit the run never measured. Run
# 50623144088 is the instance: its records carry 93843ade, the branch tip when it was dispatched, while the entry it
# certifies names 1267006f, and 1267006f is the commit whose gap_rows.sh is the blob the entry cites.
TESTED_BUILD = re.compile(r'Tested build:.*?\bbuild run (\d+)')
TESTED_BUILD_OLD = re.compile(r'Tested build: run (\d+)')
TESTED_HARNESS = re.compile(r'Tested build:.*?\bharness ([0-9a-f]{7,40})')
# THE EMITTER, WHICH IS WHAT DECIDED THE VERDICT. The harness sha names the tree a row job checked out; the emitter names
# the blob of lib/rows.inc.sh inside it, the file that turns a measurement into PASS, FAIL or NO-SIGNAL. Without it a row
# whose verdict moved because the RULE moved is indistinguishable from a row whose verdict moved because the PRODUCT
# moved, which is the difference a re-read has to know before it treats an old green as current. Read from the header's
# own "emitter <blob sha>" word, written by lib/provenance.inc.sh at stamp time from the bytes the run was executing.
TESTED_EMITTER = re.compile(r'Tested build:.*?\bemitter ([0-9a-f]{7,40})')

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

    cls is '' , 'PRECONDITION' or 'NO-SIGNAL'. It is carried beside the verdict rather than derived from it so
    the class survives the verdict: the shared resn() now writes NO-SIGNAL in the status column, and the private
    copies of it still write MANUAL with 'NO-SIGNAL: <why> (app alive at row end: yes)' at the front of the
    evidence cell - f19_pair_rows.sh:52 and restore_enc_rows.sh:81. Both measured nothing, and the class is what
    says so without reading the column that happens to be there. The inline counter this repository used before
    counted them with grep 'NO-SIGNAL:', and without the class the NO-SIGNAL count and the red-leg refusal are
    blind on exactly the rows they exist for.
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


class ApiError(RuntimeError):
    """A gh call that was still failing after every attempt. Carries how many attempts were made."""

    def __init__(self, msg, attempts):
        RuntimeError.__init__(self, msg)
        self.attempts = attempts


class Stopped(Exception):
    """The collection stopped on an ApiError, carrying where it stopped and how far it got.

    The ApiError alone says which call died; this carries the counters beside it, because a ledger that
    stops is worth reading only if it says which run it stopped at and what it had already written.
    """

    def __init__(self, err, progress, run, artifact):
        Exception.__init__(self, str(err))
        self.err = err
        self.progress = dict(progress)
        self.run = run or {}
        self.artifact = artifact


def stop_lines(e):
    """The two lines a stopped collection prints: where it stopped, and how far it got."""
    p = e.progress
    if e.run:
        where = 'run %s (%s) %s' % (e.run.get('id', '?'), e.run.get('name') or '(unnamed)',
                                    'artifact %s' % e.artifact if e.artifact
                                    else 'listing its artifacts')
    else:
        where = 'the run listing'
    return [
        'STOPPED at %s: %s' % (where, e.err),
        'STOPPED: runs read %d of %d, files parsed %d, records appended %d; every record written '
        'before this point is in the ledger' % (p.get('runs_done', 0), p.get('runs_total', 0),
                                                p.get('files_parsed', 0), p.get('records', 0)),
    ]


def _run_gh(args):
    """The one place this program spawns gh. A seam, so the retry can be driven without a network."""
    return subprocess.run(['gh'] + args, capture_output=True, text=True)


def _gh(args, check=True, parse=None, attempts=ATTEMPTS, backoff=RETRY_BACKOFF, sleep=None, log=None):
    """Run gh, retrying a failed call a bounded number of times.

    parse runs INSIDE the loop, so a body that does not decode is retried exactly like a non-zero exit:
    a truncated response is the same failure one layer up, and this program cannot tell them apart.

    check=False keeps the old contract for the calls that tolerate failure (download, head_sha): they get
    the retries and then the last process back instead of an exception, so one missing artifact does not
    end the night.
    """
    last = ''
    p = None
    for i in range(1, attempts + 1):
        p = _run_gh(args)
        if p.returncode == 0:
            if parse is None:
                return p
            try:
                return parse(p.stdout)
            except ValueError as e:
                last = 'unreadable JSON: %s' % e
        else:
            last = (p.stderr or '').strip()[:400] or 'exit %d' % p.returncode
        if i < attempts:
            (log or (lambda m: sys.stderr.write(m + '\n')))(
                'gh %s: attempt %d of %d failed (%s); retrying'
                % (' '.join(args), i, attempts, last))
            (sleep or SLEEP)(backoff * (2 ** (i - 1)))
    if check:
        raise ApiError('gh %s failed after %d attempts: %s'
                       % (' '.join(args), attempts, last), attempts)
    return p


def _ndjson(text):
    for line in text.splitlines():
        line = line.strip()
        if line:
            yield json.loads(line)


def _gh_json(args):
    return _gh(args, parse=lambda out: list(_ndjson(out)))


def list_runs(repo, since):
    """Completed runs created on or after `since`, newest first."""
    runs = _gh_json(['api', '--paginate',
                     'repos/%s/actions/runs?per_page=100&created=>=%s' % (repo, since),
                     '--jq', '.workflow_runs[] | {id, name, head_sha, created_at, updated_at, status, conclusion}'])
    return [r for r in runs if r.get('status') == 'completed']


def list_artifacts(repo, run_id):
    arts = _gh_json(['api', 'repos/%s/actions/runs/%s/artifacts' % (repo, run_id),
                     '--jq', '.artifacts[] | {name, expired}'])
    return [a for a in arts if not a.get('expired')]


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


def _write(fh, recs):
    """Append records and flush. Per run, not per night: a stop must not cost what was already read."""
    if fh is None or not recs:
        return
    for rec in recs:
        fh.write(json.dumps(rec, sort_keys=True) + '\n')
    fh.flush()


def no_signal_cause(evidence):
    """The cause token a NO-SIGNAL row names, or '' when it names none.

    One parse, shared in shape with gate_entry_check.py's reader: the marker, then the token, and the token has to be one
    of control_assert.NO_SIGNAL_TOKENS. A cell that says "NO-SIGNAL: the row's own evidence carries ..." names no token,
    which is the older shape, and it comes back empty rather than as a refusal with a made-up cause.
    """
    m = re.match(r'\s*NO-SIGNAL:\s*([A-Za-z0-9_-]+)', evidence or '')
    if not m:
        return ''
    try:
        from control_assert import NO_SIGNAL_TOKENS
    except Exception:
        return ''
    return m.group(1) if m.group(1) in NO_SIGNAL_TOKENS else ''


def tested_build(text):
    """(build_run, harness) as the results header names them, either shape, empty when it names neither."""
    m = TESTED_BUILD.search(text) or TESTED_BUILD_OLD.search(text)
    h = TESTED_HARNESS.search(text)
    return (m.group(1) if m else '', h.group(1) if h else '')


def tested_emitter(text):
    """(emitter blob sha, gap) as the header names them.

    A HEADER THAT NAMES A HARNESS AND NO EMITTER IS A GAP, NOT AN EMPTY FIELD. The emitter arrived on 2026-12-25, so
    every record before it has none - that is history and it stays empty. What must not pass is a header written by the
    current stamp that names a harness and no emitter: a reader would take its absence to mean "the emitter did not
    change", when it means nobody filled it in. The gap is returned as a sentence so the collector can count it and say
    which run wrote it, and the self-test fails on it.
    """
    e = TESTED_EMITTER.search(text)
    if e:
        return (e.group(1), '')
    if TESTED_HARNESS.search(text):
        return ('', 'the header names a harness and no emitter, so this row cannot say which rule wrote its verdict')
    return ('', '')


def corrections(path=None):
    """The records a person wrote to say what a row measured before the instrument overwrote it.

    A CORRECTION IS NOT A REWRITE, AND THE LEDGER HAS TO CARRY BOTH. The ledger is append-only, so a row whose verdict was
    changed after it was measured appears twice: the line the rewriter wrote and a correction naming what the row said.
    Run 50792902840's rows were turned into NO-SIGNAL by row_evidence_missing reading a quoted `git status` line as a
    file the row stood on, and the measurement was still in the cell - the artifact cannot be edited, and rewriting the
    artifact's line would hide the defect that produced it. A demotion and a correction are different events.
    """
    path = path or os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ledger_corrections.jsonl')
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding='utf-8') as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('#'):
                continue
            try:
                out.append(json.loads(line))
            except ValueError:
                continue
    return out


def collect(repo, ledger, days, workdir, dry_run, log, workflows=ROW_WORKFLOWS, corrections_at=None):
    since = (datetime.datetime.now(datetime.timezone.utc)
             - datetime.timedelta(days=days)).strftime('%Y-%m-%dT%H:%M:%SZ')
    progress = {'runs_total': 0, 'runs_done': 0, 'files_parsed': 0, 'records': 0}
    try:
        runs = list_runs(repo, since)
    except ApiError as e:
        raise Stopped(e, progress, {}, '')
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
    progress['runs_total'] = len(runs)
    keys = existing_keys(ledger)
    shas = {}
    new = []
    parsed_files = 0
    # RECORDS ARE WRITTEN AS THEY ARE READ. Before this cut the whole night was held in `new` and written
    # after the loop, so the first failed call discarded every record read before it - 116 runs of work
    # behind one exit code. The ledger is append-only and deduped on (run, job, row, verdict), so a partial
    # night is completed by the next one without anything being written twice.
    fh = None
    if not dry_run:
        os.makedirs(os.path.dirname(os.path.abspath(ledger)) or '.', exist_ok=True)
        fh = open(ledger, 'a', encoding='utf-8')
    try:
        for run in runs:
            got = []
            artifact = ''
            try:
                arts = list_artifacts(repo, run['id'])
                for art in arts:
                    artifact = art['name']
                    dest = os.path.join(workdir, str(run['id']), art['name'])
                    if not download(repo, run['id'], art['name'], dest):
                        log('run %s artifact %s: download failed' % (run['id'], art['name']))
                        continue
                    artifact = ''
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
                            m = TESTED_BUILD.search(text) or TESTED_BUILD_OLD.search(text)
                            build_run = m.group(1) if m else ''
                            hm = TESTED_HARNESS.search(text)
                            harness = hm.group(1) if hm else ''
                            # The sha that matters is the tree the rows were measured on. A QA run measures an
                            # APK built by another run, so when results.md names that run, its head_sha is the
                            # tree; the QA run's own head_sha is recorded beside it rather than instead of it.
                            sha = head_sha(repo, build_run, shas) if build_run else run['head_sha']
                            for row, verdict, _cls, ev in rows:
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
                                # THE CAUSE TRAVELS WITH THE ROW. A row that cannot measure writes "NO-SIGNAL:
                                # <token>; ..." into its evidence cell, and a resn() row writes the same marker on a
                                # MANUAL status. The ledger kept the verdict and dropped the cell, so the cause could
                                # only be recovered from that run's artifact - and an artifact ages out of the API
                                # before the entry that needs it is written. That is how gate_entry.json came to
                                # record three gaps and not one cause between them. Written only when the row names a
                                # token, like build_run below, so an old record and a new one stay comparable.
                                cause = no_signal_cause(ev)
                                if cause:
                                    rec['cause'] = cause
                                # THE COMMIT THE JOB CHECKED OUT, WHICH IS THE ONE AN ENTRY MAY NAME. head_sha is the
                                # tip of the ref at dispatch and the two differ whenever the branch moved between the
                                # two, so this is recorded when the artifact says it rather than inferred from a ref.
                                if harness:
                                    rec['harness'] = harness
                                emitter, emitter_gap = tested_emitter(text)
                                if emitter:
                                    rec['emitter'] = emitter
                                elif emitter_gap:
                                    # COUNTED AND NAMED, once per artifact, so a stamp that stopped writing the field is
                                    # visible in the collection log rather than only as an absence in the ledger.
                                    progress['emitter_gap'] = progress.get('emitter_gap', 0) + 1
                                    if progress['emitter_gap'] <= 5:
                                        log('emitter gap: run %s job %s - %s'
                                            % (run['id'], art['name'], emitter_gap))
                                if build_run:
                                    rec['build_run'] = build_run
                                    rec['head_sha'] = run['head_sha']
                                got.append(rec)
            except ApiError as e:
                new.extend(got)
                _write(fh, got)
                progress['files_parsed'] = parsed_files
                progress['records'] = len(new)
                raise Stopped(e, progress, run, artifact)
            new.extend(got)
            _write(fh, got)
            progress['files_parsed'] = parsed_files
            progress['records'] = len(new)
            progress['runs_done'] += 1
    finally:
        if fh is not None:
            fh.close()
    log('files parsed: %d, new records: %d, already in the ledger: %d'
        % (parsed_files, len(new), len(keys) - len(new)))
    if skipped:
        log('runs skipped, by workflow (not on the rows-workflow list):')
        for name, n in sorted(skipped.items(), key=lambda kv: -kv[1])[:12]:
            log('  %-60s %d' % (name, n))
    # THE CORRECTIONS GO IN BESIDE THE RECORDS, ONCE. They are deduped on the same key as everything else, so a second
    # collection writes nothing and a correction cannot be appended twice.
    for rec in corrections(corrections_at):
        key = (str(rec.get('run')), str(rec.get('job')), str(rec.get('row')), str(rec.get('verdict')))
        if key in keys:
            continue
        keys.add(key)
        new.append(rec)
        if not dry_run:
            # A FRESH HANDLE, because the collection's own is closed by the finally above before this runs: a correction
            # that silently failed to write would be worse than none.
            os.makedirs(os.path.dirname(os.path.abspath(ledger)) or '.', exist_ok=True)
            with open(ledger, 'a', encoding='utf-8') as cf:
                cf.write(json.dumps(rec, sort_keys=True) + '\n')
                cf.flush()
        log('correction: run %s row %s measured %s (the ledger had %s)'
            % (rec.get('run'), rec.get('row'), rec.get('verdict'), rec.get('rewritten_to')))
    if dry_run:
        for rec in new[:5]:
            print(json.dumps(rec, sort_keys=True))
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

    # THE FAILURE PATH IS THE ONE THAT COST A NIGHT, SO IT IS DRIVEN HERE RATHER THAN DESCRIBED. On
    # 2026-12-16 one artifacts call came back "unexpected end of JSON input" after 116 runs, and the
    # collector exited 1 with nothing written and nothing said about how far it had got. Both directions
    # are cases: a call that fails once must be retried through to a complete ledger, and a call that never
    # succeeds must leave the records read before it and name the run it stopped at.
    def drive():
        """collect() over two runs where the second run's artifact listing always fails.

        This is the STOP path: the case that must leave the partial ledger and say where it stopped. The retry path is
        not reachable from here - the retries live inside _gh, below the list_artifacts this fixture replaces - so it is
        driven over the real path in transient_through_gh and in retry_then_rows. A fail_first_only knob used to sit
        here claiming the retry direction; no case drove it, and with list_artifacts replaced a first-call failure stops
        the collection just the same, so its `seen['n'] == 1` could be flipped with no effect on anything.
        """
        wd = tempfile.mkdtemp(prefix='ledger-drive-')
        seen = {'n': 0}
        saved = (globals()['list_runs'], globals()['list_artifacts'],
                 globals()['download'], globals()['head_sha'])

        def fake_runs(repo, since):
            return [{'id': 1, 'name': 'KeyPort QA gate', 'head_sha': 'a', 'status': 'completed',
                     'updated_at': '2026-12-15T10:00:00Z'},
                    {'id': 2, 'name': 'KeyPort QA gate', 'head_sha': 'b', 'status': 'completed',
                     'updated_at': '2026-12-15T11:00:00Z'}]

        def fake_arts(repo, run_id):
            if int(run_id) == 2:
                seen['n'] += 1
                raise ApiError('gh api repos/O/N/actions/runs/2/artifacts failed after 3 attempts: '
                               'unexpected end of JSON input', 3)
            return [{'name': 'results-%s' % run_id, 'expired': False}]

        def fake_dl(repo, run_id, name, dest):
            os.makedirs(dest, exist_ok=True)
            open(os.path.join(dest, 'results.md'), 'w').write(
                '| Row | Result | Evidence |\n| --- | --- | --- |\n| R%s | PASS | seen |\n' % run_id)
            return True

        globals()['list_runs'] = fake_runs
        globals()['list_artifacts'] = fake_arts
        globals()['download'] = fake_dl
        globals()['head_sha'] = lambda repo, run_id, cache: ''
        ledger = os.path.join(wd, 'ledger.jsonl')
        err = None
        try:
            # NO CORRECTIONS IN A FIXTURE: the real corrections file names real runs, and a fixture that picked it up
            # would assert its own counts against another run's records.
            collect('O/N', ledger, 2, os.path.join(wd, 'work'), False, lambda m: None,
                    ('KeyPort QA gate',), corrections_at=os.path.join(wd, 'no-corrections.jsonl'))
        except Stopped as e:
            err = e
        finally:
            (globals()['list_runs'], globals()['list_artifacts'],
             globals()['download'], globals()['head_sha']) = saved
        lines = open(ledger).read().splitlines() if os.path.exists(ledger) else []
        shutil.rmtree(wd, ignore_errors=True)
        # THE ATTEMPT COUNT COMES OUT WITH THE RECORDS. A transient that is retried and a call that never failed both
        # end in the same complete ledger, so returning only the records let `seen['n'] == 1` be flipped without effect;
        # and drive(True), the direction the docstring is about, had no case at all until the retry case below.
        return err, lines, seen['n']

    def transient_through_gh():
        """The whole path over a gh whose second run's artifacts call fails once.

        Not a stub of list_artifacts: this drives collect -> list_artifacts -> _gh -> the retry, and requires
        both runs' records on disk with no stop. That is the night of 2026-12-16 answered end to end.
        """
        wd = tempfile.mkdtemp(prefix='ledger-gh-')
        art2 = {'n': 0}
        # WHICH RUN FAILED, NOT HOW MANY CALLS THERE WERE. The case used to assert art2['n'] == 2, and a retry re-enters
        # this runner, so the count reaches 2 whichever run failed first: flipping rid == '2' to != moved the transient
        # from run 2 to run 1 and left the whole case green. The docstring, and the night of 2026-12-16, are about the
        # SECOND run's artifacts call, so the fixture records the run id it failed on and the case reads that.
        failed = []
        saved = globals()['_run_gh']

        def run_row(i):
            return json.dumps({'id': i, 'name': 'KeyPort QA gate', 'head_sha': 'sha%d' % i,
                               'status': 'completed', 'updated_at': '2026-12-15T1%d:00:00Z' % i})

        def runner(args):
            a = ' '.join(args)
            m = re.search(r'actions/runs/(\d+)/artifacts', a)
            if m:
                rid = m.group(1)
                if rid == '2':
                    art2['n'] += 1
                    if art2['n'] == 1:
                        failed.append(rid)
                        return subprocess.CompletedProcess(args, 1, '',
                                                          'unexpected end of JSON input')
                return subprocess.CompletedProcess(
                    args, 0, '{"name":"results-%s","expired":false}\n' % rid, '')
            if 'actions/runs?' in a:
                return subprocess.CompletedProcess(args, 0, run_row(1) + '\n' + run_row(2) + '\n', '')
            m = re.search(r'run download (\d+) .*-n (\S+) -D (\S+)', a)
            if m:
                os.makedirs(m.group(3), exist_ok=True)
                open(os.path.join(m.group(3), 'results.md'), 'w').write(
                    '| Row | Result | Evidence |\n| --- | --- | --- |\n| R%s | PASS | seen |\n'
                    % m.group(2).replace('results-', ''))
                return subprocess.CompletedProcess(args, 0, '', '')
            return subprocess.CompletedProcess(args, 0, '', '')

        globals()['_run_gh'] = runner
        saved_sleep = globals()['SLEEP']
        globals()['SLEEP'] = lambda s: None
        ledger = os.path.join(wd, 'ledger.jsonl')
        err = None
        try:
            # NO CORRECTIONS IN A FIXTURE: the real corrections file names real runs, and a fixture that picked it up
            # would assert its own counts against another run's records.
            collect('O/N', ledger, 2, os.path.join(wd, 'work'), False, lambda m: None,
                    ('KeyPort QA gate',), corrections_at=os.path.join(wd, 'no-corrections.jsonl'))
        except Stopped as e:
            err = e
        finally:
            globals()['_run_gh'] = saved
            globals()['SLEEP'] = saved_sleep
        lines = open(ledger).read().splitlines() if os.path.exists(ledger) else []
        shutil.rmtree(wd, ignore_errors=True)
        return int(err is None and len(lines) == 2 and art2['n'] == 2 and failed == ['2'])

    def retry_attempts():
        """How many times a call that never succeeds is tried before it is given up on."""
        saved = globals()['_run_gh']
        globals()['_run_gh'] = lambda args: subprocess.CompletedProcess(
            args, 1, '', 'unexpected end of JSON input')
        try:
            try:
                _gh(['api', 'repos/O/N/actions/runs/1/artifacts'], sleep=lambda s: None,
                    log=lambda m: None)
            except ApiError as e:
                return e.attempts
            return 0
        finally:
            globals()['_run_gh'] = saved

    def retry_then_rows():
        """Rows read through a call that failed once: the retry is used, not merely offered.

        Returns the row count and the number of calls, because two rows alone cannot tell a retry from a first call
        that never failed: flipping calls['n'] == 1 makes the first call succeed and still yields two rows.
        """
        calls = {'n': 0}
        saved = globals()['_run_gh']

        def runner(args):
            calls['n'] += 1
            if calls['n'] == 1:
                return subprocess.CompletedProcess(args, 1, '', 'unexpected end of JSON input')
            return subprocess.CompletedProcess(
                args, 0, '{"name":"a","expired":false}\n{"name":"b","expired":false}\n', '')

        globals()['_run_gh'] = runner
        try:
            return len(_gh_json(['api', 'repos/O/N/actions/runs/1/artifacts'])), calls['n']
        finally:
            globals()['_run_gh'] = saved

    def stop_names_the_run():
        """The stop message says which run it stopped at and how far it got."""
        err, lines, _n = drive()
        if err is None or len(lines) != 1:
            return 0
        text = ' '.join(stop_lines(err))
        return int('run 2' in text and 'runs read 1 of 2' in text)

    cases = [
        ('results.md rows, duplicate collapsed', len(parse_rows(results)), 4),
        ('apk-check.txt rows', len(parse_rows(apk)), 2),
        ('aggregate.md is not a row table', len(parse_rows(agg)), 0),
        ('a header row is not a row', len([r for r in parse_rows(results) if r[0].lower() == 'row']), 0),
        ('the MANUAL verdict is kept, not folded into FAIL', len([r for r in parse_rows(results) if r[1] == 'MANUAL']), 1),
        # THE IDS IN ORDER, NOT A COUNT. results carries four rows, two of them R1, so 2 == count(r[0] == 'R1') is also
        # 2 == count(r[0] != 'R1'): the case could not tell the duplicate rows from the other two. The list says which
        # ids came back and where the duplicate sits, which is what "two rows, not one" means.
        ('an id written twice is two rows, not one',
         [r[0] for r in parse_rows(results)], ['R1', 'R2', 'R3', 'R1']),
        ('a pipe inside a cell still yields that row\'s verdict', len([r for r in parse_rows(pipe) if r[1] == 'PASS']), 1),
        ('a PRECONDITION row is classed, not left as a bare verdict', len([r for r in parse_rows(pre) if r[2] == 'PRECONDITION']), 1),
        ('a resn row is classed NO-SIGNAL although its status cell says MANUAL',
         len([r for r in parse_rows(resn) if r[1] == 'MANUAL' and r[2] == 'NO-SIGNAL']), 2),
        ('the evidence cell travels out of the reader',
         len([r for r in parse_rows(resn) if r[3].startswith('NO-SIGNAL:')]), 2),
        ('the new header yields the build run', tested_build('Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 37200589d13a3928b0514bbddc899273573fd5f2, run 50458056024')[0], '49926223227'),
        ('the new header yields the commit the job checked out', tested_build('Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 37200589d13a3928b0514bbddc899273573fd5f2, run 50458056024')[1], '37200589d13a3928b0514bbddc899273573fd5f2'),
        ('the older header still yields its build run', tested_build('Tested build: run 12345')[0], '12345'),
        ('a header with no harness names none', tested_build('Tested build: run 12345')[1], ''),
        # THE EMITTER FIELD. The first case reads a stamped header; the second is the one that matters, because it is
        # the shape a half-filled stamp writes and it has to come back as a GAP rather than as an empty field.
        ('the header yields the emitter the row ran under',
         tested_emitter('Tested build: product ae2c2203, build run 49926223227, harness 37200589, emitter 2edd8298, run 50458056024')[0], '2edd8298'),
        ('a header that names a harness and no emitter is a gap, not an empty field',
         int(bool(tested_emitter('Tested build: product ae2c2203, build run 49926223227, harness 37200589, run 50458056024')[1])), 1),
        ('an older header that names neither harness nor emitter is not a gap',
         int(bool(tested_emitter('Tested build: run 12345')[1])), 0),
        # AND THE STAMP ITSELF, because the parser above can only read what lib/provenance.inc.sh writes. If the field is
        # dropped from the printf, every new record silently loses its emitter and no reader can tell.
        ('lib/provenance.inc.sh still writes the emitter into the header',
         int('emitter %s' in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'lib', 'provenance.inc.sh'),
                                  encoding='utf-8').read()), 1),
        ('the cause a row names travels with its record',
         no_signal_cause('NO-SIGNAL: control-token-missing; fs-cat2 is empty'), 'control-token-missing'),
        ('a row that names no cause carries none',
         no_signal_cause("NO-SIGNAL: the row's own evidence carries a shell fault"), ''),
        ('a token outside the cause set is not a cause',
         no_signal_cause('NO-SIGNAL: looked-fine-to-me; ...'), ''),
        ('a call that never succeeds is tried exactly ATTEMPTS times', retry_attempts(), ATTEMPTS),
        ('a call that fails once is retried, and its rows are read', retry_then_rows(), (2, 2)),
        ('a call that fails once still finishes the collection, whole path', transient_through_gh(), 1),
        ('a ledger that stops keeps the record read before the stop', len(drive()[1]), 1),
        ('a stop names the run it stopped at and how far it got', stop_names_the_run(), 1),
        ('a collection that stops raises instead of returning a short ledger',
         int(drive()[0] is not None), 1),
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
    except Stopped as e:
        # A PARTIAL LEDGER THAT SAYS WHERE IT STOPPED, not an exit code. The records are already on disk;
        # these two lines are what makes the stop readable without opening anything.
        for line in stop_lines(e):
            log(line)
        return 1
    except RuntimeError as e:
        log('ERROR %s' % e)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
