#!/usr/bin/env python3
"""Decide whether a control leg produced what its matrix entry said it would.

The matrix states an expectation, and this reads the leg's own results.md against it. It exists as a script rather
than as inline shell for the same reason the matrix does: an assertion nobody tests is the class of thing this whole
night has been about, and this file is the one that decides whether every leg is right.

expect is one of three forms:

  green:N     at least N rows must PASS and no row may FAIL.
  red:N       at least one row must FAIL and at least N must still PASS. The pair is what separates a mutation that
              reached its row from one that broke the build. N may be 0, which says every measured row must red and
              none may still pass - the shape of a leg whose only other row is MANUAL.
  rows:A=PASS,B=FAIL[,*=STATUS]
              named rows, each with the status it must have. Two rules come with this form that a count cannot have:
              a named row that never appears in results.md is a defect (a row that stopped existing), and any row
              not named may not FAIL unless the wildcard says otherwise.

Usage: control_assert.py --results control-out/results.md --expect green:2 [--patches ...] [--self-test]
"""
import argparse
import os
import re
import sys

STATUSES = ('PASS', 'FAIL', 'MANUAL', 'NO-SIGNAL', 'INVALID')
ROW = re.compile(r'^\|\s*([^|]+?)\s*\|')


def rows_of(text):
    """{id: status} from a results.md table, in the order the rows were written."""
    out = {}
    for line in text.splitlines():
        if not line.lstrip().startswith('|'):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cells) < 3:
            continue
        rid, status = cells[0], cells[2]
        if not rid or rid.lower() in ('id', 'row') or set(rid) <= set('-: '):
            continue
        up = status.upper()
        for s in ('NO-SIGNAL', 'NOSIGNAL'):
            if up.startswith(s):
                up = 'NO-SIGNAL'
        out[rid] = up if up in STATUSES else status
    return out


def parse_rows_expect(spec):
    """[(id or '*', STATUS)] from the part after 'rows:'."""
    named = []
    for part in spec.split(','):
        part = part.strip()
        if not part:
            continue
        if '=' not in part:
            raise ValueError('%r is not ID=STATUS' % part)
        rid, _, status = part.partition('=')
        status = status.strip().upper()
        if status not in STATUSES:
            raise ValueError('%r is not one of %s' % (status, ', '.join(STATUSES)))
        named.append((rid.strip(), status))
    if not named:
        raise ValueError('names no row')
    return named


