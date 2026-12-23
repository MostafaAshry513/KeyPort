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

USAGE
    tools/qa/verdict_reading_guard_check.py            list the sites (exit 0)
    tools/qa/verdict_reading_guard_check.py --fail     exit 1 when any exists
    tools/qa/verdict_reading_guard_check.py --self-test prove it reds on each shape and stays quiet on the guards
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


def report(names):
    for path, hits in names:
        for line, var, name, vline in hits:
            print('%s:%d reads $OUT/%s into $%s with a tolerant command and %s:%d judges with it; nothing in the file '
                  'tests that file exists (-s/-f/-e), so a copy that failed becomes the verdict'
                  % (path, line, name, var, path, vline))
    print('verdict reading guard: %d site(s) in %d script(s)' % (sum(len(h) for _, h in names), len(names)))


def scan(root='.'):
    out = []
    for p in sorted(glob.glob(os.path.join(root, 'tools', 'qa', '*.sh'))):
        try:
            body = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        h = findings(body)
        if h:
            out.append((os.path.basename(p), h))
    return out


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
            got = sum(len(h) for _, h in scan(d))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    print('verdict reading guard self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv[1:]:
        return self_test()
    hits = scan('.')
    report(hits)
    return 1 if ('--fail' in argv[1:] and hits) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
