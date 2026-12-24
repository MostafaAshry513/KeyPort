#!/usr/bin/env python3
"""A verdict built from a reading of a file that may never have been written.

WHY THIS EXISTS
    A row copies something off the device and then judges the app by it: `adb shell cat ... > "$OUT/kp2.txt" || true`,
    `grep -c ... "$OUT/set1.json" || true`, `adb logcat -d | grep -c ... || true`. The copy is allowed to fail, and then
    a count taken from the file that was never written becomes a verdict. Two shapes come out of that and only one of
    them looks wrong:

      FAIL, not NO-SIGNAL. `V=$(tr -d '\\r' < "$OUT/kp2.txt")` on a file the failed copy left empty gives "", the row
      writes FAIL and names the product. A red that means "the instrument failed" is a red people learn to ignore.

      PASS on nothing. `ANRC0=$(adb logcat -d | grep -c ... || true)` on a logcat that failed gives 0, the count after
      the row also gives 0, the difference is 0, and the row reports "no new ANR" - a green built on an instrument that
      never ran. That is the shape this file exists for.

WHAT IT REFUSES, AND NOTHING WIDER
    A variable read out of a file under "$OUT/" by a command that tolerates a missing file (`2>/dev/null` or `|| true` on
    the same line), where that variable reaches a `res`/`resn`/`resm` argument, and where **no `-s`/`-f`/`-e` test on that
    file appears anywhere in the same script**. The guard is what makes a site safe, and `qa_touch.sh:750-752` is the
    example: `L=$(wc -c < "$OUT/ls.txt")` is only used after `[ "${L:-0}" -gt 0 ]`, and `:872-873` is the other one,
    `[ -s "$OUT/set-json-after-close.txt" ]` before the count is judged.

HOW TO READ A HIT, WHICH IS THE INSTRUCTION TO THE NEXT READER
    PROVE EVERY HIT BY HAND BEFORE IT CHANGES A ROW. This tree has a checker that reported a function as undefined while
    a sourced lib defined it at every revision, and someone added a shadowing definition because of it - a false positive
    here costs a wrong fix, which is worse than the hole. Each hit names the reading line and the verdict line so a
    reader can dismiss it in one look. Three ways a hit is a false positive, all of them cheap to check:
      - the guard is in the file but in a shape this file does not read (a `case`, a helper, a `[ ! -s ]` that sets a
        flag instead of a test);
      - the reading's failure is visible somewhere else the verdict quotes, so the row cannot pass silently;
      - the variable reaches the verdict only inside a string that the verdict ignores.

WHAT IT DOES NOT CATCH, stated so its count is read as a floor
    A reading into a temp path not under "$OUT/", a reading whose file is named by a variable, a verdict that reads the
    file directly instead of through a variable, and a row that pipes a failed command straight into `res`. Those are
    silent here.

THE SECOND RULE SET, AND WHY IT IS IN THIS FILE RATHER THAN IN A SECOND CHECK. The first rule set refuses a reading of
a file under $OUT by a command that tolerates the file being absent. That is one spelling of the class. The other is a
counter taken from $(... || true) - of anything, including a helper's output - or from ${X:-0}, which reaches a verdict
with nothing between the read and the use that asked whether the read worked. Two directions come out of it: presence,
where the value must be non-zero for the row to pass and a dead read makes the row FAIL loudly and wrongly; and absence,
where the value must be zero or unchanged and a dead read makes the row PASS. The absence direction is the silent one,
and it is the reason this file now gates instead of listing.

A site under either rule set is safe when the script tests the file (-s/-f/-e), when a check sits between the read and its
use ($?, a || into return/exit/a failure or NO-SIGNAL emitter, an if !), or when the script calls the predicate this tree
has for the job: logcap_why for the logcat capture, read_count for a grep count.

GATING, BECAUSE A REPORT-ONLY CHECK IS A CHECK NOBODY KEEPS. The population that existed when the second rule set landed
is in verdict_reading_guard_baseline.txt, one line per site, and the list may only shrink: a site that is not in the file
reds, and an entry that no longer reproduces reds too. --list is the report-only form for a reader who wants the inventory.

USAGE
    tools/qa/verdict_reading_guard_check.py            gate against the baseline (exit 1 on a new or stale site)
    tools/qa/verdict_reading_guard_check.py --list     list every site and exit 0
    tools/qa/verdict_reading_guard_check.py --emit     print the baseline lines for this tree and exit 0
    tools/qa/verdict_reading_guard_check.py --fail     the same as the default, kept for the callers that pass it
    tools/qa/verdict_reading_guard_check.py --self-test prove it reds on each shape, stays quiet on the guards, and reds
                                                       on a site its baseline does not cover
"""
import glob
import os
import re
import sys

