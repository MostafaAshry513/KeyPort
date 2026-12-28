#!/usr/bin/env python3
"""A row that reads the screen with a raw uiautomator dump and no guard can judge a screen that is not in front of it.

WHY THIS EXISTS. lib/dump.inc.sh:157 has dump_to(), which deletes the device file before the dump so a stale copy cannot
survive, checks the exit code, checks the file exists and is non-empty, checks freshness, refuses rather than skipping
when it cannot read the time, and records the reason in DUMP_REASON. Thirty-nine sites under tools/qa walk past it and
call `adb shell uiautomator dump` themselves. A failed dump leaves the last good screen on the device, so the reader that
follows judges a picture of a state that had already ended, and the row reports a verdict instead of abstaining.

WHAT IT COUNTS, AND WHAT IT DOES NOT. Every place that talks to the device itself, guarded or not. One of the
thirty-eight checks its exit code (land_keyboard_flow.sh:437) and is counted anyway, because the set that can be
ratcheted is the set that is stable under conversion - converting a site changes the row's code, not the site's
existence. The unguarded subset is smaller, one site smaller today, and it shrinks with each conversion; this number is
not that one. A line that reads as "thirty-eight unguarded sites" would be the same mistake this item's own title made
when it added ten shadowing files and forty-three raw sites into one fifty-eight.

WHAT THIS IS. A ratchet, not a conversion. The thirty-nine are existing debt and converting them all in one patch is the
thing that makes a patch unverifiable; the number may only fall, and the commit that converts a site lowers it in the
same commit. From the moment this lands, no NEW raw dump can enter the tree.

THE COUNT IS PER FILE, NOT PER TREE. A tree total of 40 says a site appeared somewhere; a per-file line says which file
grew, and only the second one can be acted on. The ceiling file carries one line per file, and its sum has to equal its
own ceiling= or this check reds on its own arithmetic.

THE EXCLUSION IS A RULE WITH A REASON. tools/qa/raw_dump_subject_rules.txt names the files whose raw dump is deliberate,
in the same `<glob>: <reason>` shape as subject_rules.txt, and a rule whose reason is under six words is ignored - a
fixture exempted by a flag teaches the next person to add another flag.

SCOPE, PRINTED EVERY RUN: shell files under tools/qa outside tools/qa/lib, comment lines excluded, one site per line. A
dump assembled in a variable, or written inside a heredoc that a script passes to another interpreter, is not counted.

USAGE
  raw_dump_check.py                       count the sites, compare with the ceiling this check ships with
  raw_dump_check.py --ratchet FILE        compare with another ceiling file
  raw_dump_check.py --self-test           prove the counting and both reds on fixtures
"""
import argparse
import fnmatch
import glob
import os
import re
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CEILING = os.path.join(HERE, 'raw_dump_ceiling.txt')
RULES = os.path.join(HERE, 'raw_dump_subject_rules.txt')

# THE SITE: the raw dump, whatever names adb. `adb shell uiautomator dump`, `$ADB shell ...`, `${ADB} shell ...`.
SITE = re.compile(r'(?:adb|"?\$\{?ADB\}?"?)\s+shell\s+uiautomator\s+dump')


def rules(path):
    """[(glob, reason)] from a `<glob>: <reason>` file. A rule with no prose reason is not a rule."""
    out = []
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if ':' not in line:
            continue
        glob_, reason = line.split(':', 1)
        if len(reason.split()) < 6:
            continue
        out.append((glob_.strip(), reason.strip()))
    return out


def sites(root, skip):
    """{relpath: [line numbers]} for every raw dump site outside lib, comment lines excluded."""
    out = {}
    for p in sorted(glob.glob(os.path.join(root, 'tools', 'qa', '**', '*.sh'), recursive=True)):
        rel = os.path.relpath(p, root).replace(os.sep, '/')
        if rel.startswith('tools/qa/lib/'):
            continue
        if any(fnmatch.fnmatch(rel, g) or fnmatch.fnmatch(os.path.basename(rel), g) for g, _ in skip):
            continue
        try:
            lines = open(p, encoding='utf-8', errors='replace').read().split('\n')
        except OSError:
            continue
        hits = [i + 1 for i, ln in enumerate(lines) if not ln.lstrip().startswith('#') and SITE.search(ln)]
        if hits:
            out[rel] = hits
    return out


def _ceiling(path):
    ceiling = measurement = None
    per_file = {}
    for line in open(path, encoding='utf-8'):
        s = line.strip()
        if s.startswith('ceiling='):
            ceiling = int(s.split('=', 1)[1].split()[0])
        elif s.startswith('measurement='):
            measurement = s.split('=', 1)[1].strip()
        elif s and not s.startswith('#') and ':' in s:
            name, n = s.rsplit(':', 1)
            if n.strip().isdigit():
                # THE FILE NAMES A PATH AS A READER READS IT, AND THE POPULATION CARRIES ROOT-RELATIVE PATHS. The two
                # have to be the same string or every file reads as one that grew: that was the first version, and it
                # printed 33 rises and 33 falls against a matching ceiling.
                key = name.strip()
                if not key.startswith('tools/qa/'):
                    key = 'tools/qa/' + key
                per_file[key] = int(n)
    if ceiling is None or not measurement:
        raise SystemExit('raw dump: %s needs a ceiling= line and a measurement= line' % path)
    return ceiling, measurement, per_file


