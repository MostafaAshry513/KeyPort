#!/usr/bin/env python3
"""A self-test may not write the file it is judged against, and one of them did.

WHY THIS EXISTS
    cell_form_check.py's first self-test closed the real tools/qa/cell_form_baseline.txt with 'w' to prove that an
    empty baseline lists nothing. It passed, and it also erased the list: a check whose self-test truncates its own
    baseline can never red, because every violation it should report is one it deleted a moment earlier. That was
    caught by reading the code, which is not a mechanism. This is the mechanism: every checker that has a baseline
    gets its self-test run with every baseline file hashed before and after, and a single changed byte is a red.

WHAT IT PROVES, AND WHAT IT DOES NOT
    It proves that running a checker's self-test leaves every baseline file on this tree byte-identical. It does not
    judge the self-test itself - a self-test that fails for its own reasons is that checker's business and host_all
    already runs it - and it does not prove a checker cannot write its baseline during a normal run, because a normal
    run is what writes one on purpose. The subject is the self-test.

THE POPULATION STATES ITSELF
    The checkers are discovered, not listed: every *.py in this directory whose source mentions a baseline and accepts
    --self-test is exercised, so a new checker is covered the night it lands instead of the night someone remembers to
    add it. The watched files are discovered the same way (*baseline*.txt and *.baseline*.json), and the summary prints
    how many of each it actually exercised, because a guard that silently looked at nothing is the defect it exists to
    catch.

USAGE
    baseline_write_check.py [--self-test] [--verbose]
"""
import glob
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TIMEOUT = 120


def watched(dirpath):
    out = []
    for pat in ('*baseline*.txt', '*baseline*.json'):
        out += sorted(glob.glob(os.path.join(dirpath, pat)))
    return out


def targets(dirpath):
    """Checkers whose source mentions a baseline and that accept --self-test - discovered, never listed."""
    out = []
    for p in sorted(glob.glob(os.path.join(dirpath, '*.py'))):
        if os.path.abspath(p) == os.path.abspath(__file__):
            continue
        try:
            src = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if 'baseline' in src.lower() and '--self-test' in src:
            out.append(p)
    return out


def digest(paths):
    out = {}
    for p in paths:
        try:
            out[p] = hashlib.sha256(open(p, 'rb').read()).hexdigest()
        except OSError:
            out[p] = 'UNREADABLE'
    return out


def baseline_moved(before, after, watch):
    """The watched baselines whose bytes differ between two digests - the one decision the verdict turns on.

    Per file and not `after != before`: a checker may rewrite a baseline and put it back, and what this check reports is
    the file that moved. A named helper with a comparison inside it, so the mutation harness can invert it - inverted, it
    reports every watched file as moved and this subject reds, which is how the check is shown to be able to fail.
    """
    return [w for w in watch if after.get(w) != before.get(w)]


def run(dirpath=HERE, py=sys.executable, timeout=TIMEOUT):
    """(watched, targets, changed, not_exercised) - changed is [(checker, [baseline files])]."""
    watch = watched(dirpath)
    tg = targets(dirpath)
    before = digest(watch)
    changed, not_exercised = [], []
    for t in tg:
        name = os.path.basename(t)
        try:
            subprocess.run([py, name, '--self-test'], cwd=dirpath, capture_output=True, text=True,
                           timeout=timeout)
        except subprocess.TimeoutExpired:
            not_exercised.append((name, 'timed out after %ds' % timeout))
        after = digest(watch)
        diff = baseline_moved(before, after, watch)
        if diff:
            changed.append((name, [os.path.basename(d) for d in diff]))
        before = after
    return watch, tg, changed, not_exercised


def main(argv):
    if '--self-test' in argv:
        return self_test()
    watch, tg, changed, not_exercised = run()
    print('baseline write: %d checker(s) with a self-test that mentions a baseline, %d baseline file(s) watched, '
          '%d changed' % (len(tg), len(watch), len(changed)))
    for name, files in changed:
        print('  SELF-TEST WROTE ITS BASELINE  %-36s %s' % (name, ', '.join(files)))
    for name, why in not_exercised:
        print('  NOT EXERCISED  %-36s %s' % (name, why))
    if '--verbose' in argv:
        for w in watch:
            print('  watched  %s' % os.path.basename(w))
        for t in tg:
            print('  exercised  %s' % os.path.basename(t))
    return 1 if changed else 0


def self_test():
    """Both answers, on a fixture: a self-test that writes a baseline reds, one that does not stays quiet."""
    import tempfile
    d = tempfile.mkdtemp(prefix='baseline-write-')
    open(os.path.join(d, 'fixture_baseline.txt'), 'w').write('one\ntwo\n')
    open(os.path.join(d, 'writes_it.py'), 'w').write(
        "import os, sys\nHERE = os.path.dirname(os.path.abspath(__file__))\n"
        "BASELINE = os.path.join(HERE, 'fixture_baseline.txt')\n"
        "if '--self-test' in sys.argv:\n"
        "    open(BASELINE, 'w').close()\n"
        "    sys.exit(0)\n")
    open(os.path.join(d, 'leaves_it.py'), 'w').write(
        "import sys\n"
        "if '--self-test' in sys.argv:\n"
        "    sys.exit(0)\n")
    open(os.path.join(d, 'no_self_test.py'), 'w').write(
        "BASELINE = 'fixture_baseline.txt'\n")
    watch, tg, changed, not_exercised = run(dirpath=d, timeout=30)
    names = [n for n, _f in changed]
    cases = [
        ('a self-test that truncates its baseline is caught', int('writes_it.py' in names), 1),
        ('a self-test that writes nothing is not accused', int('leaves_it.py' in names), 0),
        ('a checker with no self-test is not exercised', int(any(os.path.basename(t) == 'no_self_test.py' for t in tg)), 0),
        ('the baseline file is watched', int(any(os.path.basename(w) == 'fixture_baseline.txt' for w in watch)), 1),
        ('the guard reds on the fixture', int(bool(changed)), 1),
        ('nothing is reported as not exercised', len(not_exercised), 0),
    ]
    failed = 0
    for name, got, want in cases:
        ok = got == want
        print('%-58s got %-3s want %-3s %s' % (name, got, want, 'ok' if ok else 'RED'))
        failed += 0 if ok else 1
    # The real baseline files must be untouched by this self-test: it writes only under its own temp directory.
    # THE COMPARISON IS READ ONCE AND BOTH THE LABEL AND THE COUNT USE IT. Written twice, mutation_harness flipped the
    # one inside the print - which changes what the file SAYS and not what it counts - and called the case silent.
    outside = os.path.abspath(d) != os.path.abspath(HERE)
    print('%-58s %s' % ('the fixture ran outside tools/qa', 'ok' if outside else 'RED'))
    failed += 0 if outside else 1
    print('baseline write self-test: %d case(s) failed' % failed)
    return 0 if failed == 0 else 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