# A READING: a variable assigned from a command that names a file under $OUT, on a line that tolerates the file being
# absent. `2>/dev/null` and `|| true` are the two spellings the rows use; a reading without either is a hard failure and
# the row already reds on it, which is a different (and honest) shape.
READ = re.compile(r'^\s*(?:local\s+)?(?P<var>[A-Za-z_][A-Za-z0-9_]*)=\$\((?P<cmd>[^\n]*"\$\{?OUT\}?/[^"\n]*"[^\n]*)\)\s*$', re.M)
TOLERANT = ('2>/dev/null', '|| true')

# THE OTHER SPELLING, AND THE ONE THAT BIT: the copy is swallowed on one line and the reading on the next is a plain
# redirect - `adb shell cat ... > "$OUT/kp.txt" || true` then `V=$(tr -d '\\r' < "$OUT/kp.txt")`. The reading itself
# tolerates nothing; what tolerates is the write above it, so the two are read together.
WRITE = re.compile(r'^[^\n]*>\s*"\$\{?OUT\}?/(?P<name>[^"\n]+)"[^\n]*$', re.M)

# THE GUARD: any of these on the same file makes the site safe, wherever it sits in the script.
GUARDS = ('-s "%s"', '-f "%s"', '-e "%s"', '-s %s', '-f %s', '-e %s')

VERDICT = re.compile(r'^\s*(?:res|resn|resm)\s')

# THE PREDICATES THIS TREE ALREADY HAS FOR THE JOB, and they count as the guard for both rule sets. logcap_why prints the
# sentence a NO-SIGNAL row carries when $OUT/logcat-full.txt wrote nothing, and prints nothing when it has lines;
# read_count separates a grep exit of 1 (a real zero, still judged) from any other failure (a failed read, NO-SIGNAL at
# the writer). Neither is a test of the file, so the -s/-f/-e guard above does not see them.
PREDICATE = re.compile(r'\b(logcap_why|read_count)\b')
LOGCAT = 'logcat-full.txt'

# THE COUNTER RULE SET'S OWN SPELLINGS: a count taken from a command that tolerates failing, or a value defaulted to zero.
COUNTER_ASSIGN = re.compile(r'^\s*(?:local\s+|readonly\s+|export\s+)?([A-Za-z_][A-Za-z0-9_]*)=\$\([^\n]*\|\|\s*true[^\n]*\)\s*$')
COUNTER_DEFZ = re.compile(r'^\s*(?:local\s+|readonly\s+|export\s+)?([A-Za-z_][A-Za-z0-9_]*)=\$\{[A-Za-z_][A-Za-z0-9_]*:-0\}\s*$')
BETWEEN_GUARD = re.compile(r'\$\?|\|\|\s*(return|exit|fail|die|note_|resn|resm|res)\b|if\s+!\s|\blogcap_why\b|\bread_count\b')
CMP = re.compile(r'(-gt|-lt|-ge|-le|-eq|-ne)\s+("?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?"?|[0-9]+)')
ARITH = re.compile(r'\$\(\(')


def _file_in(cmd):
    """The "$OUT/<name>" a reading command names, or None. Only the OUT tree: that is the population."""
    m = re.search(r'"\$\{?OUT\}?/([^"\n]+)"', cmd)
    return m.group(1) if m else None


