#!/usr/bin/env python3
"""dupdef_check fails on a duplicated function name, and passes on a clean lib.

WHY A SELF-TEST AND NOT JUST THE CHECK. A check that has never been seen to fail is a check nobody knows the shape
of. This one exists because lib/text_attrs.inc.sh carried text_attrs_node twice on 2026-12-20 and nine three-argument
call sites silently read the four-argument form - so the fixture here is that exact shape: two includes, one name
defined in both, the second definition shadowing the first.
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CHECK = os.path.join(HERE, 'dupdef_check.py')


def run(libdir):
    p = subprocess.run([sys.executable, CHECK, '--lib', libdir], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def main():
    fails = []
    root = tempfile.mkdtemp()
    try:
        clean = os.path.join(root, 'clean')
        os.makedirs(clean)
        with open(os.path.join(clean, 'a.inc.sh'), 'w') as fh:
            fh.write('alpha() { echo a; }\nbeta() { echo b; }\n')
        with open(os.path.join(clean, 'b.inc.sh'), 'w') as fh:
            fh.write('gamma() { echo g; }\n')
        code, out = run(clean)
        if code != 0:
            fails.append('a clean lib exited %d: %s' % (code, out.strip().splitlines()[-1:]))

        dup = os.path.join(root, 'dup')
        os.makedirs(dup)
        with open(os.path.join(dup, 'a.inc.sh'), 'w') as fh:
            fh.write('alpha() { echo first; }\n')
        with open(os.path.join(dup, 'b.inc.sh'), 'w') as fh:
            fh.write('alpha() { echo second; }\n')
        code, out = run(dup)
        if code == 0:
            fails.append('a name defined in two includes exited 0')
        if 'alpha is defined 2 times' not in out:
            fails.append('the duplicate was not named: %s' % out.strip().splitlines()[:2])
        if 'a.inc.sh:1' not in out or 'b.inc.sh:1' not in out:
            fails.append('both definitions were not located: %s' % out.strip().splitlines()[:2])

        # THE CONTROL. A name defined once in each of two files is not a duplicate, so the check must not red on it -
        # otherwise it would pass this self-test by being red everywhere.
        once = os.path.join(root, 'once')
        os.makedirs(once)
        with open(os.path.join(once, 'a.inc.sh'), 'w') as fh:
            fh.write('alpha() { :; }\n')
        with open(os.path.join(once, 'b.inc.sh'), 'w') as fh:
            fh.write('beta() { :; }\n')
        code, out = run(once)
        if code != 0:
            fails.append('CONTROL: two different names in two files exited %d' % code)

        # A non-lib file is not scanned: a row script overriding a helper is a deliberate decision the script owns.
        mixed = os.path.join(root, 'mixed')
        os.makedirs(mixed)
        with open(os.path.join(mixed, 'a.inc.sh'), 'w') as fh:
            fh.write('alpha() { :; }\n')
        with open(os.path.join(mixed, 'row.sh'), 'w') as fh:
            fh.write('alpha() { :; }\n')
        code, out = run(mixed)
        if code != 0:
            fails.append('a row script defining a lib name exited %d - that is a deliberate override, not a duplicate' % code)
    finally:
        import shutil
        shutil.rmtree(root)
    for m in fails:
        print('FAIL:', m)
    print('dupdef_selftest: 4 checks, %d failed' % len(fails))
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())
