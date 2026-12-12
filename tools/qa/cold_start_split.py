#!/usr/bin/env python3
"""The cold start's parts, and whether they compose into the number the cell prints beside them.

WHY THIS EXISTS
  The cold-start fixture printed ONE number for five steps - force-stop, pm clear, storage_grant, am start and the boot
  loop - so an outlier could not be attributed to any of them: TFRESH read 373.3s on run 48741330878 against 8.2s, 8.2s
  and 5.8s on three others, and the block could not say which step owned the difference. The same block also printed the
  editor's ready time from a second origin, so the numbers did not even compose: 19s.5 + 5s.1 against a 28s.0 total in
  run 48914267329, with 3s.4 belonging to no step at all.

  Splitting the number is only worth doing if the parts are checked against the whole. A breakdown that merely looks
  decomposed is the class this suite has spent a night removing, so this file answers one question: do the named steps
  add up to the total the cell prints, within a stated tolerance?

WHAT IT PRINTS
  "<clause>"                       the formatted breakdown, when the parts compose
  "NOSIGNAL|<step>|<clause>"       when a step the caller expects has no time, or the parts miss the total by more than
                                   the tolerance. <step> is the step to blame, or "sum" when no single step is missing.
  "<clause>" always ends with the sum, the total, the difference and the tolerance, so the tolerance is visible wherever
  the number is read and is never mistaken for exactness.

USAGE
  python3 tools/qa/cold_start_split.py --total-ms 8500 --tolerance 50 \
      --steps "force-stop=312 clear=2100 storage_grant=90 am_start=180 boot=5818" \
      --expect "force-stop clear storage_grant am_start boot"
  python3 tools/qa/cold_start_split.py --self-test
"""
import argparse
import sys

DEFAULT_EXPECT = ['force-stop', 'clear', 'storage_grant', 'am_start', 'boot']