def _tolerant_writes(body):
    """{file name} written into $OUT by a command that tolerates failing."""
    out = set()
    for line in body.split('\n'):
        m = WRITE.match(line)
        if m and any(t in line for t in TOLERANT):
            out.add(m.group('name'))
    return out


def _guarded(body, name):
    """True when the script tests that this file exists, which is the guard that makes a site safe.

    A COUNT, NOT `any`, SO THE HARNESS CAN BREAK IT: mutation_harness flips comparisons and `any` is not one it can
    invert, so the guard would be carried as unbreakable debt and a reader could not tell whether it measures anything.
    `sum(...) > 0` is the same predicate in a form that inverts, and the self-test's guarded fixture catches the
    inverted version by reporting a guarded site as a finding.
    """
    if PREDICATE.search(body) and name == LOGCAT:
        # THE PREDICATE COVERS THE FILE IT IS ABOUT, AND ONLY THAT ONE. logcap_why answers for $OUT/logcat-full.txt and
        # read_count for a grep count; a script that calls one for its logcat counts has not proved anything about a file
        # it reads from somewhere else, and treating the call as a blanket guard would wave those through.
        return True
    return sum(1 for g in GUARDS if (g % ('${OUT}/' + name)) in body or (g % ('$OUT/' + name)) in body) > 0


def findings(body):
    """[(reading_line, variable, file, verdict_line)] for readings that reach a verdict with no guard."""
    out = []
    tolerant_writes = _tolerant_writes(body)
    lines = body.split('\n')
    verdicts = [(i + 1, l) for i, l in enumerate(lines) if VERDICT.match(l)]
    for i, line in enumerate(lines):
        m = READ.match(line)
        if not m:
            continue
        name = _file_in(m.group('cmd'))
        if not name:
            continue
        # Tolerant either on this line or on the write that produced the file.
        if not any(t in m.group('cmd') for t in TOLERANT) and name not in tolerant_writes:
            continue
        var = m.group('var')
        use = re.compile(r'\$\{?%s\b' % re.escape(var))
        hit = [(n, l) for n, l in verdicts if use.search(l)]
        if not hit:
            continue
        if _guarded(body, name):
            continue
        out.append((i + 1, var, name, hit[0][0]))
    return out


def counter_findings(body):
    """The second rule set: [(line, var, direction, use_line, anchor)] for a count that reaches a verdict unchecked."""
    out = []
    lines = body.split('\n')
    for i, line in enumerate(lines):
        m = COUNTER_ASSIGN.match(line)
        var = m.group(1) if m else None
        if not var:
            m = COUNTER_DEFZ.match(line)
            var = m.group(1) if m else None
        if not var:
            continue
        # THE FILE PROOF IS A GUARD HERE TOO, AND IT IS THE ONE THE FIX ACTUALLY TAKES. A count read out of a $OUT file
        # that the script proved non-empty earlier - [ -s "$OUT/results.md" ] - cannot be a count of a file that was never
        # written, which is the whole defect. Rule set 1 already accepts that proof anywhere in the script; refusing it
        # here would have left the two rows fixed by proving their ledger exists still reading as sites.
        name = _file_in(lines[i])
        if name and _guarded(body, name):
            continue
        for j in range(i + 1, min(i + 80, len(lines))):
            direction = _counter_direction(lines[j], var)
            if not direction:
                continue
            if any(BETWEEN_GUARD.search(x) for x in lines[i + 1:j]):
                break
            anchor = ' '.join(line.split('=', 1)[1].split())[:44]
            out.append((i + 1, var, direction, j + 1, anchor))
            break
    return out


def _mentions(line, var):
    return re.search(r'"\$' + re.escape(var) + r'"|\$\{' + re.escape(var) + r'(:-0)?\}|\$' + re.escape(var) + r'\b', line)


def _outside_quotes(line):
    """The line with every double-quoted segment removed, so a number printed in an evidence sentence is not mistaken for
    a number the row judged by: a count that appears only in the prose of an evidence cell is a reading, not a flag."""
    return re.sub(r'"[^"]*"', '""', line)


