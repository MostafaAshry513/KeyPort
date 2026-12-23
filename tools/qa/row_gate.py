#!/usr/bin/env python3
"""A job's ledger decides the job's colour: rows were measured, and none of them failed.

WHY THIS EXISTS
  A row script exits 0 on a FAIL row by design - exit_gate_lint enforces that the verdict belongs to the row,
  not to the script's exit status - so a workflow job whose steps are the row run, the population check and
  the summary is green over a red ledger. That is not a hypothesis: run 51096543916 called job f16 (id
  157780145033) success while f16-out/results.md carried four FAIL rows, and seventeen jobs in qa-rows.yml
  were in exactly that shape. The population check cannot cover it either, because a FAIL row is a row: the
  ids match and the count matches while the verdict is red.

  qa-multi.yml gates every matrix arm on its own ledger, and termprobe carries two inline gates written from
  it. Those two files were therefore measuring by different rules, and a row that could colour a qa-multi run
  could not colour a qa-rows run. This file is that gate, once, for the producers that had none.

WHAT IT REFUSES (four events, four sentences, and none of them is a pass)
  no ledger at all            the row run never wrote one, so nothing was measured           exit 2
  a ledger with no data row   the header and nothing else, so the arm stopped early          exit 1
  any FAIL row                the rows' verdict is the job's verdict                         exit 1
  zero PASS rows              every row refused or was manual, so nothing was proven        exit 1

WHAT IT DOES NOT DO
  It is not the population check: row_population_check.py compares the declared ids to the ledger's ids and
  still runs beside this. It does not judge one row's meaning - the row's own Result cell is the verdict, and
  this reads it exactly as qa-multi's row gate and termprobe's two steps read it, so a ledger this passes is
  a ledger they pass too.

  DATA ROWS, NOT LINES. '^| ' also counts the header and its separator, so an arm that stopped inside its
  first leg read as "2 row lines, 0 FAIL" and went green. The counts here are over data rows only.

USAGE
  python3 tools/qa/row_gate.py LEDGER [--job NAME]   the gate, as a workflow step calls it
  python3 tools/qa/row_gate.py --self-test           prove it refuses a ledger with an artificial FAIL
Exit 0 green, 1 a refused ledger, 2 no ledger, 3 the self-test did not behave.
"""
import os
import re
import sys
import tempfile

HEADER = re.compile(r'^\|\s*Step\s*\|')
SEPARATOR = re.compile(r'^\|\s*---')


def data_rows(text):
    """The ledger's data rows: the '| ' lines minus the header and its separator."""
    return [l for l in text.splitlines() if l.startswith('| ') and not HEADER.match(l) and not SEPARATOR.match(l)]


def count(rows, verdict):
    """Rows whose Result cell is exactly this verdict - not a row whose evidence mentions the word."""
    return sum(1 for r in rows if ('| %s |' % verdict) in r)


def gate(ledger, job=None):
    """(exit code, the lines to print). One call, so the self-test judges the same path the workflow runs."""
    label = job or os.path.basename(os.path.dirname(ledger)) or ledger
    if not os.path.exists(ledger):
        return 2, ['%s: the ledger was never written, so nothing was measured' % label]
    try:
        text = open(ledger, encoding='utf-8', errors='replace').read()
    except OSError as e:
        return 2, ['%s: the ledger could not be read (%s), so nothing was measured' % (label, e)]
    rows = data_rows(text)
    passes, fails = count(rows, 'PASS'), count(rows, 'FAIL')
    nosig = count(rows, 'NO-SIGNAL')
    out = ['%s: %d row(s), %d PASS, %d NO-SIGNAL, %d FAIL in %s' % (label, len(rows), passes, nosig, fails, ledger)]
    if len(rows) == 0:
        out.append('the arm stopped before it wrote any row: %s carries its header and nothing else, so this job '
                   'measured nothing' % ledger)
        return 1, out
    if fails != 0:
        out.extend(r for r in rows if '| FAIL |' in r)
        out.append('this job is red because its rows are red')
        return 1, out
    if passes == 0:
        out.extend(rows)
        out.append('0 PASS row(s): every row in this ledger measured nothing')
        return 1, out
    return 0, out


