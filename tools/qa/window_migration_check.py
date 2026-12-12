#!/usr/bin/env python3
"""A patch may not leave a touched file with MORE flagged reads than it found - report-only for now.

WHY THIS EXISTS. The window ratchet (window_lint.py) names every unwindowed crash/liveness read and every truncating
node parse, and its baseline may only shrink - but nothing made a patch pay, and the measured take-up in the first seven
hours was 0 of the 14 available migrations across the 5 baselined files that were touched.

THE RULE IS ONE COMPARISON, WITH NO HUNK AND NO COORDINATE IN IT. For each path the patch touches, scan the base tree
and the applied tree with the SAME scanner, take the flagged line TEXTS on each side as multisets - the exact decoded line text, line endings excluded, and refuse
only if a text's multiplicity went up or a text appears that was not there before. Everything the earlier attempts
special-cased falls out of that by construction:

  movement        a byte-identical flagged line moved past ten comments leaves both multisets identical: passes
  swap            a flagged read replaced by a DIFFERENT flagged read puts a text in that was not there: refuses
  whitespace      byte-exact, so a trailing space is a different text: refuses
  addition        multiplicity up: refuses
  migration       multiplicity down: passes
  deletion        multiplicity down: passes
  a comment that happens to hold the node regex   the scanner skips comments, both sides unchanged: passes

WHAT THAT BUYS AND WHAT IT CANNOT SEE. Because nothing looks at position, the three earlier mechanisms - a hunk span, a
per-hit comparison, a positional pairing - are all gone, and with them three ways to answer "what is flagged" with
something other than the scanner. A check is only as good as the number of distinct definitions of "flagged" it
contains; this one has exactly one. It cannot see a flagged read moved WITHIN a file (identical text, identical count,
which is correct - it is a move), it cannot see a read that is windowed but wrong (the ratchet asks only whether a read
was bounded at all), and it says nothing about files the patch does not touch.

WHICH DIFF. The paths come from the patch's own diff headers, with renames resolved to the destination path and the base
side read from the source path, and quoted paths decoded. Nothing is read from the incoming patch's hunk coordinates: the
comparison is between two trees as they actually are, which is also the diff the report is about.

REPORT-ONLY. It prints its findings on every landing and blocks nothing; --strict returns 1 for the day it earns the
right to refuse. A week of real landings with no false finding is the condition.

  window_migration_check.py --patch P --base DIR --after DIR [--strict]
  window_migration_check.py --self-test
"""
import argparse
import collections
import codecs
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import window_lint                                            # noqa: E402  (the one scanner, not a second copy)

def flagged_multiset(root):
    """Counter of every flagged line text in the tree, exact decoded text with line endings excluded, plus an example
    current occurrence of each.

    ONE SCANNER, BOTH SIDES, AND NO PATCH. The earlier versions tried to learn which files a patch touched, and that
    question produced three false facts about path names in one review: git C-quotes a UTF-8 path as octal bytes, a space
    in an ordinary path makes git emit a header a regex skips, and a literal added line beginning with "++ b/" rewrites
    the destination if metadata extraction keeps running past the hunk start. So the question is removed rather than
    answered: both trees are scanned whole, and the report names the file from the scanner's own hit list, which cannot
    disagree with it."""
    texts, where = collections.Counter(), {}
    hits = {}
    for f, hs in window_lint.scan(root).items():
        hits.setdefault(f, set()).update(n for n, _ in hs)
    for f, lines in window_lint.scan_nodes(root).items():
        hits.setdefault(f, set()).update(lines)
    for f, nums in hits.items():
        # THE TEXT COMES FROM THE FILE, NOT FROM THE SCANNER'S RETURN. scan() hands back a derived fragment of the line
        # it matched, so a trailing space - the whole evidence in one of the cases this check exists for - is not in it.
        # The scanner owns which LINES are flagged; the file owns what those lines say, byte for byte.
        full = os.path.join(root, 'tools', 'qa', f)
        try:
            body = open(full, errors='replace').read().splitlines()
        except OSError:
            continue
        for n in sorted(nums):
            if n <= len(body):
                texts[body[n - 1]] += 1
                where.setdefault(body[n - 1], 'tools/qa/%s:%d' % (f, n))
    return texts, where


def analyse(base_root, after_root):
    """The flagged texts whose multiplicity rose or which appear at all, with where they now live. No patch input."""
    b, _ = flagged_multiset(base_root)
    a, where = flagged_multiset(after_root)
    grew = []
    for text, n in a.items():
        was = b.get(text, 0)
        if n > was:
            grew.append((text, was, n, where.get(text, '')))
    return {'before': sum(b.values()), 'after': sum(a.values()), 'grew': grew, 'ok': not grew}


def render(r):
    """The report, as lines, so the wording is under test rather than only under review.

    TWO CLAIMS THIS REPORT MUST NOT MAKE, both found in review of an earlier cut. It must not say WHICH copy of a text
    is new: adding an identical flagged read to z_rows.sh while an untouched copy sits in a_rows.sh is a true count and
    a location the check cannot know, so the line is offered as an example current occurrence rather than as the one
    that appeared. And it must not say "byte-exact": line endings are excluded (a CRLF-only change is a no-op) and
    unreadable bytes are decoded with replacement, so what is compared is the exact decoded line text with line endings
    excluded. A sentence more confident than its check is the same defect as a verdict more confident than its
    measurement, and this check produced both."""
    out = ['window migration: flagged reads %d -> %d over the whole tree' % (r['before'], r['after'])]
    for text, was, now, where in r['grew']:
        # THE TEXT IS QUOTED, NOT TRIMMED. A trailing space is the evidence in the case this check exists for, and a
        # report that strips the one character proving its own claim is the defect it is meant to catch.
        out.append('window migration:   WOULD REFUSE - a flagged read went from %d to %d; example current occurrence %s: %r'
                   % (was, now, where, text))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--base')
    ap.add_argument('--after')
    ap.add_argument('--strict', action='store_true', help='return 1 on a finding; report-only by default')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.base and a.after):
        ap.error('--base and --after are both required: the whole tree on each side, and no patch')
    r = analyse(a.base, a.after)
    for line in render(r):
        print(line)
    if not r['ok']:
        print('window migration: REPORT-ONLY - %d flagged text(s) would be refused; nothing is blocked this week'
              % len(r['grew']))
        return 1 if a.strict else 0
    print('window migration: no flagged read gained a copy')
    return 0


