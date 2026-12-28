#!/usr/bin/env python3
"""A FAILING UNIT TEST HAS TO BE ABLE TO RED THE JOB IT RAN IN.

WHY. build.yml runs `gradle :app:testDebugUnitTest` with continue-on-error: true, so a failing test left the job
green and the only place the failure existed was app/build/test-results/testDebugUnitTest/TEST-<class>.xml, which
nobody opens on a green job. The step above it had to be allowed to continue - the census and treatment steps after
it read that XML and must still run when the suite reds, or a red loses its diagnosis - but a step that cannot fail
means "the gate is green" said less than everyone reading it believed.

WHAT THIS IS. The verdict step. It reads the XML the suite wrote, prints what it found per class, and exits non-zero
when a test failed or errored. The step above keeps continue-on-error and this one does not, so the job's colour is
decided by the test results rather than by whether gradle could finish.

THREE ANSWERS, NOT TWO, because a suite that did not run is not a suite that passed:
  0  every test passed
  1  a test failed or errored, and every one is named with its class and method
  2  no test XML at all - the suite did not run, so there is nothing to call green

USAGE  junit_verdict.py [--dir DIR] [--quiet] [--self-test]
"""
import argparse
import glob
import os
import sys
import tempfile
import xml.etree.ElementTree as ET


def read_results(directory):
    """[(path, tests, failures, errors, skipped, [(classname, name, kind, message)])] for every TEST-*.xml."""
    out = []
    for path in sorted(glob.glob(os.path.join(directory, 'TEST-*.xml'))):
        try:
            root = ET.parse(path).getroot()
        except ET.ParseError as exc:
            out.append((path, 0, 0, 1, 0, [('<file>', os.path.basename(path), 'unparseable', str(exc))]))
            continue
        bad = []
        tests = 0
        skipped = 0
        for tc in root.iter('testcase'):
            tests += 1
            if tc.find('skipped') is not None:
                skipped += 1
            for kind in ('failure', 'error'):
                node = tc.find(kind)
                if node is not None:
                    msg = (node.get('message') or node.text or '').strip().split('\n')[0][:160]
                    bad.append((tc.get('classname') or root.get('name') or '?', tc.get('name') or '?', kind, msg))
        # A CLASS THAT DIED BEFORE ITS FIRST TEST WRITES A SUITE-LEVEL FAILURE AND NO TESTCASE. Counting only
        # testcases would call that class clean, which is the one shape where the XML has a failure and no test.
        for kind in ('failure', 'error'):
            node = root.find(kind)
            if node is not None:
                msg = (node.get('message') or node.text or '').strip().split('\n')[0][:160]
                bad.append((root.get('name') or os.path.basename(path), '<suite>', kind, msg))
        failures = sum(1 for b in bad if b[2] == 'failure')
        errors = sum(1 for b in bad if b[2] != 'failure')
        out.append((path, tests, failures, errors, skipped, bad))
    return out


def verdict(directory, quiet=False):
    results = read_results(directory)
    if not results:
        print('UNIT TESTS NOT CHECKABLE: no TEST-*.xml under %s, so the suite did not run and nothing here is a pass.'
              % directory)
        return 2
    tests = sum(r[1] for r in results)
    failures = sum(r[2] for r in results)
    errors = sum(r[3] for r in results)
    skipped = sum(r[4] for r in results)
    if not quiet:
        for path, t, f, e, s, _bad in results:
            cls = os.path.basename(path)[len('TEST-'):-len('.xml')]
            print('%-52s %4d test(s)  %3d failure(s)  %3d error(s)  %3d skipped' % (cls, t, f, e, s))
    print('unit tests: %d class file(s), %d test(s), %d failure(s), %d error(s), %d skipped'
          % (len(results), tests, failures, errors, skipped))
    bad = [b for r in results for b in r[5]]
    for cls, name, kind, msg in bad:
        print('  %s  %s#%s  %s' % (kind.upper(), cls, name, msg or '(no message)'))
    if failures or errors:
        print('unit tests: RED - %d failure(s) and %d error(s); the job is red because the tests are, not because a '
              'step was allowed to continue' % (failures, errors))
        return 1
    if tests == 0:
        # AN EMPTY SUITE IS NOT A GREEN SUITE. Every file parsed, no testcase in any of them: that is a filter that
        # matched nothing, and a zero printed as a pass is the shape this whole file exists to refuse.
        print('unit tests: NOT CHECKABLE - the XML exists and holds no testcase, so nothing ran')
        return 2
    print('unit tests: green - %d test(s) passed' % (tests - skipped))
    return 0


def _write(path, suite_name, cases):
    """cases: [(classname, name, kind)] where kind is 'pass', 'failure', 'error' or 'skipped'."""
    body = ['<?xml version="1.0" encoding="UTF-8"?>',
            '<testsuite name="%s" tests="%d" failures="%d" errors="%d" skipped="%d">'
            % (suite_name, len(cases),
               sum(1 for c in cases if c[2] == 'failure'),
               sum(1 for c in cases if c[2] == 'error'),
               sum(1 for c in cases if c[2] == 'skipped'))]
    for cls, name, kind in cases:
        body.append('  <testcase classname="%s" name="%s">' % (cls, name))
        if kind == 'failure':
            body.append('    <failure message="expected true but was false">trace</failure>')
        elif kind == 'error':
            body.append('    <error message="NullPointerException at KpEditor.kt:234">trace</error>')
        elif kind == 'skipped':
            body.append('    <skipped/>')
        body.append('  </testcase>')
    body.append('</testsuite>')
    with open(path, 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(body) + '\n')