def report(root, ratchet):
    skip = rules(RULES)
    found = sites(root, skip)
    total = sum(len(v) for v in found.values())
    print('%d raw dump site(s) over %d file(s) outside tools/qa/lib - every place that calls adb shell uiautomator dump '
          'itself, guarded or not' % (total, len(found)))
    for g, why in skip:
        print('  excluded by rule: %s - %s' % (g, why))
    print('SCOPE: shell files under tools/qa outside tools/qa/lib, comment lines excluded, one site per line; a dump '
          'assembled in a variable or inside a heredoc passed to another interpreter is not counted')
    if not ratchet:
        return 0
    ceiling, measurement, per_file = _ceiling(ratchet)
    print('%d raw dump site(s) against ceiling %d (measurement: %s)' % (total, ceiling, measurement))
    rc = 0
    if sum(per_file.values()) != ceiling:
        print('  RED the ceiling file does not add up: its per-file lines sum to %d and its ceiling= says %d'
              % (sum(per_file.values()), ceiling))
        rc = 1
    grew, fell = [], []
    for rel, lines in sorted(found.items()):
        was = per_file.get(rel, 0)
        if len(lines) > was:
            grew.append('%s: %d -> %d at line(s) %s' % (rel, was, len(lines), ','.join(map(str, lines[was:]))))
        elif len(lines) < was:
            fell.append('%s: %d -> %d' % (rel, was, len(lines)))
    for rel in sorted(set(per_file) - set(found)):
        if per_file[rel]:
            fell.append('%s: %d -> 0' % (rel, per_file[rel]))
    for g in grew:
        print('  RED a raw dump appeared - %s. It reads the last good screen when the dump fails; call dump_to() from '
              'lib/dump.inc.sh instead.' % g)
    for f in fell:
        print('  RED the count fell - %s. Lower the per-file line and ceiling= in the same commit; a ceiling carried '
              'across a tree is a number nobody re-checked.' % f)
    if grew or fell:
        rc = 1
    return rc


def count(root, skip):
    """The number of sites, which is what the ceiling compares. len(sites()) is a file count, not a site count."""
    return sum(len(v) for v in sites(root, skip).values())


def self_test():
    tmp = tempfile.mkdtemp(prefix='rawdump.')
    try:
        qa = os.path.join(tmp, 'tools', 'qa')
        lib = os.path.join(qa, 'lib')
        os.makedirs(lib)
        good = 'dump_to "$1" || return 1\n'
        row = os.path.join(qa, 'a_rows.sh')
        open(row, 'w').write(good)
        assert count(tmp, []) == 0, 'a converted site must not count'
        open(row, 'a').write('adb shell uiautomator dump /sdcard/u.xml >/dev/null\n')
        assert count(tmp, []) == 1, 'a raw dump must count'
        open(row, 'a').write('# adb shell uiautomator dump /sdcard/u.xml\n')
        assert count(tmp, []) == 1, 'a comment must not count'
        open(row, 'a').write('"$ADB" shell uiautomator dump /sdcard/u.xml\n')
        assert count(tmp, []) == 2, 'the same dump through $ADB must count'
        open(os.path.join(lib, 'x.sh'), 'w').write('adb shell uiautomator dump /sdcard/u.xml\n')
        assert count(tmp, []) == 2, 'lib/ is the implementation and must not count'
        open(os.path.join(qa, 'fixture_selftest.sh'), 'w').write('adb shell uiautomator dump /sdcard/u.xml\n')
        assert count(tmp, []) == 3, 'an unexempted fixture must count'
        skip = [('*_selftest.sh', 'a fixture that plants the old shape on purpose as its control case')]
        assert count(tmp, skip) == 2, 'an exempted fixture must not count'
        # THE CEILING ITSELF: one over, one under, one that does not add up, and one that names a file the tree lost.
        os.remove(os.path.join(qa, 'fixture_selftest.sh'))
        ceil = os.path.join(tmp, 'c.txt')
        open(ceil, 'w').write('ceiling=2\nmeasurement=x\n')
        assert report(tmp, ceil) == 1, 'a ceiling with no per-file lines must red on its own arithmetic'
        open(ceil, 'w').write('ceiling=2\nmeasurement=x\na_rows.sh: 2\n')
        assert report(tmp, ceil) == 0, 'a matching ceiling must stay green'
        open(ceil, 'w').write('ceiling=1\nmeasurement=x\na_rows.sh: 1\n')
        assert report(tmp, ceil) == 1, 'a rise must red'
        open(ceil, 'w').write('ceiling=3\nmeasurement=x\na_rows.sh: 3\n')
        assert report(tmp, ceil) == 1, 'a fall must red'
        open(ceil, 'w').write('ceiling=2\nmeasurement=x\na_rows.sh: 2\ngone_rows.sh: 0\n')
        assert report(tmp, ceil) == 0, 'a per-file line at zero is not a fall'
        open(ceil, 'w').write('ceiling=3\nmeasurement=x\na_rows.sh: 2\ngone_rows.sh: 1\n')
        assert report(tmp, ceil) == 1, 'a file that left the tree must red as a fall'
        print('raw dump self-test: 6 counting cases, 6 ceiling cases, all as expected')
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--ratchet', metavar='FILE')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if a.ratchet and not os.path.exists(a.ratchet):
        sys.stderr.write('raw dump: --ratchet names %s, which does not exist - it wants the path to a ceiling file, not '
                         'a number (this check ships with tools/qa/raw_dump_ceiling.txt)\n' % a.ratchet)
        return 2
    return report(ROOT, a.ratchet)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
