#!/usr/bin/env python3
"""A mutation rule whose only consumer is a JVM unit test.

WHY. rule_mutation exists so a mutation stops being a line-keyed patch that has to be re-cut whenever the product moves.
A rule still needs a leg, and control_legs_check refuses a declared rule that no leg applies - which is right, but it
leaves a real class of mutation with nowhere to go: the ones whose only honest consumer is a unit test. diagnostics
dispatch is the case in hand. The patch replaces Syntax.check's scope lookup with `return null`, and what notices is
DiagnosticsDispatchTest.aRealJsonFileGetsAJsonDiagnostic - a JVM test, not a row script. Without this leg type that
mutation stays a patch forever and the conversion just moves the problem.

THE THREE CONDITIONS, and each one is what stops the leg being theatre:

  1. IT RUNS A NAMED TEST, declared with the rule, not "the suite". A leg that runs everything and calls a red a success
     cannot say which mutation it measured, and a second red in the same run would be read as this one.
  2. IT ASSERTS BOTH DIRECTIONS IN ONE RUN: the named test passes on the tree without the mutation and fails on the tree
     with it. A leg that only shows the failing direction would pass for a test that was already red.
  3. AN ABSTENTION IS NOT A PASS. No JVM harness, a build failure, a missing class: the leg prints ABSTAIN and its
     reason and exits 3, which is neither green nor red. A leg that cannot run has measured nothing, and a green from it
     would be the silence this file exists to end.

Usage:
  unit_test_rule_leg.py --rule <name> --test <fully.qualified.TestClass>
  unit_test_rule_leg.py --self-test
"""
import argparse
import glob
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
RESULTS = os.path.join(ROOT, 'app', 'build', 'test-results', 'testDebugUnitTest')

sys.path.insert(0, HERE)
import rule_mutation as rm  # noqa: E402  (same directory, run as a script)

PASS, FAIL, ABSTAIN = 'pass', 'fail', 'abstain'


def _xml_for(test):
    """The JUnit result file for one class, or None. Named, so a second class's red cannot be read as this one's."""
    simple = test.rsplit('.', 1)[-1]
    hits = glob.glob(os.path.join(RESULTS, 'TEST-*%s.xml' % simple))
    return hits[0] if len(hits) == 1 else None


def run_test(test, gradle='gradle'):
    """Run one named test class. Returns (PASS|FAIL|ABSTAIN, sentence).

    The XML, not the exit code: gradle exits non-zero for a compile error, a missing SDK and a failing assertion alike,
    and only the first two are abstentions.
    """
    if not os.path.isdir(os.path.join(ROOT, 'app')):
        return ABSTAIN, 'no app/ module under %s, so there is no JVM harness here' % ROOT
    for stale in glob.glob(os.path.join(RESULTS, 'TEST-*%s.xml' % test.rsplit('.', 1)[-1])):
        os.remove(stale)
    try:
        p = subprocess.run([gradle, ':app:testDebugUnitTest', '--tests', test, '--console=plain'],
                           cwd=ROOT, capture_output=True, text=True, timeout=3600)
    except (OSError, subprocess.TimeoutExpired) as e:
        return ABSTAIN, 'the test run could not start: %s' % e
    path = _xml_for(test)
    if path is None:
        tail = (p.stderr or p.stdout or '').strip().splitlines()[-1:] or ['no output']
        return ABSTAIN, 'no JUnit result for %s was written (%s), so the run did not reach the test' % (test, tail[0])
    try:
        suite = ET.parse(path).getroot()
    except ET.ParseError as e:
        return ABSTAIN, 'the JUnit result for %s could not be read: %s' % (test, e)
    tests = int(suite.get('tests', '0'))
    bad = int(suite.get('failures', '0')) + int(suite.get('errors', '0'))
    if not tests:
        return ABSTAIN, 'the JUnit result for %s holds no test, so nothing was measured' % test
    if bad:
        return FAIL, '%d of %d test(s) in %s failed' % (bad, tests, test)
    return PASS, 'all %d test(s) in %s passed' % (tests, test)