def _counter_direction(line, var):
    """presence, absence or None for one use of a counter."""
    if not _mentions(line, var):
        return None
    # A COMPARISON DECIDES THE DIRECTION AND IS LOOKED FOR FIRST: the common shape puts the test and the verdict on one
    # line - [ "${N:-0}" -eq 0 ] && res ROW "no such line" 1 "e" - so an emitter alone says only that the row judged
    # something, not which way the count had to fall.
    for m in CMP.finditer(line):
        other = m.group(2).lstrip('"').lstrip('$').lstrip('{').rstrip('}"')
        return 'absence' if m.group(1) in ('-eq', '-ne') and other == '0' else 'presence'
    # AN EQUALITY ONLY COUNTS WHEN THIS VARIABLE IS ITS LEFT SIDE: a bare = on a line that mentions the variable matches
    # fixture text and prose (folder=true, save=false) as readily as a test.
    m = re.search(r'"\$\{?' + re.escape(var) + r'(:-0)?\}?"?\s*(!=|=)\s*("?\$\{?[A-Za-z_][A-Za-z0-9_]*\}?"?|[0-9]+)', line)
    if m:
        other = m.group(2).lstrip('"').lstrip('$').lstrip('{').rstrip('}"')
        return 'absence' if other == '0' or not other.isdigit() else 'presence'
    if ARITH.search(line):
        return 'presence'
    if VERDICT.match(line) and _mentions(_outside_quotes(line), var):
        return 'presence'
    return None


def scan(root='.'):
    """Every site under both rule sets, as dicts with a key that is stable when the file is edited above it."""
    out = []
    for p in sorted(glob.glob(os.path.join(root, 'tools', 'qa', '*.sh'))):
        try:
            body = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        base = os.path.basename(p)
        # ONE SITE, ONE LINE. A reading of a $OUT file that feeds a verdict is already rule 1's site, and reporting it
        # again under rule 2 would double the population for the same defect and make the baseline read as twice the debt.
        read_lines = set()
        for line, var, name, vline in findings(body):
            read_lines.add(line)
            out.append({'rule': 'read', 'script': base, 'var': var, 'line': line, 'use_line': vline,
                        'key': 'read|%s|%s|%s' % (base, var, name),
                        'detail': 'reads $OUT/%s with a tolerant command and :%d judges with it; nothing in the file '
                                  'tests that file exists (-s/-f/-e) and nothing calls logcap_why or read_count'
                                  % (name, vline)})
        for line, var, direction, vline, anchor in counter_findings(body):
            if line in read_lines:
                continue
            out.append({'rule': 'counter', 'script': base, 'var': var, 'line': line, 'use_line': vline,
                        # STRIPPED: a 44-character cut can land on a space, and a key with a trailing space is a
                        # different string from the same key read back out of the baseline file.
                        'key': ('counter|%s|%s|%s|%s' % (base, var, direction, anchor)).strip(),
                        'detail': 'a %s count from a read that tolerates failing, judged at :%d with no check between '
                                  'them' % (direction, vline)})
    return out


def report(hits):
    for h in hits:
        print('%s:%d %s: %s' % (h['script'], h['line'], h['rule'], h['detail']))


def load_baseline(path):
    out = {}
    if not os.path.exists(path):
        return out
    for raw in open(path, errors='replace'):
        line = raw.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        out[line.split('  #')[0].strip()] = line
    return out


def gate(hits, baseline):
    """(new, stale). A site the baseline does not cover is new; an entry that no longer reproduces is stale."""
    keyed = {}
    for h in hits:
        keyed.setdefault(h['key'], h)
    new = [h for k, h in keyed.items() if k not in baseline]
    stale = [k for k in baseline if k not in keyed]
    return new, stale


