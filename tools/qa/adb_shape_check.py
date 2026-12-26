#!/usr/bin/env python3
"""A script that assigns ADB itself and also asks device_select_require has two answers for one question.

WHY THIS EXISTS
    lib/device_select.inc.sh exports ADB="adb -s <serial>". A quoted "$ADB" then asks the shell for a program named
    "adb -s emulator-5554": on 2026-12-26 folder_open_rows.sh wrote thirteen rows as "not run" and caret_rows.sh exited 2
    before its first row, over a device that was up (fixed in lib/adb_argv.inc.sh). The five quoted sites that were left
    are harmless today only because the four scripts that hold them set ADB themselves and never call the helper.

    That is the trap this check exists for, and it is already set: wire one of those scripts to device_select_require and
    the script's own ADB=${ADB:-adb} runs either before the helper (and is then overwritten by the serial, which is the
    shape that worked) or after it (and throws the serial away, so the leg measures whichever device adb picks). Neither
    is a failure a row can see: the leg either measures the wrong device or reports a device it never named.

WHAT IT DOES
    Reads every script under tools/qa and names the ones that do both. The fix is to drop the script's own assignment, so
    the helper is the one place ADB is decided. It is a lint on shape, not a run: it needs no device and cannot say what a
    script measured.

WHAT IT DOES NOT DO
    It does not read lib/ - device_select.inc.sh assigns ADB on purpose - and it does not judge an unquoted $ADB, which
    splits on the space and works.

USAGE
  adb_shape_check.py             name every script that does both, exit 1 if there is one
  adb_shape_check.py --self-test the shapes that must red, the ones that must stay green, and SABOTAGE=1 to prove the
                                 red can fail
"""
import argparse
import os
import re
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ASSIGN = re.compile(r'^\s*(?:export\s+)?ADB=', re.M)
CALL = re.compile(r'\bdevice_select_require\b')


def shapes(files, sabotage=False):
    """Split the files that mention both into the order that breaks and the order that does not.

    THE ORDER IS THE WHOLE QUESTION. device_select_require sets ADB="adb -s <serial>" and exports it, so a script's own
    ADB=${ADB:-adb} above that line is dead code: it runs first and the helper overwrites it. The same line BELOW the call
    throws the serial away and the leg then measures whichever device adb picks - and nothing in a row can see that,
    because the device it named is the one it read from the environment, not the one it used. Only the second order is a
    defect, and it is the one this check reds.
    """
    dangerous, dead = [], []
    for f in files:
        try:
            body = open(f, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        if sabotage:
            continue
        call = CALL.search(body)
        assigns = list(ASSIGN.finditer(body))
        if not call or not assigns:
            continue
        if any(a.start() > call.start() for a in assigns):
            dangerous.append(f)
        else:
            dead.append(f)
    return dangerous, dead


def scripts():
    return sorted(os.path.join(HERE, n) for n in os.listdir(HERE)
                  if n.endswith('.sh') and os.path.isfile(os.path.join(HERE, n)))


def self_test():
    tmp = tempfile.mkdtemp()
    try:
        after = os.path.join(tmp, 'after.sh')
        before = os.path.join(tmp, 'before.sh')
        assign_only = os.path.join(tmp, 'assign_only.sh')
        call_only = os.path.join(tmp, 'call_only.sh')
        # THE DEFECT: the script decides ADB after the helper has already decided it, so the serial is thrown away
        open(after, 'w').write('device_select_require\nADB=${ADB:-adb}\n')
        # THE SHAPE THAT WORKS, and the one twelve scripts in this tree are in: the helper overwrites the dead line
        open(before, 'w').write('ADB=${ADB:-adb}\ndevice_select_require\n')
        open(assign_only, 'w').write('ADB=${ADB:-adb}\n')
        open(call_only, 'w').write('device_select_require\n')
        files = [after, before, assign_only, call_only]
        sabotage = os.environ.get('SABOTAGE') == '1'
        dangerous, dead = shapes(files, sabotage=sabotage)
        fails = 0

        def check(name, ok):
            nonlocal fails
            print(('  ok   ' if ok else '  FAIL ') + name)
            if not ok:
                fails += 1

        # THE EXPECTATION DOES NOT MOVE WITH SABOTAGE. With the reader off, dangerous is empty and this case fails -
        # which is the only thing that makes "the trap can be caught" a claim with a case behind it.
        check('an ADB assigned after the helper call is named - the serial it throws away', after in dangerous)
        check('the same line above the call is not a defect, because the helper overwrites it',
              before not in dangerous)
        check('a script that only assigns ADB is neither', assign_only not in dangerous and assign_only not in dead)
        check('a script that only asks the helper is neither', call_only not in dangerous and call_only not in dead)
        tree_dangerous, _tree_dead = shapes(scripts(), sabotage=sabotage)
        check('the tree it ships with has no script in the breaking order', tree_dangerous == [])
        if sabotage:
            print('  (SABOTAGE=1: the reader is off, so the naming case must fail)')
        print('adb shape: 5 case(s), %d failed' % fails)
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    files = scripts()
    dangerous, dead = shapes(files)
    for f in dangerous:
        print("ADB SHAPE: %s calls device_select_require and then assigns ADB itself, so the serial the helper exported is "
              "thrown away and the leg measures whichever device adb picks. Move the assignment above the call, or delete "
              "it and let the helper decide." % os.path.basename(f))
    for f in dead:
        print('  note: %s assigns ADB above the helper call - dead, the helper overwrites it' % os.path.basename(f))
    print('adb shape: %d script(s) read, %d in the breaking order, %d assigning above the call'
          % (len(files), len(dangerous), len(dead)))
    return 1 if dangerous else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