def verdict(expect, rows):
    """(ok, lines) for one leg. lines are printed either way; the first ::error:: is the reason."""
    lines = []
    kind, _, arg = expect.partition(':')
    if kind in ('green', 'red'):
        if not arg.isdigit():
            return False, ['::error::expectation %r has no count' % expect]
        need = int(arg)
        n_fail = sum(1 for s in rows.values() if s == 'FAIL')
        n_pass = sum(1 for s in rows.values() if s == 'PASS')
        # This check came in from dev B's landing (f746ebf, merged as 6ae644fa) as inline code inside the assert
        # block that AL replaces with this script. It is carried here field for field - the NO-SIGNAL count on
        # the printed line and the refusal below - because replacing that block would otherwise have deleted a
        # check that landed two commits before this patch was cut. That is why AL can land at all, and it is
        # the reason a patch that replaces a block has to be re-cut after anything lands inside it.
        # A row that reports NO-SIGNAL measured nothing. On a green leg the required PASS count already catches it
        # (one PASS and one NO-SIGNAL is a leg that measured half of itself). On a red leg it has to be refused
        # outright: the leg exists to prove the mutation reached the row, and a row that never ran cannot be part
        # of that proof however many other rows went red.
        n_nosig = sum(1 for s in rows.values() if s == 'NO-SIGNAL')
        lines.append('expect=%s  kind=%s  required PASS rows=%d  PASS rows=%d  FAIL rows=%d  NO-SIGNAL rows=%d'
                     % (expect, kind, need, n_pass, n_fail, n_nosig))
        if kind == 'red':
            if n_nosig > 0:
                lines.append('::error::%d row(s) reported NO-SIGNAL on a red leg: a row that measured nothing '
                             'cannot be part of the proof that the mutation reached the row' % n_nosig)
                return False, lines
            # red:0 is not "a minimum of zero PASS rows" - that would be red:1 with a weaker sentence. It says the
            # leg has no row that may still pass: every measured row must red, and the only rows left are MANUAL,
            # NO-SIGNAL or absent. r03's tree-noop leg is that shape (three measured rows red, one resm MANUAL).
            if need == 0 and n_pass > 0:
                lines.append('::error::this leg requires every measured row to red and none to pass; %d row(s) '
                             'still passed' % n_pass)
                return False, lines
            if n_fail == 0:
                lines.append('::error::this is a mutation leg and no row went red - the mutation did not reach the '
                             'row, so this control proves nothing')
                return False, lines
            if n_pass < need:
                lines.append('::error::this leg redded a row but only %d of the %d PASS rows it requires passed - '
                             'the other direction did not measure' % (n_pass, need))
                return False, lines
            return True, lines
        if n_fail > 0:
            lines.append('::error::%d row(s) failed on a build that was expected to pass them' % n_fail)
            return False, lines
        if n_pass == 0:
            lines.append('::error::no row passed and none failed: every row was a precondition or a manual note, '
                         'so this leg measured nothing')
            return False, lines
        if n_pass < need:
            lines.append('::error::%d of the %d PASS rows this leg requires passed, with no FAIL - the leg measured '
                         'less than its expectation' % (n_pass, need))
            return False, lines
        return True, lines
    if kind == 'rows':
        try:
            named = parse_rows_expect(arg)
        except ValueError as e:
            return False, ['::error::expectation %r does not parse: %s' % (expect, e)]
        wildcard = dict((r, s) for r, s in named if r == '*')
        named = [(r, s) for r, s in named if r != '*']
        lines.append('expect=%s  named rows=%d  wildcard=%s  rows in the run=%d'
                     % (expect, len(named), wildcard.get('*', '(unnamed may not FAIL)'), len(rows)))
        ok = True
        for rid, want in named:
            if rid not in rows:
                lines.append('::error::%s was named by the entry and the run never wrote it' % rid)
                ok = False
            elif rows[rid] != want:
                lines.append('::error::%s is %s and the entry says %s' % (rid, rows[rid], want))
                ok = False
        for rid, got in rows.items():
            if rid in dict(named):
                continue
            if '*' in wildcard:
                if got != wildcard['*']:
                    lines.append('::error::%s is %s and the entry says every unnamed row is %s'
                                 % (rid, got, wildcard['*']))
                    ok = False
            elif got == 'FAIL':
                lines.append('::error::%s failed and the entry does not name it' % rid)
                ok = False
        return ok, lines
    return False, ['::error::expectation %r has an unknown kind' % expect]


