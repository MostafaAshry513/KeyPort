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
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ASSIGN = re.compile(r'^\s*(?:export\s+)?ADB=', re.M)
VAR = re.compile(r'\$\{ADB[}:]|\$ADB(?![_A-Za-z0-9])')
FUNC = re.compile(r'^[A-Za-z_][A-Za-z0-9_]*\s*\(\)')
CALL = re.compile(r'\bdevice_select_require\b')


def shapes(files, sabotage=False):
    """Split the files that mention both into the orders that break, the reads that are deferred, and the dead line.

    THE ORDER IS THE FIRST QUESTION. device_select_require sets ADB="adb -s <serial>" and exports it, so a script's own
    ADB=${ADB:-adb} above that line is dead code - it runs first and the helper overwrites it - while the same line BELOW
    the call throws the serial away and the leg then measures whichever device adb picks. Neither is visible in a row.

    THE SECOND QUESTION IS WHAT RUNS BETWEEN THEM. A line above the call is dead only if nothing between it and the call
    reads ADB: a read in that span runs with the one-word default, which works on a host with one device and fails with
    "more than one device/emulator" on the host device_select exists for. So the span is read, and a read in it is the
    defect - the fix is to move the helper call above the read, not to delete the assignment.

    A FUNCTION DEFINED IN THE SPAN IS NOT A READ UNTIL IT IS CALLED, and the two scripts that define key() there do not
    call it before the helper, so their reads are deferred and the assignment above them is dead. This check cannot see a
    call into a function defined in the span; if one is added, the call site will not read ADB and only a device run would
    show it, which is why the deferred ones are printed rather than silently counted.
    """
    breaking, span_reads, dead, deferred = [], [], [], []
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
        after = [a for a in assigns if a.start() > call.start()]
        if after:
            breaking.append(f)
            continue
        a = assigns[0]
        span = body[body.index('\n', a.start()):call.start()]   # after the assignment's own line, not its '='
        reads = [ln.strip() for ln in span.split('\n') if VAR.search(ln)]
        live = [ln for ln in reads if not FUNC.match(ln)]
        if live:
            span_reads.append(f)
        elif reads:
            deferred.append(f)
        else:
            dead.append(f)
    return breaking, span_reads, dead, deferred


# A QUOTED ADB IS THE DEFECT ITSELF, NOT A SHAPE THAT NEEDS TWO OF THEM. `"$ADB" shell getprop` asks the shell for a
# program named "adb -s emulator-5554": folder_open_rows.sh wrote thirteen rows as "not run" and caret_rows.sh exited 2
# over a device that was up, both on 2026-12-26. The word boundary keeps $ADB_LOG, $ADB_BIN, $ADB_ERR and $ADB_SAYS out,
# and a comment is documentation, not a call.
# THE QUOTES ARE COUNTED, NOT SPANNED. A pattern that opens on one `"` and closes on the next matches from the closing
# quote of one argument to the opening of another - `echo "a" $ADB "b"` read as a quoted ADB - and the first cut of this
# rule named 64 scripts over a tree where the expansion sits inside no quotes at all. An odd number of double quotes
# before the expansion is what makes it quoted.
QUOTED = re.compile(r'\$(?:\{ADB\}|ADB(?![_A-Za-z0-9]))')
# A BARE adb IS NOT A DEFECT AND IS NOT SILENCED EITHER. It is the call site the device selection cannot name, and the
# count is recorded so it may only fall: 3193 sites over 141 scripts on 2026-12-27, converted a file at a time by whoever
# touches that file for another reason. A whole-tree conversion would open 141 files across every patch in flight.
BARE = re.compile(r'(?:^|[;&|({]\s*|`\s*|\btime\s+|\bthen\s+|\bdo\s+)adb\s')