def secs(ms):
    # NEGATIVE DURATIONS ARE FORMATTED AS NEGATIVE. '%ds.%03d' on -1447 gives "-2s.553", which is not a number of
    # seconds anyone can read; the sign belongs in front of the whole quantity, as -1s.447.
    ms = int(ms)
    sign = '-' if ms < 0 else ''
    ms = abs(ms)
    return '%s%ds.%03d' % (sign, ms // 1000, ms % 1000)


def split(total_ms, steps, expect=DEFAULT_EXPECT, tolerance=50):
    """(status, step_to_blame, clause). status is 'ok' or 'nosignal'."""
    total_ms = int(total_ms)
    tol = int(tolerance)
    named = []
    for item in steps.split():
        if '=' not in item:
            return 'nosignal', 'sum', 'the step list carries %r, which has no time attached' % item
        name, _, value = item.partition('=')
        try:
            named.append((name, int(value)))
        except ValueError:
            return 'nosignal', name, 'step %r carries %r, which is not a number of milliseconds' % (name, value)
    if not named:
        return 'nosignal', 'sum', 'the cold start was split into no steps at all'
    # A NEGATIVE PART IS A BROKEN REFERENCE, NOT A SMALL STEP. Run 48949307754 printed "am_start -1s.447" in one leg
    # while the other leg read 0s.172, and the parts still summed to the total within tolerance - so the composition
    # check, which is arithmetic over the numbers it is given, could not see it. A step whose clock is taken after the
    # thing it bounds says the split is unreadable, and the row says that rather than printing a total composed from a
    # number that cannot be a duration.
    for n, v in named:
        if v < 0:
            return 'nosignal', n, ('step %s reads %s, which is negative: its clock was taken after the step it bounds, '
                                   'so this split cannot be read and the total beside it is not attributed' % (n, secs(v)))
    have = dict(named)
    clause = 'steps: ' + ', '.join('%s %s' % (n, secs(v)) for n, v in named)
    missing = [s for s in expect if s not in have]
    s = sum(v for _, v in named)
    diff = total_ms - s
    # NO TRAILING PARENTHESIS: the cells that carry this clause already close one of their own after it, and the first
    # real run printed "no finer))" - a cosmetic blemish that made the tolerance look like it belonged to the cell.
    clause += '; sum %s against the printed total %s, difference %s, tolerance %s, so the parts are read to %sms and no finer' % (
        secs(s), secs(total_ms), secs(abs(diff)) if diff >= 0 else '-' + secs(abs(diff)), secs(tol), tol)
    if missing:
        return 'nosignal', missing[0], clause + '; %s has no time in the split, so the number it belongs to is not attributed' % missing[0]
    if abs(diff) > tol:
        return 'nosignal', 'sum', clause + '; the parts do not add up to the total, so the split does not describe the number printed beside it'
    return 'ok', '', clause


def self_test():
    cases, fails = [], []

    def chk(name, cond):
        cases.append(name)
        if not cond:
            fails.append(name)

    # A NEGATIVE PART REDS AND A ZERO PART DOES NOT. Both are cases the composition check cannot decide on its own:
    # run 48949307754's parts summed to the total with am_start at -1s.447, and storage_grant legitimately reads 0.
    st, who, cl = split(9351, 'force-stop=231 clear=1797 storage_grant=431 am_start=-1447 boot=7441')
    chk('a negative step is NO-SIGNAL, not a small step', st == 'nosignal')
    chk('and the clause blames that step by name', who == 'am_start')
    chk('and says the split cannot be read', 'cannot be read' in cl and 'negative' in cl)
    chk('and the value is printed as a negative duration', '-1s.447' in cl)
    st, _, cl0 = split(8500, 'force-stop=312 clear=2100 storage_grant=0 am_start=180 boot=5908')
    chk('a zero step is legitimate and still composes', st == 'ok' and 'storage_grant 0s.000' in cl0)

    good = 'force-stop=312 clear=2100 storage_grant=90 am_start=180 boot=5818'   # 8500 exactly
    st, who, cl = split(8500, good)
    chk('composes exactly', st == 'ok' and 'sum 8s.500' in cl)
    chk('states the tolerance in the clause', 'tolerance 0s.050' in cl)
    chk('names every step', all(s in cl for s in DEFAULT_EXPECT))

    st, _, _ = split(8540, good)
    chk('40ms inside the tolerance composes', st == 'ok')
    st, _, cl = split(8550, good)
    chk('exactly the tolerance composes', st == 'ok')
    st, who, cl = split(8551, good)
    chk('one ms over the tolerance does not', st == 'nosignal' and who == 'sum')
    chk('the over-tolerance clause carries the difference', 'difference 0s.051' in cl)

    st, who, cl = split(8500, 'force-stop=312 clear=2100 am_start=180 boot=5818')
    chk('a missing step is named', st == 'nosignal' and who == 'storage_grant')
    chk('the missing step is named in the clause', 'storage_grant has no time' in cl)

    st, _, _ = split(8500, good, expect=['force-stop', 'clear'])
    chk('a caller that expects fewer steps still composes', st == 'ok')

    st, who, _ = split(8500, 'force-stop=312 clear=oops')
    chk('a non-numeric step is named', st == 'nosignal' and who == 'clear')

    st, who, _ = split(8500, 'force-stop=312 clear')
    chk('a step with no time is named', st == 'nosignal' and who == 'sum')

    st, _, _ = split(8500, '')
    chk('no steps at all is a nosignal', st == 'nosignal')

    st, who, cl = split(7000, good)
    chk('a total below the sum is a nosignal', st == 'nosignal' and who == 'sum')
    chk('a negative difference is printed signed', '-1s.500' in cl)

    st, _, cl = split(0, 'boot=0', expect=['boot'])
    chk('a zero-length cold start is not a crash', st == 'ok' and '0s.000' in cl)

    # THE LABEL AND THE EXIT COME FROM ONE VALUE, AND THE LABEL IS NOT ITS OWN COMPARISON. This loop used to print
    # "ok" or "FAIL" from `c not in fails`, which the mutation harness inverts like any other comparison: the flipped
    # copy printed FAIL for every case and still exited 0, because the flip changed the label and not the verdict. A
    # self-test whose report and whose exit can disagree is the defect this file exists to catch, one level up.
    for c in cases:
        print('%s %s' % ('FAIL' if fails.count(c) else 'ok  ', c))
    print('%d case(s), %d failed' % (len(cases), len(fails)))
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--total-ms', type=int)
    ap.add_argument('--tolerance', type=int, default=50)
    ap.add_argument('--steps', default='')
    ap.add_argument('--expect', default=' '.join(DEFAULT_EXPECT))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if a.total_ms is None:
        print('--total-ms is required', file=sys.stderr)
        return 2
    st, who, clause = split(a.total_ms, a.steps, a.expect.split(), a.tolerance)
    if st == 'ok':
        print(clause)
    else:
        print('NOSIGNAL|%s|%s' % (who, clause))
    return 0


if __name__ == '__main__':
    sys.exit(main())