def leg(rule, test, runner=run_test, applier=None, restorer=None):
    """The two-direction assertion. Returns (exit code, lines). Split out so the self-test drives it without a JVM."""
    applier = applier or (lambda name: rm.apply_rule(name))
    restorer = restorer or (lambda: rm.restore())
    lines = []
    state, why = runner(test)
    lines.append('clean tree:   %-7s %s' % (state, why))
    if state == ABSTAIN:
        lines.append('ABSTAIN: %s - nothing was measured' % why)
        return 3, lines
    if state != PASS:
        lines.append('RED: the named test is already red on the tree without the mutation, so a red under it would '
                     'prove nothing')
        return 1, lines
    try:
        applied = applier(rule)
        if applied is not None:
            lines.append('rule %r: %s' % (rule, applied))
        state, why = runner(test)
    finally:
        restorer()
    lines.append('mutated tree: %-7s %s' % (state, why))
    if state == ABSTAIN:
        lines.append('ABSTAIN: %s - nothing was measured' % why)
        return 3, lines
    if state != FAIL:
        lines.append('RED: the named test still passes under the mutation, so the rule has no consumer in it')
        return 1, lines
    lines.append('unit test rule leg: %s reds %s and passes without it' % (rule, test))
    return 0, lines


def self_test():
    ok = fail = 0

    def ck(name, want, got):
        nonlocal ok, fail
        if want == got:
            print('  ok   %s (%s)' % (name, got))
            ok += 1
        else:
            print('  FAIL %s (want %s, got %s)' % (name, want, got))
            fail += 1

    def runner(*states):
        queue = list(states)

        def r(_test):
            return queue.pop(0)
        return r

    def boom(_name):
        raise AssertionError('apply must not run when the clean tree is not green')

    def applied(_name):
        return '1 line(s) in 1 file(s)'

    ck('clean pass and mutated fail is the leg', 0,
       leg('r', 't.X', runner((PASS, 'ok'), (FAIL, 'red')), applied, lambda: None)[0])
    ck('a test already red without the mutation is a red', 1,
       leg('r', 't.X', runner((FAIL, 'red')), boom, lambda: None)[0])
    ck('a test that still passes under the mutation is a red', 1,
       leg('r', 't.X', runner((PASS, 'ok'), (PASS, 'ok')), applied, lambda: None)[0])
    ck('no harness is an abstention, not a pass', 3,
       leg('r', 't.X', runner((ABSTAIN, 'no JVM')), boom, lambda: None)[0])
    ck('an abstention under the mutation is an abstention', 3,
       leg('r', 't.X', runner((PASS, 'ok'), (ABSTAIN, 'build failed')), applied, lambda: None)[0])
    # THE RESTORE RUNS EVEN WHEN THE MUTATED RUN BLOWS UP, or the tree is left mutated.
    restored = []
    calls = {'n': 0}

    def exploding(_test):
        calls['n'] += 1
        if calls['n'] == 1:
            return PASS, 'ok'
        raise RuntimeError('runner died')
    try:
        leg('r', 't.X', exploding, applied, lambda: restored.append(1))
    except RuntimeError:
        pass
    ck('the tree is restored when the mutated run raises', [1], restored)
    print('unit_test_rule_leg self-test: %d ok, %d wrong' % (ok, fail))
    return 0 if not fail else 2


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--rule', help='the rule name, as mutation_rules.txt declares it')
    ap.add_argument('--test', help='the fully qualified JUnit class the rule has to red')
    ap.add_argument('--gradle', default='gradle')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.rule or not a.test:
        ap.error('both --rule and --test are required')
    code, lines = leg(a.rule, a.test, lambda t: run_test(t, a.gradle))
    for line in lines:
        print(line)
    return code


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
