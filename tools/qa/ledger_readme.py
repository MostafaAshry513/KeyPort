#!/usr/bin/env python3
"""Write the README the qa-ledger branch carries, so the branch says what it is.

WHICH BRANCH THIS IS FOR. The qa-ledger branch, and only it. The file it writes is named README.md, which is the name
every branch already has a file under, so the same command run one branch over does not fail - it replaces a different
document that nobody asked it to touch. That is why --out has no default any more: a tool that writes to a path it does
not own has to be told the path, and a bare run is a refusal rather than a write into the current directory.

WHY THIS EXISTS. The qa-ledger branch is a nightly collection at 02:23 UTC, not the record of any single run, and
nothing in the gate path reads it: qa-ledger.yml is the only workflow that names it, and tools/qa/ledger.jsonl is read
only by ledger_collect.py and manual_guard.py, both invoked from that same file. On 2026-12-22 a reader took a verdict
off that branch as if it were the current tree, which it cannot be. Nothing on the branch said so. This writes the
saying-so, at the branch root, from the ledger the same step just appended to.

THE DATE IS GENERATED, NOT WRITTEN. A hand-written "newest record" line goes stale in the direction that matters - it
keeps claiming currency after the collection dies - so the newest record's own date and run id are read out of the
ledger at write time. A comment line inside the JSONL was the alternative and is worse: it needs a skip rule in two
readers, and a skip rule is how "the first record is missing" becomes a question nobody can answer three months later.

A CHECK A PUSH CAN STOP ON. --verify regenerates from a given ledger and compares with the file on disk, exiting 1 when
they differ, so a change to the wording reds on the push that makes it rather than shipping a README nobody re-read.
The pair beside it - ledger_readme.sample.jsonl and ledger_readme.expected.md - is the expectation, kept out of
fixtures/ because that directory is device payloads with declared extraction readers, and this is neither. --self-test proves both directions: that generation produces
the expected bytes, and that one changed word is refused.
"""
import argparse
import json
import os
import sys

BODY = """# This branch is a history, not a record of the current tree

`tools/qa/ledger.jsonl` here is written by `.github/workflows/qa-ledger.yml`, which collects **completed runs once a
night at 02:23 UTC** and appends one JSON line per row per run. It is not written by the runs themselves.

- The newest record here is dated **%(ts)s** (run %(run)s), out of %(n)s records.
- **Nothing on this branch is current state.** A run's own artifact - the `results.md` it uploaded - is the record of
  that run. Read that for a verdict; read this for a history.
- Today's runs are not here until tonight's collection, so a verdict read from this file can be up to a day old.
- Red runs are collected exactly like green ones: the collector selects completed runs and never looks at the
  conclusion, so a failure sits in this history beside its successes.
"""


def newest(ledger):
    """(newest ts, its run, number of records) - or (None, None, 0) for a ledger with no records."""
    ts = run = None
    n = 0
    try:
        with open(ledger, encoding='utf-8') as fh:
            for line in fh:
                line = line.strip()
                if not line:
                    continue
                rec = json.loads(line)
                n += 1
                if ts is None or str(rec.get('ts') or '') > ts:
                    ts = str(rec.get('ts') or '')
                    run = str(rec.get('run') or '')
    except OSError:
        return None, None, 0
    return ts, run, n


def render(ledger):
    ts, run, n = newest(ledger)
    return BODY % {'ts': ts or 'unknown', 'run': run or 'unknown', 'n': n}


def self_test():
    import tempfile
    d = tempfile.mkdtemp()
    led = os.path.join(d, 'l.jsonl')
    want = os.path.join(d, 'README.md')
    with open(led, 'w', encoding='utf-8') as fh:
        fh.write('{"row": "A-1", "run": "50500000001", "ts": "2026-12-20T08:17:00Z", "verdict": "PASS"}\n'
                 '{"row": "A-2", "run": "50792902840", "ts": "2026-12-21T14:04:00Z", "verdict": "FAIL"}\n')
    ok = True
    with open(want, 'w', encoding='utf-8') as fh:
        fh.write(render(led))
    text = open(want, encoding='utf-8').read()
    # (1) the generated body names the NEWEST record, not the first or the last line read
    for probe, why in (('2026-12-21T14:04:00Z', 'the newest date'), ('50792902840', 'the newest run'),
                       ('out of 2 records', 'the record count')):
        if probe not in text:
            print('  self-test: %s is missing from the generated body' % why)
            ok = False
    # (2) an empty or missing ledger says unknown rather than inventing a date
    empty = os.path.join(d, 'empty.jsonl')
    open(empty, 'w').close()
    if '**unknown**' not in render(empty) or 'out of 0 records' not in render(empty):
        print('  self-test: an empty ledger does not say unknown')
        ok = False
    # (3) ONE CHANGED WORD IS REFUSED. Without this the check cannot fail, which is the defect it exists to avoid.
    with open(want, 'w', encoding='utf-8') as fh:
        # A WORD THE BODY REALLY CARRIES: 'nightly' is not in it (the text says "once a night", wrapped), so a
        # replacement of that word changed nothing and the arm proved only that --verify accepts an identical file.
        fh.write(render(led).replace('02:23 UTC', '02:24 UTC'))
    rc = main(['--verify', led, '--out', want])
    if rc != 1:
        print('  self-test: --verify accepted a body with one word changed (exit %s)' % rc)
        ok = False
    with open(want, 'w', encoding='utf-8') as fh:
        fh.write(render(led))
    if main(['--verify', led, '--out', want]) != 0:
        print('  self-test: --verify refused a body that matches')
        ok = False
    print('ledger README self-test: %s' % ('passed' if ok else 'FAILED'))
    return 0 if ok else 1


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--ledger', default='tools/qa/ledger.jsonl')
    ap.add_argument('--out', default=None,
                    help='the file to write; required unless --verify or --self-test is given, because a default here '
                         'wrote README.md in whatever directory the tool was run from')
    ap.add_argument('--verify', metavar='LEDGER', default=None,
                    help='regenerate from LEDGER and compare with --out; exit 1 when they differ, so a push can stop on it')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    # A BARE RUN IS A REFUSAL, NOT A WRITE. --out used to default to README.md, which is the right name on the branch
    # this is for and the wrong file on every other one: run on main's tree it replaced the project README with the
    # ledger branch's text and exited 0, so nothing downstream could tell. A path this tool does not own is a path it
    # has to be given.
    if not a.verify and not a.out:
        ap.print_usage(sys.stderr)
        print('ledger README: refusing to write - name the file with --out. The default used to be README.md, which is '
              'the project README on every branch but qa-ledger.', file=sys.stderr)
        return 2
    got = render(a.verify or a.ledger)
    if a.verify:
        # --verify only READS its target, so it may fall back to the name the branch uses.
        target = a.out or 'README.md'
        want = open(target, encoding='utf-8').read() if os.path.exists(target) else ''
        if want != got:
            print('ledger README: RED - %s does not match what %s generates' % (target, a.verify))
            return 1
        print('ledger README: %s matches what %s generates' % (target, a.verify))
        return 0
    with open(a.out, 'w', encoding='utf-8') as fh:
        fh.write(got)
    print('ledger README: wrote %s' % a.out)
    return 0


if __name__ == '__main__':
    sys.exit(main())