def _quoted_word(line, at):
    """True when the expansion at `at` is a word inside double quotes, not inside a command substitution.

    COUNTING THE QUOTES IS NOT ENOUGH, which is how the first cut named keymap_defaults_rows.sh:147 - `$(lsp_term
    "$($ADB shell "logcat ...")")` has an odd number of quotes before the expansion, and `$ADB` there is unquoted
    INSIDE the substitution, where it splits on the space and works. A `"$( ... )"` quotes the substitution's output,
    not the words the substitution runs. So the scan tracks both states: in double quotes, and inside a `$(` whose
    parens have not closed."""
    in_dq = False
    depth = 0
    i = 0
    while i < at:
        c = line[i]
        if c == '\\':
            i += 2
            continue
        if c == '$' and i + 1 < at and line[i + 1] == '(':
            depth += 1
            i += 2
            continue
        if c == ')' and depth:
            depth -= 1
        elif c == '"':
            in_dq = not in_dq
        i += 1
    return in_dq and depth == 0


def adb_sites(files):
    """(files with a quoted $ADB, the bare adb call sites, files holding them)."""
    quoted, bare, bare_files = [], 0, set()
    for f in files:
        try:
            lines = open(f, encoding='utf-8', errors='ignore').read().split('\n')
        except OSError:
            continue
        hit = False
        for ln in lines:
            if ln.lstrip().startswith('#'):
                continue
            for m in QUOTED.finditer(ln):
                if _quoted_word(ln, m.start()):
                    hit = True
                    break
            bare += len(BARE.findall(ln))
            if BARE.search(ln):
                bare_files.add(f)
        if hit:
            quoted.append(f)
    return quoted, bare, bare_files


def _ceiling(path):
    ceiling = measurement = None
    for line in open(path):
        line = line.strip()
        if line.startswith('ceiling='):
            ceiling = int(line.split('=', 1)[1].split()[0])
        elif line.startswith('measurement='):
            measurement = line.split('=', 1)[1].strip()
    if ceiling is None or not measurement:
        raise SystemExit('adb shape: %s needs a ceiling= line and a measurement= line' % path)
    return ceiling, measurement


def scripts():
    return sorted(os.path.join(HERE, n) for n in os.listdir(HERE)
                  if n.endswith('.sh') and os.path.isfile(os.path.join(HERE, n)))