def self_test():
    fails = 0

    def case(name, ok):
        nonlocal fails
        print(('  ok   ' if ok else '  FAIL ') + name)
        fails += 0 if ok else 1

    d = tempfile.mkdtemp()
    clean = os.path.join(d, 'clean')
    os.makedirs(clean)
    _write(os.path.join(clean, 'TEST-A.xml'), 'A', [('a.A', 'one', 'pass'), ('a.A', 'two', 'pass')])
    red = os.path.join(d, 'red')
    os.makedirs(red)
    _write(os.path.join(red, 'TEST-B.xml'), 'B', [('b.B', 'fine', 'pass'), ('b.B', 'broken', 'failure')])
    err = os.path.join(d, 'err')
    os.makedirs(err)
    _write(os.path.join(err, 'TEST-C.xml'), 'C', [('c.C', 'explodes', 'error')])
    empty = os.path.join(d, 'empty')
    os.makedirs(empty)
    _write(os.path.join(empty, 'TEST-D.xml'), 'D', [])
    none = os.path.join(d, 'none')
    os.makedirs(none)
    unparseable = os.path.join(d, 'bad')
    os.makedirs(unparseable)
    open(os.path.join(unparseable, 'TEST-E.xml'), 'w').write('<testsuite><oops>')

    case('a suite where every test passed is green', verdict(clean, quiet=True) == 0)
    case('one failing test reds it', verdict(red, quiet=True) == 1)
    case('an error reds it as an error, not a skip', verdict(err, quiet=True) == 1)
    case('an XML with no testcase is not a green suite', verdict(empty, quiet=True) == 2)
    case('no XML at all is not a green suite', verdict(none, quiet=True) == 2)
    case('an unparseable XML is red, not silently skipped', verdict(unparseable, quiet=True) == 1)
    # THE NAME IS THE POINT: a red that does not say which test is a red somebody re-runs to find out.
    bad = [b for r in read_results(red) for b in r[5]]
    case('the failing test is named by class and method',
         bad and bad[0][0] == 'b.B' and bad[0][1] == 'broken' and bad[0][2] == 'failure')
    return 1 if fails else 0


WORKFLOW = os.path.join('.github', 'workflows', 'build.yml')


def workflow_wiring(path=WORKFLOW):
    """The step that runs this file has to exist, cannot be told to continue, and has to run on the failing path.

    WHY THIS IS A SUBJECT AND THE VERDICT ITSELF IS NOT. The verdict needs a suite that has run, so on a host there is
    nothing for it to judge; what a host CAN judge is the wiring that decides whether a failing test ever reaches the
    job. Three conditions, each one a way the old build.yml would have failed this check: the step exists at all, it
    does not carry continue-on-error, and it runs with if: always() so it also runs when the suite it judges failed.
    """
    problems = []
    if not os.path.exists(path):
        return ['%s is not in the tree' % path]
    lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
    starts = [i for i, ln in enumerate(lines) if ln.lstrip().startswith('- name:')]
    hit = None
    for i in starts:
        end = next((j for j in starts if j > i), len(lines))
        if 'junit_verdict.py' in '\n'.join(lines[i:end]):
            hit = (i, end)
            break
    if hit is None:
        return ['no step in %s runs junit_verdict.py, so nothing decides the job on a failing test' % path]
    i, end = hit
    block = lines[i:end]
    if any('continue-on-error' in ln for ln in block):
        problems.append('the verdict step carries continue-on-error, so a failing test cannot red the job')
    if not any(ln.strip() == 'if: always()' for ln in block):
        problems.append('the verdict step has no "if: always()", so it is skipped on the run where the suite failed')
    # THE STEP IT JUDGES HAS TO EXIST AND HAS TO BE THE UNIT TESTS, or this step is judging nothing.
    if not any('testDebugUnitTest' in ln for ln in lines):
        problems.append('no step in %s runs the unit tests, so the verdict has no suite to read' % path)
    return problems


def gate():
    """What the host gate runs: the self-test cases, then the wiring this file depends on."""
    rc = self_test()
    problems = workflow_wiring()
    for why in problems:
        print('  FAIL ' + why)
    print('junit verdict gate: self-test %s, wiring %s'
          % ('clean' if rc == 0 else 'RED', 'clean' if not problems else '%d problem(s)' % len(problems)))
    return 0 if (rc == 0 and not problems) else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir', default='app/build/test-results/testDebugUnitTest')
    ap.add_argument('--quiet', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--gate', action='store_true',
                    help='the self-test cases plus the build.yml wiring that decides whether a red reaches the job')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if a.gate:
        return gate()
    return verdict(a.dir, quiet=a.quiet)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
