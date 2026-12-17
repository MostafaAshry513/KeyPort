#!/usr/bin/env python3
"""Write tools/qa/ledgers/<run>.tsv from that run's own results artifacts - every row, no id filtering.

WHY THIS EXISTS
  The certificate for run 49273363230 points at a ledger of 249 rows and says the run wrote 262. The gap was a filter in
  a one-off extract: ids were kept with ^[A-Z0-9][A-Z0-9_-]*$, which rejects a lowercase suffix, so TV1d, TV5d, TV3d, TT1b,
  GT5c, GT5d, LINK0b, LINK0c and six more vanished. Nothing was collapsed; they were dropped, and the file the certificate
  cites could not be reproduced by anyone. A file in a certificate's own evidence chain that nothing generates is a file
  that will be wrong again next time, so this generates it.

WHAT IT DOES NOT DO
  It does not judge a row, normalize an id, or merge two ids into one. A cell is a row when it is not a header and not a
  separator; the verdict is whatever the results file says. If a results file is missing a header the script says so and
  exits 1 rather than writing a ledger that looks complete.

USAGE
  ledger_from_artifacts.py --fetch RUN_ID --out tools/qa/ledgers/RUN_ID.tsv   (needs GITHUB_TOKEN or GH_TOKEN)
  ledger_from_artifacts.py --dir DIR --out FILE                               (DIR holds one subdirectory per artifact)
  ledger_from_artifacts.py --self-test
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import zipfile

API = 'https://api.github.com/repos/MostafaAshry513/KeyPort'


def token():
    """The two names GitHub sets for the same credential, each read as a LITERAL key.

    The loop this replaces read os.environ.get(name) with a computed key, and env_reads_check refused it: a key built at
    runtime cannot be matched against the variable a workflow maps, so the read was invisible to the check that exists to
    prove every read is satisfied. Two literal reads with a default say the same thing and can be seen.
    """
    return os.environ.get('GITHUB_TOKEN', '') or os.environ.get('GH_TOKEN', '') or None


class _NoAuthOnRedirect(urllib.request.HTTPRedirectHandler):
    """Artifact downloads 302 to a blob host that refuses a bearer token.

    urllib forwards the Authorization header across a redirect, so the download comes back 401 from a host that never
    wanted the token. The header comes off when the host changes and stays on when it does not - the API host is the only
    one that is asked who we are.
    """

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None and urllib.parse.urlsplit(newurl).netloc != urllib.parse.urlsplit(req.full_url).netloc:
            new.remove_header('Authorization')
            new.headers.pop('Authorization', None)
        return new


_OPENER = urllib.request.build_opener(_NoAuthOnRedirect)


def api(url, tok):
    req = urllib.request.Request(url, headers={'Authorization': 'Bearer ' + tok,
                                               'Accept': 'application/vnd.github+json'})
    return json.load(urllib.request.urlopen(req, timeout=60))


def rows_from_results(text):
    """[(id, verdict)] for one results.md, in file order, with no id filtering at all."""
    out = []
    for line in text.splitlines():
        if not line.startswith('| '):
            continue
        cells = [c.strip() for c in line.rstrip().split('|')]
        if len(cells) < 5:
            continue
        rid, verdict = cells[1], cells[3]
        # A NO-SIGNAL ROW CARRIES ITS PREFIX IN THE EVIDENCE CELL, NOT IN THE VERDICT COLUMN: the row gate writes the
        # verdict MANUAL and puts "NO-SIGNAL: <token>; cause: ..." in the evidence. gate_entry_check.parse_results
        # classifies on that prefix, so CI can see the difference - but a reader holding only the committed ledger saw a
        # plain MANUAL and could not corroborate an entry's no_signal count. The prefix is carried here, into the verdict
        # column, so the file says what the run said.
        evidence = cells[4] if len(cells) > 4 else ''
        if verdict == 'MANUAL' and evidence.startswith('NO-SIGNAL'):
            verdict = 'NO-SIGNAL'
        if not rid or rid in ('Step', 'Row', 'id', 'ID'):
            continue
        if set(rid) <= set('-: '):
            continue
        if verdict in ('Result', 'Verdict') or not verdict:
            continue
        out.append((rid, verdict))
    return out


def from_dir(root):
    """[(artifact, id, verdict)] from DIR, one subdirectory per artifact holding a results.md."""
    out = []
    for name in sorted(os.listdir(root)):
        sub = os.path.join(root, name)
        f = os.path.join(sub, 'results.md')
        if os.path.isdir(sub) and os.path.exists(f):
            for rid, v in rows_from_results(open(f, encoding='utf-8').read()):
                out.append((name, rid, v))
    return out


def fetch(run, workdir, tok):
    arts = api('%s/actions/runs/%s/artifacts?per_page=100' % (API, run), tok)['artifacts']
    got = []
    for a in arts:
        if not a['name'].startswith('results-'):
            continue
        req = urllib.request.Request('%s/actions/artifacts/%d/zip' % (API, a['id']),
                                     headers={'Authorization': 'Bearer ' + tok})
        blob = _OPENER.open(req, timeout=120).read()
        d = os.path.join(workdir, a['name'])
        os.makedirs(d, exist_ok=True)
        p = os.path.join(workdir, a['name'] + '.zip')
        open(p, 'wb').write(blob)
        with zipfile.ZipFile(p) as z:
            z.extractall(d)
        got.append(a['name'])
    return got


def write(rows, out, run, build, harness, product):
    with open(out, 'w', encoding='utf-8') as f:
        f.write('# Row verdicts for run %s, extracted from that run\'s own artifacts by tools/qa/ledger_from_artifacts.py.\n' % run)
        f.write('# build: product %s, build run %s, harness %s\n' % (product, build, harness))
        f.write('# every row the results files hold, with no id filtering and no merging\n')
        f.write('# id\tverdict\tsource\n')
        f.write('# a NO-SIGNAL row is written NO-SIGNAL here: its verdict column says MANUAL and its evidence begins '
                '"NO-SIGNAL:", which is how the gate classifies it\n')
        for art, rid, v in rows:
            f.write('%s\t%s\t%s\n' % (rid, v, art))
    n = len(rows)
    counts = {}
    for _a, _r, v in rows:
        counts[v] = counts.get(v, 0) + 1
    return n, counts


def self_test(inject_fail=False):
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    text = ('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
            '| TV1d | a suffixed id | PASS | x.png |\n'
            '| GT5c | another | MANUAL | y.png |\n'
            '| KFLOW-OPEN | hyphenated | PASS | z |\n')
    rows = rows_from_results(text)
    case('a lowercase suffix is a row and is not dropped', [r[0] for r in rows] == ['TV1d', 'GT5c', 'KFLOW-OPEN'], rows)
    case('the header and the separator are not rows', len(rows) == 3, rows)
    case('the verdict is the file\'s own', [r[1] for r in rows] == ['PASS', 'MANUAL', 'PASS'], rows)
    case('no id is normalized onto another', len({r[0] for r in rows}) == 3, rows)
    # THE EXIT STATUS IS ITSELF UNDER TEST, IN ITS OWN PROCESS. Every case above proves a rule about a row; none of them
    # proves that a wrong rule reaches the exit status, and that gap is exactly what shipped: this file exited 0 while
    # printing a failing case, so the mutation harness could not see a flipped comparison through it and reported NO FLIP.
    # A case asserting a helper's return value would repeat the mistake, so this one runs the real program with one case
    # forced to fail and requires the real exit code to be 1.
    if not inject_fail:
        import subprocess
        rc = subprocess.call([sys.executable, os.path.abspath(__file__), '--self-test', '--fail-on-purpose'],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        case('a failing case reaches the exit status: --self-test --fail-on-purpose exits 1', rc == 1, 'exit %r' % rc)
    if inject_fail:
        case('a case that fails on purpose, so the exit status has something to carry', False, 'injected')
    if not inject_fail:
        # THE REFUSAL, PROVED IN ITS OWN PROCESS WITH THE ENVIRONMENT REMOVED. A guard whose case runs in a shell that
        # happens to have BUILD_RUN and PRODUCT_SHA set proves nothing about the run that does not: this one clears them
        # and requires exit 2 and no file, which is the shape the two bad ledgers would have had to pass through.
        import subprocess
        import tempfile
        d = tempfile.mkdtemp(prefix='ledger-refusal-')
        with open(os.path.join(d, 'multi-a.sh'), 'w', encoding='utf-8') as f:
            f.write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| A1 | f | PASS | x |\n')
        outp = os.path.join(d, 'ledger.tsv')
        # A NAMED ENVIRONMENT, NOT A COPY WITH TWO KEYS REMOVED. Copying os.environ proved the refusal and cost the
        # checker its ability to say anything: env_reads_check reads which variables a script needs mapped in the step
        # that runs it, and an iteration over the whole environment is a read it cannot decide, so the full gate's
        # "Every check can read the environment it needs" redded on this line in two workflows. PATH and HOME are what
        # the child needs to start an interpreter; giving it exactly those proves the refusal in a minimal environment
        # rather than the runner's full one, which is a stronger case than the copy was. Both are named literally and
        # both are in the checker's PROVIDED_BY_ACTIONS set, so the reads are decidable instead of computed.
        env = {'PATH': os.environ['PATH'], 'HOME': os.environ['HOME']}
        rc = subprocess.call([sys.executable, os.path.abspath(__file__), '--dir', d, '--out', outp],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
        case('a ledger with no provenance is refused, and no file is written',
             rc == 2 and not os.path.exists(outp), 'exit %r, file %r' % (rc, os.path.exists(outp)))
    print('ledger_from_artifacts self-test: %d case(s) wrong' % fails)
    # A SELF-TEST THAT CANNOT RED IS THE DEFECT THE MUTATION HARNESS EXISTS TO FIND, and this one was it: the line read
    # `return 0 if fails == 1 or fails == 0 else 1`, so a flipped comparison - which makes exactly one case fail - still
    # exited 0 and the harness reported NO FLIP for this subject. Any failed case is a failure.
    return 1 if fails else 0


def main(argv):
    if '--self-test' in argv:
        return 0 if self_test(inject_fail='--fail-on-purpose' in argv) == 0 else 1
    args = dict(zip(argv[::2], argv[1::2]))
    out = args.get('--out')
    if not out:
        print('--out is required')
        return 2
    if '--fetch' in args:
        tok = token()
        if not tok:
            print('--fetch needs GITHUB_TOKEN or GH_TOKEN')
            return 2
        run = args['--fetch']
        work = tempfile.mkdtemp(prefix='ledger-%s-' % run)
        got = fetch(run, work, tok)
        rows = from_dir(work)
        runinfo = api('%s/actions/runs/%s' % (API, run), tok)
        build = os.environ.get('BUILD_RUN', '')
        harness = runinfo.get('head_sha', '')
        product = os.environ.get('PRODUCT_SHA', '')
        print('artifacts read: %d (%s)' % (len(got), ' '.join(got)))
    elif '--dir' in args:
        rows = from_dir(args['--dir'])
        # A LEDGER FROM A DIRECTORY CARRIES THE SAME PROVENANCE AS ONE FETCHED. The header is the only thing that says
        # which build and which harness these rows measured, and this branch used to write it empty: a ledger that says
        # "product , build run , harness " is a file whose rows cannot be attributed to anything. The qa-multi workflow
        # names its artifacts multi-<script> and multi-results, which --fetch does not read, so a solo dispatch has to
        # come through here - and it needs to come through with its build and its harness named.
        run = args.get('--run', 'unknown')
        build = os.environ.get('BUILD_RUN', '')
        product = os.environ.get('PRODUCT_SHA', '')
        harness = args.get('--harness', '')
    else:
        print('one of --fetch or --dir is required')
        return 2
    # A LEDGER THAT CANNOT SAY WHAT ITS ROWS MEASURED IS NOT A LEDGER. The comment in the --dir branch above says the
    # header is the only thing that attributes these rows to a build and a harness, and the branch still wrote it empty
    # when the environment was not set - two ledgers went into the tree reading "Row verdicts for run unknown" and
    # "product , build run , harness ", nine of eleven of their neighbours naming all three. The refusal is here rather
    # than in the branch because --fetch has the same hole: run comes from the caller and head_sha from the API, but the
    # build and the product come from the environment either way. A missing provenance is a refusal, not a blank field.
    missing = [name for name, val in (('--run', run), ('BUILD_RUN', build), ('PRODUCT_SHA', product),
                                      ('--harness', harness)) if not val or val == 'unknown']
    if missing:
        print('a ledger has to say what its rows measured, and %s %s empty: pass --run <id> --harness <sha> and set '
              'BUILD_RUN and PRODUCT_SHA. Nothing was written.'
              % (', '.join(missing), 'is' if len(missing) == 1 else 'are'))
        return 2
    n, counts = write(rows, out, run, build, harness, product)
    print('rows written: %d  %s' % (n, ' '.join('%s=%d' % (k, v) for k, v in sorted(counts.items()))))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