LEDGER_HEAD = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'


def _row(step, verdict, evidence='ran on the pinned APK'):
    return '| %s | a feature | %s | %s |\n' % (step, verdict, evidence)


def self_test():
    """The cases, and the middle two are the ones that matter: a gate that cannot go red is not a gate.

    Every case runs the real gate() the workflow calls - no second implementation of the verdict - against a
    ledger written here. The FAIL case is an artificial FAIL row in an otherwise green ledger, which is the
    one thing this file exists to refuse; the PASS case proves the refusal is the row's and not the file's.
    """
    tmp = tempfile.mkdtemp()
    cases = [
        # name, ledger text or None for "no file", expected exit, a phrase the output must carry
        ('a ledger with an artificial FAIL row',
         LEDGER_HEAD + _row('F16-A', 'PASS') + _row('F16-B', 'FAIL', 'the preview drew nothing'),
         1, 'this job is red because its rows are red'),
        ('a ledger of PASS rows',
         LEDGER_HEAD + _row('F16-A', 'PASS') + _row('F16-B', 'PASS'),
         0, '2 row(s), 2 PASS'),
        ('the header and nothing else',
         LEDGER_HEAD,
         1, 'carries its header and nothing else'),
        ('rows that all refused',
         LEDGER_HEAD + _row('F16-A', 'NO-SIGNAL') + _row('F16-B', 'NO-SIGNAL'),
         1, '0 PASS row(s)'),
        ('rows a person has to judge',
         LEDGER_HEAD + _row('F16-A', 'MANUAL'),
         1, '0 PASS row(s)'),
        ('no ledger at all', None, 2, 'the ledger was never written'),
        # THE COUNT IS THE RESULT CELL, NOT THE WORD. A row whose evidence says the app failed earlier is a PASS
        # row, and a gate that greps the whole line for FAIL turns a green ledger red - the same defect one column
        # over. The evidence here carries the word FAIL and the row is still a PASS.
        ('a PASS row whose evidence mentions FAIL',
         LEDGER_HEAD + _row('F16-A', 'PASS', 'the run before this one said FAIL, this one did not'),
         0, '1 row(s), 1 PASS'),
    ]
    bad = 0
    for i, (name, text, want_rc, phrase) in enumerate(cases):
        path = os.path.join(tmp, 'case%d' % i, 'results.md')
        if text is not None:
            os.makedirs(os.path.dirname(path))
            open(path, 'w', encoding='utf-8').write(text)
        rc, lines = gate(path, job='selftest')
        joined = '\n'.join(lines)
        ok = rc == want_rc and phrase in joined
        print('%s %s (exit %d, wanted %d)%s' % ('ok  ' if ok else 'FAIL', name, rc, want_rc,
                                                '' if ok else '\n' + joined))
        bad += 0 if ok else 1
    if bad:
        print('row_gate self-test: %d case(s) did not behave' % bad)
        return 3
    print('row_gate self-test: %d cases, the gate refused the artificial FAIL and passed the green ledger' % len(cases))
    return 0


def main(argv):
    import argparse
    ap = argparse.ArgumentParser(description='A job ledger must carry measured rows and no FAIL row.')
    ap.add_argument('ledger', nargs='?', help='the results.md this job wrote')
    ap.add_argument('--job', help='the job name, for the sentence a reader sees (default: the ledger directory)')
    ap.add_argument('--self-test', action='store_true', help='prove the gate refuses an artificial FAIL row')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    if not a.ledger:
        ap.error('a ledger is required unless --self-test')
    rc, lines = gate(a.ledger, a.job)
    print('\n'.join(lines))
    return rc


if __name__ == '__main__':
    sys.exit(main(sys.argv))
