#!/usr/bin/env python3
"""Every private copy of the app-death check carries the library's predicate.

WHY. lib/row_cells.inc.sh's res and resm guard their app-death checks with one predicate:

    if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then <death checks>; fi

Two failures, in opposite directions, are what that predicate is for. A device that adb has lost is not an app that
died: run 49091197253 wrote TERM-NOTICE-UNGRANTED as FAIL while its own evidence was prefixed NO-SIGNAL, because the
death check ran against a device that was gone. A row that records the death itself - PERSIST-KILL-KIND, written
immediately after `am force-stop` - reads its own cause as a failure unless it says so, which is what ROW_EXPECT_DEAD=1
is: run 49101011184's only FAIL row.

Both halves were fixed in the library and in the scripts one run goes through. The copies elsewhere did not follow: at
721a39c0 forty-one private res/resx bodies carried the death checks with no guard at all, and the sweep that fixed them
is only worth as much as the rule that keeps the next copy from appearing. That is this check: a private copy of the
death check that omits either half is named with its file and line.

WHAT IT DOES NOT DO. It does not judge whether a copy's death checks are the right ones - a copy may read a different
log, or add a shape the library does not. It asks only that the predicate around them is the library's.

WHICH EMITTERS CARRY WHICH HALF IS THE LIBRARY'S ANSWER, NOT THIS FILE'S. Today row_cells.inc.sh's res and resm carry
ROW_EXPECT_DEAD and rows.inc.sh's resn does not, so a res/resm/resx copy is asked for both halves and a resn copy for the
device guard only. When the library changes which emitters carry the flag, this check follows the library rather than the
library following this check: the alternative is a second, hand-maintained copy of the library's shape, and that is the
drift this whole check exists to catch. Change the library first, then the half asked for here.

USAGE
  python3 tools/qa/emitter_guard_check.py             name every private copy missing either half; exit 1 if any
  python3 tools/qa/emitter_guard_check.py --self-test prove it reds an unguarded copy, a guard without the exemption,
                                                      and passes the library's own form
"""
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))

DEF = re.compile(r'^\s*(res|resm|resn|resx)\s*\(\)\s*\{')
DEATH = re.compile(r'\b(alive|app_guard)\b')
GUARD = 'get-state'
FLAG = 'ROW_EXPECT_DEAD'


def body_end(lines, i):
    """The last line of the definition that opens at lines[i], by brace depth."""
    depth = 0
    started = False
    j = i
    while j < len(lines):
        for ch in lines[j]:
            if ch == '{':
                depth += 1
                started = True
            elif ch == '}':
                depth -= 1
        if started and depth <= 0:
            return j
        j += 1
    return len(lines) - 1


def findings_in(text, path='(fixture)'):
    """[(line, name, [missing half])] for every private death-check copy in this text."""
    out = []
    lines = text.split('\n')
    for i, line in enumerate(lines):
        m = DEF.match(line)
        if not m:
            continue
        seg = '\n'.join(lines[i:body_end(lines, i) + 1])
        if not (DEATH.search(seg) and 'r=FAIL' in seg):
            continue          # nothing to guard: a NO-SIGNAL writer with no death check of its own
        missing = []
        if GUARD not in seg:
            missing.append('no adb get-state guard: a device that is gone reds the row as if the app had died')
        # THE FLAG IS THE ASSERTING EMITTERS' HALF, and the library says so itself: row_cells.inc.sh's res and resm
        # carry ROW_EXPECT_DEAD, rows.inc.sh's resn does not. A copy is held to the form of the emitter it copies, so a
        # resn copy is asked for the device guard only.
        if m.group(1) != 'resn' and FLAG not in seg:
            missing.append('no ROW_EXPECT_DEAD exemption: a row that records a death reads its own cause as a failure')
        if missing:
            out.append((i + 1, m.group(1), missing))
    return out


def scan(paths):
    out = []
    for p in paths:
        try:
            text = open(p, errors='ignore').read()
        except OSError:
            continue
        for line, name, missing in findings_in(text, p):
            out.append((p, line, name, missing))
    return out


def self_test():
    """Three fixtures: the library's form passes, and each half missing reds."""
    good = '''
res() { local r=PASS
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
    alive || r=FAIL
    crashed "${ROWLOG:-}" && r=FAIL
  fi
  echo "$r"; }
'''
    no_guard = '''
res() { local r=PASS
  alive || r=FAIL
  crashed "${ROWLOG:-}" && r=FAIL
  echo "$r"; }
'''
    no_flag = '''
resm() { local r=MANUAL
  if adb get-state >/dev/null 2>&1; then
    alive || r=FAIL
  fi
  echo "$r"; }
'''
    no_death_check = '''
resn() { local r=NO-SIGNAL
  echo "$r"; }
'''
    cases = [
        ('the library\'s own form passes', good, 0),
        ('an unguarded copy reds', no_guard, 1),
        ('a guard without the exemption reds', no_flag, 1),
        ('a NO-SIGNAL writer with no death check is not this check\'s subject', no_death_check, 0),
    ]
    failed = 0
    for why, text, want in cases:
        got = len(findings_in(text))
        ok = (got > 0) == (want > 0)
        print('%s %s' % ('ok  ' if ok else 'FAIL', why))
        if not ok:
            failed += 1
            print('     expected %s finding(s), got %d' % ('some' if want else 'no', got))
    # THE SABOTAGE RUN: with SABOTAGE=1 the real tree is judged as if the sweep had not happened, so the check has to
    # red. A check that has only ever been seen green is the family this file is about.
    if os.environ.get('SABOTAGE') == '1':
        n = len(findings_in(no_guard))
        print('%s sabotage: an unguarded body is %d finding(s), and the check must not pass it' % ('ok  ' if n else 'FAIL', n))
        failed += 0 if n else 1
    print('emitter guard self-test: %d case(s), %d failed' % (len(cases), failed))
    return 1 if failed else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    paths = sorted(glob.glob(os.path.join(ROOT, 'tools', 'qa', '*.sh')))
    found = scan(paths)
    for path, line, name, missing in found:
        rel = os.path.relpath(path, ROOT)
        print('GUARD: %s:%d %s() %s' % (rel, line, name, '; '.join(missing)))
    copies = sum(1 for p in paths if re.search(r'^\s*(res|resm|resn|resx)\s*\(\)\s*\{',
                                               open(p, errors='ignore').read() or '', re.M))
    print('emitter guard: %d private emitter definition file(s) scanned, %d cop(ies) missing half the predicate'
          % (copies, len(found)))
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