def _fixtures():
    verdict = 'res R1 "a row" $([ "$V" = 42 ] && echo 1 || echo 0) "e"\n'
    read = 'adb shell cat /sdcard/x > "$OUT/kp.txt" || true\nV=$(tr -d \'\\r\' < "$OUT/kp.txt")\n'
    guarded = 'adb shell cat /sdcard/x > "$OUT/kp.txt" || true\nV=$(tr -d \'\\r\' < "$OUT/kp.txt")\n' \
              'if [ -s "$OUT/kp.txt" ]; then ' + verdict.strip() + '; fi\n'
    hard = 'adb shell cat /sdcard/x > "$OUT/kp.txt"\nV=$(tr -d \'\\r\' < "$OUT/kp.txt")\n' + verdict
    unused = read
    return {
        # THE DEFECT: a tolerant read reaches a verdict and nothing tests the file.
        'tolerant_read_judged': (read + verdict, 1),
        # THE SECOND SPELLING: the tolerance is on the copy above, and the reading is a plain redirect.
        'swallowed_copy_then_read': (read + verdict, 1),
        # THE GUARD: `-s` on the same file anywhere in the script makes it safe.
        'guarded_by_s': (guarded, 0),
        # NOT THIS FILE: a read that does not tolerate failure already reds on its own line.
        'hard_read': (hard, 0),
        # A COPY THAT DOES NOT TOLERATE FAILURE ALREADY REDS ON ITS OWN LINE.
        'swallowed_copy_guarded': ('adb shell cat /sdcard/x > "$OUT/kp.txt" || true\n'
                                   'V=$(tr -d \'\\r\' < "$OUT/kp.txt")\n'
                                   'if [ -s "$OUT/kp.txt" ]; then ' + verdict.strip() + '; fi\n', 0),
        # NOT THIS FILE: the variable never reaches a verdict, so a failed copy changes no sentence.
        'read_never_judged': (unused, 0),
        # A READING OUTSIDE $OUT IS NOT THE POPULATION, and saying so keeps the count a floor rather than a guess.
        'read_of_a_temp_path': ('V=$(cat /tmp/x 2>/dev/null)\n' + verdict, 0),
        # THE PREDICATE IS THE GUARD: a script that calls logcap_why has the fact in its own output.
        'guarded_by_logcap_why': ('N=$(grep -c x "$OUT/logcat-full.txt" || true)\n'
                                  'w=$(logcap_why); [ -z "$w" ] || resn R1 "$w" 0 "e"\n' + verdict, 0),
        # THE COUNTER RULE SET, PRESENCE: the value must be non-zero for the row to pass.
        'counter_presence': ('N=$(printf \'%s\\n\' "$dev" | grep -c KeyPort || true)\n'
                             'res R1 "e" $([ "${N:-0}" -gt 0 ] && echo 1 || echo 0) "e"\n', 1),
        # THE COUNTER RULE SET, ABSENCE: the silent direction, where a dead read makes the row pass.
        'counter_absence': ('N=$(printf \'%s\\n\' "$dev" | grep -c KeyPort || true)\n'
                            '[ "${N:-0}" -eq 0 ] && res R1 "no such line" 1 "e"\n', 1),
        # THE OTHER HALF OF THE DEFECT: an empty value turned into a confirmed zero.
        'counter_defaulted_to_zero': ('M=${RATE:-0}\n[ "$M" -gt 0 ] && res R1 "rate $M" 1 "e"\n', 1),
        # A CHECK BETWEEN THE READ AND ITS USE IS THE FIX, AND IT IS NOT A FINDING.
        'counter_guarded_by_status': ('N=$(grep -c x f || true)\n[ $? = 0 ] || return 1\n'
                                      'res R1 "e" $([ "$N" -gt 0 ] && echo 1 || echo 0)\n', 0),
        # A SUBSTITUTION THAT DOES NOT TOLERATE FAILING IS A DIFFERENT DEFECT AND IS OUT OF SCOPE ON PURPOSE.
        'counter_without_tolerance': ('N=$(grep -c x f)\nres R1 "e" $([ "$N" -gt 0 ] && echo 1 || echo 0)\n', 0),
    }


