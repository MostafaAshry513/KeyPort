#!/usr/bin/env python3
"""A row written and exited 1 on one line is a stop the exit tail never sees.

WHY THIS IS A CHECK. The shared rule (lib/exit_tail.inc.sh) is that the code reports whether the run measured, not what
it found: 0 for a judged run, 2 for one that measured nothing. A stop that writes a row and exits 1 in the same line
never reaches that tail, so on the commonest stop in the suite - `adb install` - the rule did not apply at all, and a
ledger that died before its first row reported FAIL, which is a product claim the leg had not earned. The number was
seven on 2026-12-14 and seventy-nine on 2026-12-28: a count kept in a person's head shrinks a population, so the count
lives here.

WHAT IT COUNTS. Every script under tools/qa. A row write is a line that appends to $OUT/results.md and appends a
markdown row (two or more pipes in what it appends). A finding is a row write on a line that also exits 1.

WHAT IT DOES NOT COUNT, AND WHY. `exit 0` after a row is counted and named but is not a finding: it is the silent-green
shape rather than the unearned-red one, exit_tail already refuses a ledger with no PASS row, and folding the two into
one number would hide which defect a script has. A stop that writes its row on one line and exits 1 on the next is not
counted either - this reads lines, not blocks, and that limit is printed with the population so a zero is never read as
"no such script exists".

USAGE  row_exit_check.py [--scripts tools/qa] [--self-test]
"""
import argparse
import glob
import os
import re
import sys

EXIT1 = re.compile(r'\bexit\s+1\b')
EXIT0 = re.compile(r'\bexit\s+0\b')
ROWWRITE = re.compile(r'>>\s*"?\$OUT/results\.md"?')
PIPES = re.compile(r'\|.*\|')


def rows_written(body):
    """(row writes, row writes that exit 1, row writes that exit 0) for one script's text."""
    total = one = zero = 0
    for line in body.split('\n'):
        if line.lstrip().startswith('#'):
            continue
        if not ROWWRITE.search(line):
            continue
        if not PIPES.search(line):
            continue    # a summary sentence in the ledger is not a row
        total += 1
        if EXIT1.search(line):
            one += 1
        elif EXIT0.search(line):
            zero += 1
    return total, one, zero


def scan(scripts_dir):
    scripts = sorted(glob.glob(os.path.join(scripts_dir, '*.sh')))
    total = one = zero = 0
    writers = 0
    findings = []
    for f in scripts:
        try:
            body = open(f, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        t, o, z = rows_written(body)
        if t:
            writers += 1
        total += t
        one += o
        zero += z
        for i, line in enumerate(body.split('\n'), 1):
            if line.lstrip().startswith('#') or not ROWWRITE.search(line) or not PIPES.search(line):
                continue
            if EXIT1.search(line):
                findings.append((f, i, line.strip()))
    return scripts, writers, total, one, zero, findings


def self_test():
    import tempfile
    fails = cases = 0

    def check(name, ok):
        nonlocal fails, cases
        cases += 1
        print(('  ok   ' if ok else '  FAIL ') + name)
        if not ok:
            fails += 1

    tmp = tempfile.mkdtemp()
    try:
        open(os.path.join(tmp, 'bad.sh'), 'w').write(
            'adb install -r -t "$APK" || { echo \'| install | APK install | FAIL | adb install failed |\' >> "$OUT/results.md"; exit 1; }\n')
        open(os.path.join(tmp, 'good.sh'), 'w').write(
            'install_or_stop "$APK"\necho "| X | f | PASS | e |" >> "$OUT/results.md"\nexit 0\n')
        open(os.path.join(tmp, 'summary.sh'), 'w').write(
            'echo "guest checks: 2 FAIL" >> "$OUT/results.md"; exit 1\n')
        _s, _w, total, one, zero, findings = scan(tmp)
        check('a row write and exit 1 on one line is a finding', one == 1 and len(findings) == 1)
        check('a row write on its own line is not a finding', total == 2)
        check('a summary sentence in the ledger is not a row', not any('guest' in f[2] for f in findings))
        check('the population counts the scripts that write rows', _w == 2)
        check('a directory that is not there is refused, not counted as zero', main(['--scripts', os.path.join(tmp, 'gone')]) == 2)
    finally:
        import shutil
        shutil.rmtree(tmp, ignore_errors=True)
    print('row exit check self-test: %d case(s), %d failed' % (cases, fails))
    return 1 if fails else 0


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not os.path.isdir(a.scripts):
        print('row exit check: %s is not a directory, so no script was read and this is not a clean result' % a.scripts,
              file=sys.stderr)
        return 2
    scripts, writers, total, one, zero, findings = scan(a.scripts)
    for f, i, line in findings:
        print('%s:%d: writes a row and exits 1 on the same line: %s' % (f, i, line[:160]))
    print('row exit check: %d script(s) read, %d write rows, %d row write(s): %d exit 1 on the same line (the finding), '
          '%d exit 0 (named, not failed), the rest exit another code or continue. A stop that writes its row on one line '
          'and exits on the next is not counted here.' % (len(scripts), writers, total, one, zero))
    return 1 if one else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
