#!/usr/bin/env python3
"""Strict result checks shared by the live/absent Kotlin device arms."""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

from ledger_collect import parse_rows


def diagnostic(xml):
    # The Problems row must be an error at fixture line 2, not an unrelated stdlib error,
    # an install toast, a plain source line or an old row from another file.
    root = ET.fromstring(xml)
    return any(re.search(r'^E 2:\d+\s+.*Type mismatch', node.get('text', ''), re.I)
               for node in root.iter('node'))


def rows_of(results):
    """id -> [(verdict, cls, evidence)] through the one table reader in the tree.

    The dict this replaces keyed on the id and kept whichever row was written last, so a table carrying an id twice
    judged the second row and dropped the first - and f19_pair_rows.sh writes two rows under one id on purpose, so
    "last wins" is not a safe default anywhere in this repo. It also read the verdict by position, so a pipe inside
    a feature cell shifted the columns: on the table below the old reader takes the feature cell as the verdict and
    the verdict as the evidence, which turns a FAIL into "the arm passed" and a red into a wrong reason.
    parse_rows finds the verdict by value and returns every row, so neither shape can move it.
    """
    out = {}
    for row, verdict, cls, evidence in parse_rows(results):
        out.setdefault(row, []).append((verdict, cls, evidence))
    return out


def one(rows, rid):
    """The single row for rid. Two rows under one id do not say which one this arm should judge, so it refuses."""
    got = rows.get(rid, [])
    assert len(got) == 1, '%s appears %d time(s) in the table; the arm needs exactly one row to judge' % (rid, len(got))
    return got[0]


def arm(mode, results, before, after, appcheck='unknown'):
    rows = rows_of(results)
    # Named, not indexed: (verdict, cls, evidence) is a triple, and reading the evidence out of [1] is how this
    # function first read the class instead and called a correct FAIL a wrong failure.
    pre_verdict, _pre_cls, _pre_ev = one(rows, 'R12-KT-PRE')
    def_verdict, _def_cls, def_ev = one(rows, 'R12-KT-DEF')
    diag_verdict, _diag_cls, diag_ev = one(rows, 'R12-KT-DIAG')
    assert pre_verdict == 'PASS', 'prerequisite failure is not control evidence'
    if mode == 'live':
        # The counter's control comes first: until it is proved to move, an empty launches log cannot say whether the
        # app skipped the server or the file was never written, so nothing downstream can be read as a product red.
        ctl_verdict, _ctl_cls, ctl_ev = one(rows, 'R12-KT-CTL')
        assert ctl_verdict == 'PASS', ('the launch counter is unproven (%s): an empty launches log cannot say the app '
                                       'skipped the server, so the feature rows are NO-SIGNAL' % ctl_ev.strip()[:200])
        # Then the launch count, because it decides what the two rows even mean: with no launch there was no server for F12 or Problems
        # to ask, and the rows are NO-SIGNAL in the results file. Blaming "both feature assertions" here would report a
        # product red for a leg that never reached the product (run 48363730508).
        # The counter is proved to move, so a log that did not grow is a statement about the app rather than the fixture.
        # Which statement turns on the app's own check (RemoteLsp.kt:40): when that prints KP_OK the app had everything
        # it needed and never asked, so the two rows are product reds. Run 48372199307 wrote its counter as FAIL ("app
        # not running") and this verdict then called a proven counter unproven, while its rows already said NO-SIGNAL.
        if after <= before:
            if appcheck == 'KP_OK':
                raise AssertionError('the app never asked the Kotlin server to start (launches %d->%d): the counter is '
                                     'proven to move and the app\'s own check prints KP_OK, so the definition and '
                                     'diagnostic rows are product reds, not NO-SIGNAL' % (before, after))
            raise AssertionError('live arm never launched a Kotlin server (launches %d->%d) and its own check prints %s, '
                                 'so the leg never offered it one: the rows are NO-SIGNAL'
                                 % (before, after, appcheck or 'nothing'))
        assert def_verdict == diag_verdict == 'PASS', ('live server must pass both feature assertions '
                                                       '(DEF=%s DIAG=%s, launches %d->%d)'
                                                       % (def_verdict, diag_verdict, before, after))
        return 'GREEN: live definition and diagnostic returned'
    assert mode in ('absent-before', 'absent-after'), 'unknown arm'
    assert before == after, 'absent arm unexpectedly launched a Kotlin server'
    assert def_verdict == diag_verdict == 'FAIL', 'absent arm passed, stale-result false green'
    assert 'No definition returned:' in def_ev, 'wrong definition failure'
    assert 'No Kotlin diagnostic returned:' in diag_ev, 'wrong diagnostic failure'
    assert not any(x in def_ev + diag_ev for x in ('app not running', 'crash in logcat')), 'crash is not the intended red'
    return 'EXPECTED RED: No definition returned; No Kotlin diagnostic returned (prerequisites passed, no server launch)'


if __name__ == '__main__':
    if sys.argv[1] == 'diagnostic':
        sys.exit(0 if diagnostic(Path(sys.argv[2]).read_text()) else 1)
    try:
        print(arm(sys.argv[2], Path(sys.argv[3]).read_text(), int(sys.argv[4]), int(sys.argv[5]),
                  sys.argv[6] if len(sys.argv) > 6 else 'unknown'))
    except AssertionError as exc:
        print('CONTROL FAILURE:', exc)
        sys.exit(1)