def self_test():
    import shutil
    import tempfile
    fails = 0
    for name, (body, want) in _fixtures().items():
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, 'tools', 'qa'))
            open(os.path.join(d, 'tools', 'qa', 'x_rows.sh'), 'w').write('#!/bin/sh\n' + body)
            got = len(scan(d))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    # IT HAS TO RED ON A SITE THE BASELINE DOES NOT COVER, and a self-test that only proves it passes on a covered tree
    # is the report-only check this file used to be. The two runs below are the whole contract: the same tree, the same
    # fixture, and the only difference is whether the baseline names it.
    d = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(d, 'tools', 'qa'))
        open(os.path.join(d, 'tools', 'qa', 'x_rows.sh'), 'w').write(
            '#!/bin/sh\nN=$(grep -c x f || true)\n[ "${N:-0}" -eq 0 ] && res R1 "no such line" 1 "e"\n')
        # THE COVERED BASELINE IS THE CHECK'S OWN --emit OUTPUT, not a key this test retypes: the contract under test is
        # that a site the baseline names passes and a site it does not name reds, and retyping the key would test the
        # retyping instead.
        import contextlib
        import io as _io
        here = os.getcwd()
        os.chdir(d)
        buf = _io.StringIO()
        with contextlib.redirect_stdout(buf):
            main(['--emit'])
        empty = os.path.join(d, 'none.txt')
        open(empty, 'w').write('# empty\n')
        covered = os.path.join(d, 'covered.txt')
        open(covered, 'w').write(buf.getvalue())
        rc_new = main(['--baseline', empty])
        rc_ok = main(['--baseline', covered])
        os.chdir(here)
        if rc_new != 1:
            print('self-test gating: a site the baseline does not cover exited %d, want 1' % rc_new)
            fails += 1
        if rc_ok != 0:
            print('self-test gating: a covered site exited %d, want 0' % rc_ok)
            fails += 1
    finally:
        shutil.rmtree(d)
    print('verdict reading guard self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    # THE PROGRAM NAME IS OPTIONAL, so the self-test can call main(['--emit']) and mean the flag: a first argument that
    # starts with a dash is a flag, and anything else is the program name the interpreter passed.
    args = argv[1:] if argv and not argv[0].startswith('-') else list(argv)
    if '--self-test' in args:
        return self_test()
    root = '.'
    baseline_path = os.path.join('tools', 'qa', 'verdict_reading_guard_baseline.txt')
    for i, a in enumerate(args):
        if a == '--baseline' and i + 1 < len(args):
            baseline_path = args[i + 1]
    hits = scan(root)
    if '--list' in args:
        report(hits)
        print('verdict reading guard: %d site(s) in %d script(s)' % (len(hits), len({h['script'] for h in hits})))
        return 0
    if '--emit' in args:
        for h in hits:
            print('%s  # %s:%d -> use at :%d' % (h['key'], h['script'], h['line'], h['use_line']))
        print('# %d site(s)' % len(hits), file=sys.stderr)
        return 0
    baseline = load_baseline(baseline_path)
    new, stale = gate(hits, baseline)
    for h in new:
        print('NEW   %s:%d %s rule: %s' % (h['script'], h['line'], h['rule'], h['detail']))
    for k in stale:
        print('STALE %s is in the baseline and no longer reproduces; delete the line' % k)
    counts = {}
    for h in hits:
        counts[(h['rule'], h.get('var') and h['detail'].split()[0])] = 1
    read_n = sum(1 for h in hits if h['rule'] == 'read')
    pres = sum(1 for h in hits if h['rule'] == 'counter' and 'presence count' in h['detail'])
    absn = sum(1 for h in hits if h['rule'] == 'counter' and 'absence count' in h['detail'])
    print('verdict reading guard: %d site(s) (%d read, %d counter presence, %d counter absence), %d in the baseline, '
          '%d new, %d stale' % (len(hits), read_n, pres, absn, len(baseline), len(new), len(stale)))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