def self_test():
    tmp = tempfile.mkdtemp()
    try:
        def w(name, body):
            p = os.path.join(tmp, name)
            open(p, 'w').write(body)
            return p

        after = w('after.sh', 'device_select_require\nADB=${ADB:-adb}\n')
        span = w('span.sh', 'ADB=${ADB:-adb}\nadb shell wm size\n$ADB shell getprop x\ndevice_select_require\n')
        fn = w('fn.sh', 'ADB=${ADB:-adb}\nkey() { $ADB shell input keyevent 66; }\ndevice_select_require\n')
        clean = w('clean.sh', 'ADB=${ADB:-adb}\nadb logcat -c\ndevice_select_require\n')
        files = [after, span, fn, clean]
        sabotage = os.environ.get('SABOTAGE') == '1'
        breaking, span_reads, dead, deferred = shapes(files, sabotage=sabotage)
        fails = 0
        cases_seen = []

        def check(name, ok):
            nonlocal fails
            cases_seen.append(name)
            print(('  ok   ' if ok else '  FAIL ') + name)
            if not ok:
                fails += 1

        check('an ADB assigned after the helper call is named - the serial it throws away', after in breaking)
        check('an ADB read between the assignment and the call is named - it ran with the one-word default',
              span in span_reads)
        check('a read inside a function the span only defines is deferred, not live', fn in deferred)
        check('and that file is not counted as dead either', fn not in dead)
        check('a span with no ADB read at all is dead, and the line can go', clean in dead)
        q = w('quoted.sh', 'ADB="adb -s x"\n"$ADB" shell getprop x\n')
        u = w('unquoted.sh', 'ADB="adb -s x"\n$ADB shell getprop x\n')
        log = w('logpath.sh', 'printf "%s\\n" "$ADB_LOG"\n')
        com = w('comment.sh', '# a quoted "$ADB" is the defect this check exists for\n')
        qq, _, _ = adb_sites([q, u, log, com])
        check('a quoted $ADB is named', q in qq)
        check('an unquoted $ADB is not - it splits on the space and works', u not in qq)
        check('$ADB_LOG is another variable, not a quoted ADB', log not in qq)
        check('a comment that quotes it is documentation', com not in qq)
        cpath = os.path.join(tmp, 'ceiling.txt')
        open(cpath, 'w').write('ceiling=1\nmeasurement=1 (self-test)\n')
        ce, me = _ceiling(cpath)
        check('the ratchet reads its ceiling and what it measured', (ce, me) == (1, '1 (self-test)'))
        # THE FLAG ITSELF IS A GUARD: with no path it must exit 2 and say what it wants, not die in open() with a traceback.
        rc = subprocess.run([sys.executable, __file__, '--ratchet'], capture_output=True).returncode
        check('--ratchet with no path exits 2, not a traceback', rc == 2)
        check('the tree it ships with has no script in either breaking shape',
              shapes(scripts(), sabotage=sabotage)[0] == [] and shapes(scripts(), sabotage=sabotage)[1] == [])
        if sabotage:
            print('  (SABOTAGE=1: the reader is off, so the naming cases must fail)')
        print('adb shape: %d case(s), %d failed' % (len(cases_seen), fails))
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--ratchet', metavar='FILE')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    files = scripts()
    breaking, span_reads, dead, deferred = shapes(files)
    for f in breaking:
        print("ADB SHAPE: %s calls device_select_require and then assigns ADB itself, so the serial the helper exported is "
              "thrown away and the leg measures whichever device adb picks." % os.path.basename(f))
    for f in span_reads:
        print("ADB SHAPE: %s reads ADB between its own assignment and the helper call, so that read ran without a serial "
              "and fails with more than one device attached. Move the helper call above the read." % os.path.basename(f))
    for f in dead:
        print('  note: %s assigns ADB above the call with nothing reading it - dead, the helper overwrites it'
              % os.path.basename(f))
    for f in deferred:
        print('  note: %s assigns ADB above the call and a function defined in that span reads it, but nothing calls that '
              'function before the helper - deferred, and a call added there would make it live' % os.path.basename(f))
    quoted, bare, bare_files = adb_sites(files)
    for f in quoted:
        print('ADB SHAPE: %s quotes $ADB, so the shell looks for a program whose name holds the serial. Use adb_argv and '
              '"${NAME[@]}".' % os.path.basename(f))
    print('adb shape: %d script(s) read, %d in a breaking order, %d dead, %d deferred, %d quoting $ADB, '
          '%d bare adb call site(s) over %d script(s)'
          % (len(files), len(breaking) + len(span_reads), len(dead), len(deferred), len(quoted), bare, len(bare_files)))
    rc = 1 if breaking or span_reads or quoted else 0
    if a.ratchet:
        if not os.path.exists(a.ratchet):
            # THE SAME TRACEBACK THIS CHECK AVOIDS ELSEWHERE: `--ratchet 5` used to die inside open() naming a line of this
            # file. The flag wants the path to the ceiling the check ships with, and the sentence says so.
            sys.stderr.write('adb sites: --ratchet names %s, which does not exist - it wants the path to a ceiling file, '
                             'not a number (this check ships with tools/qa/adb_sites_ceiling.txt)\n' % a.ratchet)
            sys.exit(2)
        ceiling, measurement = _ceiling(a.ratchet)
        print('adb sites: %d bare call site(s) against ceiling %d (measurement: %s)' % (bare, ceiling, measurement))
        if bare > ceiling:
            print('  RED the count rose: %d > %d - a new bare adb site is a call the device selection cannot name'
                  % (bare, ceiling))
            rc = 1
        elif bare < ceiling:
            print('  RED the count fell: %d < %d - lower ceiling= in the same commit' % (bare, ceiling))
            rc = 1
    return rc


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