def self_test():
    cases = []

    def run(expect, text):
        return verdict(expect, rows_of(text))

    def tbl(*pairs):
        return '\n'.join('| %s | feature | %s | evidence |' % (i, s) for i, s in pairs) + '\n'

    def case(name, want, got):
        cases.append((name, want, got))

    ok, _ = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS')))
    case('green:2 with two PASS passes', True, ok)

    ok, ls = run('green:2', tbl(('A', 'PASS'), ('B', 'NO-SIGNAL: nothing measured')))
    case('green:2 with one PASS and one NO-SIGNAL is red', (False, True),
         (ok, any('1 of the 2 PASS rows' in l for l in ls)))

    ok, ls = run('green:1', tbl(('A', 'PASS'), ('B', 'FAIL')))
    case('a FAIL on a green leg is red for the expected reason', (False, True),
         (ok, any('expected to pass them' in l for l in ls)))

    ok, _ = run('red:1', tbl(('A', 'FAIL'), ('B', 'PASS')))
    case('red:1 with one FAIL and one PASS passes', True, ok)

    ok, ls = run('red:1', tbl(('A', 'PASS'), ('B', 'PASS')))
    case('red:1 with no FAIL is red', (False, True), (ok, any('no row went red' in l for l in ls)))

    ok, ls = run('red:1', tbl(('A', 'FAIL'), ('B', 'NO-SIGNAL: fixture never opened'), ('C', 'PASS')))
    case('a NO-SIGNAL row on a red leg is refused', (False, True),
         (ok, any('NO-SIGNAL on a red leg' in l for l in ls)))

    ok, _ = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS'), ('C', 'NO-SIGNAL: note')))
    case('a NO-SIGNAL row on a green leg is not itself an error', True, ok)

    ok, _ = run('red:0', tbl(('A', 'FAIL'), ('B', 'FAIL'), ('C', 'MANUAL')))
    case('red:0 with every measured row red and a MANUAL passes', True, ok)

    ok, ls = run('red:0', tbl(('A', 'FAIL'), ('B', 'PASS')))
    case('red:0 with a row still passing is red', (False, True),
         (ok, any('none to pass' in l for l in ls)))

    ok, _ = run('rows:A=PASS,B=FAIL', tbl(('A', 'PASS'), ('B', 'FAIL'), ('C', 'MANUAL')))
    case('rows: passes on the named statuses, and an unnamed MANUAL is not a FAIL', True, ok)

    ok, ls = run('rows:A=PASS', tbl(('A', 'PASS'), ('B', 'FAIL')))
    case('an unnamed row that failed is red', (False, True), (ok, any('does not name it' in l for l in ls)))

    ok, ls = run('rows:A=PASS,B=PASS', tbl(('A', 'PASS')))
    case('a named row the run never wrote is red', (False, True), (ok, any('never wrote it' in l for l in ls)))

    ok, _ = run('rows:B=FAIL,*=PASS', tbl(('A', 'PASS'), ('B', 'FAIL'), ('C', 'PASS')))
    case('a wildcard states what the unnamed rows must be', True, ok)

    ok, ls = run('rows:B=FAIL,*=PASS', tbl(('A', 'FAIL'), ('B', 'FAIL')))
    case('a wildcard catches an unnamed row that is not what it says', (False, True),
         (ok, any('every unnamed row is PASS' in l for l in ls)))

    ok, ls = run('rows:A=SOMETIMES', tbl(('A', 'PASS')))
    case('an unknown status is refused', (False, True), (ok, any('does not parse' in l for l in ls)))

    ok, ls = run('rows:A', tbl(('A', 'PASS')))
    case('a rows: part without = is refused', (False, True), (ok, any('does not parse' in l for l in ls)))

    ok, ls = run('amber:1', tbl(('A', 'PASS')))
    case('an unknown kind is refused', (False, True), (ok, any('unknown kind' in l for l in ls)))

    ok, ls = run('green', tbl(('A', 'PASS')))
    case('a kind with no count is refused', (False, True), (ok, any('has no count' in l for l in ls)))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('control_assert self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--results', default='control-out/results.md')
    ap.add_argument('--expect', default=os.environ.get('EXPECT', '').strip())
    ap.add_argument('--patches', default=os.environ.get('PATCHES', '').strip())
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not a.expect:
        print('::error::this leg states no expectation; the matrix refuses an entry without one, and an assertion '
              'with no expectation asserts nothing')
        return 1
    if not os.path.exists(a.results):
        print('::error::no results.md at %s - the script did not run' % a.results)
        return 1
    ok, lines = verdict(a.expect, rows_of(open(a.results, errors='replace').read()))
    for l in lines:
        print(l)
    print('patch=%s' % (a.patches or 'none'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
