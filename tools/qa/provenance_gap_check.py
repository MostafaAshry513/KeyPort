#!/usr/bin/env python3
"""Which row scripts write a ledger that cannot say which build it measured.

WHY THIS EXISTS
    tools/qa/lib/provenance.inc.sh exists for exactly this and says so in its own header: on 2026-12-13 a nine-row
    certificate had to be checked against sixteen artifacts forwarded by hand, because none of the four ledgers named the
    product sha or the build run. The helper writes one line at the top of a ledger - "Tested build: product <sha>, build
    run <id>, harness <sha>, run <id>" - and names a missing QA_PRODUCT_SHA as a gap instead of leaving it blank.

    The helper only helps the scripts that source it. On 2026-12-16 the tree has 72 scripts under tools/qa that emit rows
    and 10 that source it, so 62 row scripts can only ever produce a ledger whose reader cannot tell which apk was on the
    device. That is the "an absent input read as a pass" shape one level above the rows: the row is complete and the
    identity of its subject is missing.

WHY THE POPULATION IS THE SCRIPT AND NOT THE WORKFLOW
    A first version asked the workflow instead, and it misnamed nineteen jobs: a row script named as an ARGUMENT to
    row_population_check.py --script, or in a shard's EXPECTED list, or in a JSON map, is not an invocation, and the jobs
    that really run rows do it through a shared runner the run line never names. A grep for a script name cannot tell a
    mention from a call, so this check reads the one thing it can read without ambiguity: whether the row-emitting script
    sources the helper.

WHAT IT REFUSES
    A script under tools/qa that emits rows (calls res/resn/resm) and does not source lib/provenance.inc.sh.

    REPORT-ONLY by default: the 62 are existing debt, and a red that means "work in progress" is a red people learn to
    ignore. --fail makes it a gate, which is main's call after the freeze; the value of gating is that a NEW row script
    cannot land without it.

USAGE
    tools/qa/provenance_gap_check.py             list the row scripts that cannot name their build (exit 0)
    tools/qa/provenance_gap_check.py --fail      exit 1 when any exists
    tools/qa/provenance_gap_check.py --self-test prove it reds on each shape
"""
import glob
import os
import re
import sys

EMITS = re.compile(r'^\s*res(?:n|m)?\s+[A-Z0-9"\']', re.M)
HELPER = 'provenance.inc.sh'


def gaps(root='.'):
    """Sorted [(script, emits_rows)] for row-emitting scripts that never source the provenance helper."""
    out = []
    for p in sorted(glob.glob(os.path.join(root, 'tools', 'qa', '*.sh'))):
        try:
            body = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if not EMITS.search(body):
            continue
        # A COMPARISON, NOT `in`, SO THE HARNESS CAN BREAK IT. mutation_harness flips comparisons, and a membership test
        # is not one it can invert: the check would be carried as unbreakable debt and a reader could not tell whether
        # it measures anything. `count(HELPER) > 0` is the same predicate in a form that inverts, and the self-test's
        # three fixtures catch the inverted version.
        if body.count(HELPER) > 0:
            continue
        out.append(os.path.basename(p))
    return out


def report(names):
    for n in names:
        print('tools/qa/%s: emits rows and never sources lib/%s, so its ledger cannot name the build it measured'
              % (n, HELPER))
    print('provenance: %d row script(s) cannot name their build' % len(names))


def _fixtures():
    row = '#!/bin/sh\nres F00-X "a row" 1 "evidence"\n'
    return {
        'sources': (row + '. "$(dirname "$0")/lib/provenance.inc.sh"\n', 0),
        'silent': (row, 1),
        'not_a_row_script': ('#!/bin/sh\necho hi\n', 0),
    }


def self_test():
    import shutil
    import tempfile
    fails = 0
    for name, (body, want) in _fixtures().items():
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, 'tools', 'qa'))
            open(os.path.join(d, 'tools', 'qa', 'x_rows.sh'), 'w').write(body)
            got = len(gaps(d))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    print('provenance gap self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv[1:]:
        return self_test()
    names = gaps('.')
    report(names)
    return 1 if ('--fail' in argv[1:] and names) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