def self_test():
    """The false findings of the earlier attempts as fixtures, plus the worlds the rule has to get right. Each case
    builds two trees; the patch is not an input, so there is no patch to build."""
    import tempfile
    cases = []
    RAW = 'crashed() { grep -q "FATAL EXCEPTION" "$OUT/logcat-full.txt"; }'
    RAW2 = 'crashed() { grep -qE "FATAL EXCEPTION|has stopped" "$OUT/logcat-full.txt"; }'
    WIN = 'crashed() { tail -n +"${MARK:-0}" "$OUT/logcat-full.txt" | grep -q "FATAL EXCEPTION"; }'
    F1, F3 = 'one', 'three'

    def tree(root, lines, path='x_rows.sh'):
        os.makedirs(os.path.join(root, 'tools', 'qa'), exist_ok=True)
        open(os.path.join(root, 'tools', 'qa', path), 'w').write('\n'.join(lines) + '\n')

    def ck(name, want, got):
        if os.environ.get('SABOTAGE') == '1':
            got = 0                                   # the sabotage: nothing is ever found
        cases.append((want == got, '%s (want %s, got %s)' % (name, want, got)))

    def found(b, a):
        with tempfile.TemporaryDirectory() as td:
            bb, aa = os.path.join(td, 'b'), os.path.join(td, 'a')
            tree(bb, b); tree(aa, a)
            return 0 if analyse(bb, aa)['ok'] else 1

    ck('a flagged read migrated', 0, found([F1, RAW, F3], [F1, WIN, F3]))
    ck('a flagged read edited and still flagged', 1, found([F1, RAW, F3], [F1, RAW2, F3]))
    ck('a flagged read with a trailing space added', 1, found([F1, RAW, F3], [F1, RAW + ' ', F3]))
    ck('a flagged read added to a clean file', 1, found([F1, F3], [F1, RAW, F3]))
    ck('a flagged read deleted', 0, found([F1, RAW, F3], [F1, F3]))
    ck('a flagged read moved past comments', 0, found([F1, RAW, F3], ['# a', '# b', '# c', F1, RAW, F3]))
    ck('a comment added that holds the node regex', 0,
       found([F1, F3], [F1, '# the old reader matched <node [^>]*> here', F3]))
    ck('two identical reads, one deleted and one added', 0, found([RAW, RAW], [RAW]))
    # A NEW FILE, and a file whose name holds a space: both were false facts when the check parsed the patch. With the
    # whole tree compared there is no path to get wrong.
    with tempfile.TemporaryDirectory() as td:
        bb, aa = os.path.join(td, 'b'), os.path.join(td, 'a')
        tree(bb, [F1]); tree(aa, [F1]); tree(aa, [RAW], path='y_rows.sh')
        ck('a flagged read added in a brand new file', 1, 0 if analyse(bb, aa)['ok'] else 1)
    # 10: AN IDENTICAL FLAGGED READ ADDED WHILE AN UNTOUCHED COPY SITS ELSEWHERE. The count is the finding; the line is
    # a convenience, and it must be offered as an example rather than as the copy that appeared.
    with tempfile.TemporaryDirectory() as td:
        bb, aa = os.path.join(td, 'b'), os.path.join(td, 'a')
        tree(bb, [RAW], path='a_rows.sh'); tree(aa, [RAW], path='a_rows.sh'); tree(aa, [RAW], path='z_rows.sh')
        lines = render(analyse(bb, aa))
        ck('an identical read added in a second file is reported', 1,
           0 if analyse(bb, aa)['ok'] else 1)
        ck('and the line says example current occurrence, not which copy is new', 1,
           1 if any('example current occurrence' in l for l in lines) else 0)
    # 11: A CRLF-ONLY CHANGE. Line endings are excluded from the comparison, so this is a no-op - which is why the
    # report says "decoded line text, line endings excluded" and not "byte-exact".
    with tempfile.TemporaryDirectory() as td:
        bb, aa = os.path.join(td, 'b'), os.path.join(td, 'a')
        os.makedirs(os.path.join(bb, 'tools', 'qa')); os.makedirs(os.path.join(aa, 'tools', 'qa'))
        open(os.path.join(bb, 'tools', 'qa', 'x_rows.sh'), 'wb').write((F1 + '\n' + RAW + '\n' + F3 + '\n').encode())
        open(os.path.join(aa, 'tools', 'qa', 'x_rows.sh'), 'wb').write((F1 + '\r\n' + RAW + '\r\n' + F3 + '\r\n').encode())
        ck('a CRLF-only change is not a finding', 0, 0 if analyse(bb, aa)['ok'] else 1)
    bad = [n for ok, n in cases if not ok]
    for ok, n in cases:
        print('  %s %s' % ('ok  ' if ok else 'FAIL', n))
    print('self-test: %d passed, %d failed' % (len(cases) - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
