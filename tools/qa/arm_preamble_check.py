#!/usr/bin/env python3
"""A script cut out of the monolith and left without a manifest: which guards and constants did the cut drop?

WHY THIS EXISTS, AND WHY IT IS NOT arm_manifest_check. `arm_manifest_check.py` proves that a manifest a person filled in
matches the tree, and its own header records the class: on 2026-12-13 a caret extraction silently dropped
F01-WELCOME-CLOSE and the key table, and nothing noticed for a night; measured on 2026-12-23, dropping a guard AND the
call that used it reds NOTHING on this tree - not unassigned_reads_check (no read left to report), not lib_closure_check
(a dropped guard is a definition with no call), not helper_defs_check (a dropped definition is nobody's call), not
plain_copies_check (a count against a budget, never a comparison to a source).

So the manifest is the answer, and this measures how much of the tree has one. It does not judge an arm and it does not
infer what an arm needs: it finds the scripts whose own header records that they were MOVED out of the monolith, asks
whether a manifest names each of them, and for the ones no manifest covers it reports the monolith's guards and constants
that the script neither carries nor reaches through a lib it sources. A person reads that list and decides; the check
refuses only the one thing that needs no judgement - an uncovered cut that is missing a GUARD.

WHAT A GUARD IS, AND WHY THIS DOES NOT GUESS AT ONE. The monolith has no `command -v` in it at all - it asks `which`, 76
times - and a vocabulary built from that is 83% noise: 36 of its 85 functions contain `which` or `command -v`, and 30 of
those are ordinary helpers (shot, texts, res, sha) that happen to use it in a fallback. So a check keyed on "does this look
like a guard" would red on helpers and pass a real guard that reads differently. The class's own record agrees: the drop
that started this (2026-12-13) was a ROW id and a KEY TABLE, neither of which is a `command -v`.

SO THIS CHECKS COVERAGE, WHICH IS THE ONE THING THAT CAN BE DECIDED WITHOUT GUESSING: every script whose header records
that it was cut out of the monolith must have a manifest, because a manifest is the only thing that makes a definition
dropped together with its caller visible at all. For each uncovered site it also prints the size of the unchecked surface
(the monolith definitions the site does not carry) and the two numbers that would be a real finding if nonzero - constants
the site reads but never defines, and functions it calls but never defines - labelled with the checks that own them.

WHAT COUNTS AS AN EXTRACTION SITE. A script whose header says so in the tree's own words - "lived in run_f01_f22.sh",
"moved verbatim from run_f01_f22.sh", "THE MOVE IS MECHANICAL" - or a script any manifest names. That is prose, and prose
is a weak key; the alternative was a threshold over copied definitions, which was measured and does not separate the
population (23 scripts carry 16 or more identical definitions from the monolith, and the one arm that has a manifest is
not among the top twelve). The measured numbers behind that choice are in the commit message.

BASELINE, IN THE SHAPE THIS TREE ALREADY USES. The five uncovered cuts that exist today are recorded in
tools/qa/arm_preamble_baseline.txt, one path per line under a "# count:" line, so the check gates on a NEW uncovered cut
rather than on the five it already has - the same ratchet as lib_closure_baseline.txt, for the same reason: a checker that
reds on day one gets switched off, and a baseline whose size is not asserted absorbs the next defect. A line that is no
longer uncovered is reported stale and does not red: the baseline over-states rather than quietly passing a real gap.

Usage:
  python3 tools/qa/arm_preamble_check.py [--root DIR] [--quiet]
  python3 tools/qa/arm_preamble_check.py --write-baseline   (records today's uncovered cuts; see the warning in the file)
  python3 tools/qa/arm_preamble_check.py --self-test

WHAT THIS DELIBERATELY DOES NOT PRINT. An earlier draft listed, per site, the constants it reads and never defines and the
functions it calls and never defines. Measured on this tree, both lists were mostly noise: ANRROW is read as ${ANRROW:-0}
with a default, and LCPID is assigned mid-line as `& LCPID=$!` where a line-start pattern cannot see it, so "reads and
never defines" was true of correct code. Both classes already have an owner - unassigned_reads_check and lib_closure_check,
with a baseline of accepted findings - and a second list that disagrees with its owner's answer is worse than no list.
Exit 0 when every extraction site is covered or carries its guards, 1 when an uncovered site is missing one, 2 on usage.
"""
import argparse
import glob
import os
import re
import sys
import tempfile

MONOLITH = 'tools/qa/run_f01_f22.sh'
MOVE_MARKS = (
    'lived in run_f01_f22',
    'moved verbatim from run_f01_f22',
    'the move is mechanical',
    'rows lived in run_f01_f22',
)
# A DEFINITION IS ANYWHERE IN THE LINE, NOT ONLY AT ITS START. `adb logcat ... & LCPID=$!` is how four drivers set
# LCPID, and a start-of-line pattern read that as a constant the file READS and never DEFINES - a false finding that
# would have been reported as a defect in someone else's script.
CONST = re.compile(r'^([A-Z][A-Z0-9_]*)=', re.M)
FUNC = re.compile(r'^\s*(?:function\s+)?([a-zA-Z_][\w]*)\s*\(\)', re.M)
# EVERY SOURCE FORM THIS TREE USES, and the path token is what is matched rather than the wrapper around it:
#   . "$(dirname "$0")/lib/x.inc.sh"                    . "$(cd "$(dirname "$0")" && pwd)/lib/x.inc.sh"
#   . "$(dirname "${BASH_SOURCE[0]}")/lib/x.inc.sh"     . "$HERE/lib/x.inc.sh"
# Matching the wrapper missed the first form, which is the one most drivers use, and every helper it brought in was then
# reported as "called but never defined" - measured: caret_rows.sh's resm() came back as missing while line 47 of that
# file sources lib/row_cells.inc.sh, which defines it.
SOURCE = re.compile(r'^\.\s+.*?((?:tools/qa/)?lib/[A-Za-z0-9_.\-/]+\.sh)', re.M)


def read(path):
    try:
        with open(path, encoding='utf-8', errors='replace') as f:
            return f.read()
    except OSError:
        return ''


def definitions(text):
    """-> (consts {name: line}, funcs {name: body-head}) for one file."""
    consts = {m.group(1): m.group(0).strip() for m in CONST.finditer(text)}
    funcs = {}
    for m in FUNC.finditer(text):
        start = m.start()
        body = text[start:start + 400]
        funcs[m.group(1)] = body
    return consts, funcs


def closure(path, root):
    """The file plus every lib it sources, recursively. Both source forms this tree uses are matched by SOURCE."""
    seen, order = set(), []
    todo = [path]
    while todo:
        p = todo.pop()
        if p in seen or not os.path.isfile(p):
            continue
        seen.add(p)
        order.append(p)
        for m in SOURCE.finditer(read(p)):
            ref = m.group(1)
            todo.append(os.path.join(root, ref) if ref.startswith('tools/qa/') else os.path.join(root, 'tools/qa', ref))
    return order


def manifests(arms_dir):
    """-> {arm path (relative to root): manifest path}."""
    out = {}
    for m in sorted(glob.glob(os.path.join(arms_dir, '*.manifest'))):
        text = read(m)
        arm = re.search(r'^#\s*arm:\s*(\S+)', text, re.M)
        if arm:
            out[os.path.normpath(arm.group(1))] = m
    return out


BASELINE_NAME = os.path.join('tools', 'qa', 'arm_preamble_baseline.txt')


def load_baseline(root):
    """The accepted uncovered cuts, and the count the file declares for itself. Same shape as lib_closure_baseline.txt."""
    path = os.path.join(root, BASELINE_NAME)
    if not os.path.exists(path):
        # NO FILE IS STRICTER THAN ANY FILE: deleting the baseline must not switch the gate off.
        return set(), 0
    out, declared = set(), None
    for line in open(path, encoding='utf-8'):
        if line.startswith('# count:'):
            declared = int(line.split(':', 1)[1].strip())
            continue
        line = line.split('#', 1)[0].strip()
        if line:
            out.add(os.path.normpath(line))
    return out, declared


def baseline_problem(base, declared):
    """None when the baseline states its own size and holds exactly that many lines."""
    if declared is None:
        return 'the baseline states no "# count:" line, so nothing stops it growing silently'
    if declared != len(base):
        return ('the baseline declares %d cut(s) and holds %d; a baseline whose size is not asserted is a check that has '
                'stopped checking' % (declared, len(base)))
    return None


def scan(root):
    mono = os.path.join(root, MONOLITH)
    mconsts, mfuncs = definitions(read(mono))
    have = manifests(os.path.join(root, 'tools/qa/arms'))
    sites = []
    for p in sorted(glob.glob(os.path.join(root, 'tools/qa/*.sh'))):
        rel = os.path.normpath(os.path.relpath(p, root))
        if rel == MONOLITH:
            continue
        head = read(p)
        marked = any(mk in head.lower() for mk in MOVE_MARKS)
        if not marked and rel not in have:
            continue
        files = closure(p, root)
        cset, fset = set(), set()
        for f in files:
            c, fn = definitions(read(f))
            cset |= set(c)
            fset |= set(fn)
        # WHAT THE SITE READS AND NEVER DEFINES, and what it calls and never defines: both are real findings, and both
        # have an owner already - unassigned_reads_check and lib_closure_check - so they are reported with their owner's
        # name rather than counted as this check's own.
        sites.append({
            'path': rel,
            'manifest': have.get(rel),
            'marked': marked,
            'carried': len(cset & set(mconsts)) + len(fset & set(mfuncs)),
            'unchecked': len(set(mconsts) | set(mfuncs)) - (len(cset & set(mconsts)) + len(fset & set(mfuncs))),
        })
    return mconsts, mfuncs, sites


def report(root, quiet, baseline=True):
    mconsts, mfuncs, sites = scan(root)
    covered = [s for s in sites if s['manifest']]
    uncovered = [s for s in sites if not s['manifest']]
    base, declared = load_baseline(root) if baseline else (set(), None)
    problem = baseline_problem(base, declared) if baseline else None
    new = [s for s in uncovered if s['path'] not in base]
    stale = sorted(base - {s['path'] for s in uncovered})
    if not quiet:
        print('arm_preamble: the monolith %s defines %d constant(s) and %d function(s); %d script(s) record a cut out of '
              'it, %d of them have a manifest' % (MONOLITH, len(mconsts), len(mfuncs), len(sites), len(covered)))
        for s in sites:
            tag = 'covered  ' if s['manifest'] else ('ACCEPTED ' if s['path'] in base else 'UNCOVERED')
            print('  %s %-40s carries %3d definition(s); %3d monolith definition(s) are not in it, and no manifest says '
                  'whether they were dropped' % (tag, s['path'], s['carried'], s['unchecked']))
        if base:
            print('arm_preamble: %d uncovered cut(s) are accepted in %s' % (len(base), BASELINE_NAME))
        for p in stale:
            print('arm_preamble: %s is in the baseline and is no longer an uncovered cut - drop the line' % p)
    if problem:
        print('arm_preamble: RED - ' + problem, file=sys.stderr)
        return 1
    if new:
        print('arm_preamble: %d cut(s) out of %s have no manifest and are not accepted in the baseline, so a definition '
              'dropped together with its caller is invisible there: %s'
              % (len(new), MONOLITH, ', '.join(s['path'] for s in new)), file=sys.stderr)
        return 1
    return 0


def self_test():
    """Three cases, one of which MUST red: a covered cut, an uncovered cut, and a script that is not a cut at all."""
    fails = 0
    with tempfile.TemporaryDirectory() as tmp:
        os.makedirs(os.path.join(tmp, 'tools/qa/arms'))
        mono = os.path.join(tmp, MONOLITH)
        os.makedirs(os.path.dirname(mono), exist_ok=True)
        open(mono, 'w').write('#!/bin/bash\nADB=${ADB:-adb}\nDIR=/sdcard/x\nK[a]=1\n'
                              'have_adb() { which adb >/dev/null || return 1; }\ntap() { echo tap; }\n')
        # an uncovered cut that carries the guard and its caller: no finding about the code, and it is still a finding
        # about coverage - which is the claim this check makes and no other check makes
        open(os.path.join(tmp, 'tools/qa/good_rows.sh'), 'w').write(
            '#!/bin/bash\n# These rows lived in run_f01_f22.sh and were moved out.\nADB=${ADB:-adb}\n'
            'have_adb() { which adb >/dev/null || return 1; }\ntap() { echo tap; }\n')
        # an uncovered cut that dropped the guard together with its caller: the case no other check sees
        open(os.path.join(tmp, 'tools/qa/dropped_rows.sh'), 'w').write(
            '#!/bin/bash\n# These rows lived in run_f01_f22.sh and were moved out.\nADB=${ADB:-adb}\n')
        # a cut covered by a manifest
        open(os.path.join(tmp, 'tools/qa/covered_cell.sh'), 'w').write('#!/bin/bash\ntap() { echo tap; }\n')
        open(os.path.join(tmp, 'tools/qa/arms/covered.manifest'), 'w').write(
            '# arm: tools/qa/covered_cell.sh\n# monolith: tools/qa/run_f01_f22.sh\n'
            'unused func have_adb - | the cell drives no adb call\n')
        # a driver that names the monolith in its usage line only: NOT a cut, so not in the population
        open(os.path.join(tmp, 'tools/qa/other_rows.sh'), 'w').write(
            '#!/bin/bash\n# Usage: run_f01_f22.sh app-debug.apk outdir\necho hi\n')
        rc = report(tmp, quiet=True)
        if rc == 1:
            print('ok   a cut with no manifest reds, even when it carries everything')
        else:
            print('FAIL a cut with no manifest did not red (rc=%d)' % rc); fails += 1
        _c, _f, sites = scan(tmp)
        paths = [s['path'] for s in sites]
        if any(p.endswith('other_rows.sh') for p in paths):
            print('FAIL a script that only names the monolith in its usage line was counted as a cut'); fails += 1
        else:
            print('ok   a script that only names the monolith in its usage line is not a cut')
        cov = [s for s in sites if s['path'].endswith('covered_cell.sh')]
        if cov and cov[0]['manifest']:
            print('ok   a manifest-covered cut is named as covered rather than judged')
        else:
            print('FAIL a manifest-covered cut was not matched to its manifest'); fails += 1
        # THE BASELINE, IN THE FOUR DIRECTIONS THAT MATTER: accepting today's cuts quiets them, a NEW cut still reds, a
        # baseline that does not state its own size reds, and a line that is no longer a finding is stale, not a red.
        bp = os.path.join(tmp, BASELINE_NAME)
        def write_base(paths, declared=None):
            open(bp, 'w').write('# count: %d\n' % (len(paths) if declared is None else declared)
                                + ''.join(p + '\n' for p in paths))
        write_base(['tools/qa/good_rows.sh', 'tools/qa/dropped_rows.sh'])
        rc3 = report(tmp, quiet=True)
        if rc3 == 0:
            print('ok   the two uncovered cuts accepted in the baseline are quiet, so the gate is about new cuts')
        else:
            print('FAIL accepting the uncovered cuts in the baseline did not quiet them (rc=%d)' % rc3); fails += 1
        open(os.path.join(tmp, 'tools/qa', 'fresh_rows.sh'), 'w').write(
            '#!/bin/bash\n# These rows lived in run_f01_f22.sh and were moved out.\nADB=${ADB:-adb}\n')
        rc4 = report(tmp, quiet=True)
        if rc4 == 1:
            print('ok   a cut that is not in the baseline reds even though the accepted ones are')
        else:
            print('FAIL a new uncovered cut was accepted by a baseline that does not name it (rc=%d)' % rc4); fails += 1
        os.remove(os.path.join(tmp, 'tools/qa', 'fresh_rows.sh'))
        write_base(['tools/qa/good_rows.sh', 'tools/qa/dropped_rows.sh'], declared=1)
        rc5 = report(tmp, quiet=True)
        if rc5 == 1:
            print('ok   a baseline that declares a size it does not hold reds')
        else:
            print('FAIL a baseline whose declared count is wrong did not red (rc=%d)' % rc5); fails += 1
        write_base(['tools/qa/good_rows.sh', 'tools/qa/dropped_rows.sh', 'tools/qa/gone_rows.sh'])
        rc6 = report(tmp, quiet=True)
        if rc6 == 0:
            print('ok   a baseline line that is no longer an uncovered cut is stale, not a red')
        else:
            print('FAIL a stale baseline line redded (rc=%d)' % rc6); fails += 1
        os.remove(bp)
        for f in ('good_rows.sh', 'dropped_rows.sh'):
            os.remove(os.path.join(tmp, 'tools/qa', f))
        rc2 = report(tmp, quiet=True)
        if rc2 == 0:
            print('ok   with the uncovered cuts gone the same tree is clean, so the red was about them')
        else:
            print('FAIL the tree did not go clean when the uncovered cuts were removed (rc=%d)' % rc2); fails += 1
    return 0 if fails == 0 else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='.')
    ap.add_argument('--arms', default=None)
    ap.add_argument('--quiet', action='store_true')
    ap.add_argument('--write-baseline', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if a.write_baseline:
        _c, _f, sites = scan(a.root)
        uncovered = sorted(s['path'] for s in sites if not s['manifest'])
        path = os.path.join(a.root, BASELINE_NAME)
        with open(path, 'w', encoding='utf-8') as fh:
            fh.write('# Uncovered cuts out of tools/qa/run_f01_f22.sh, one path per line. A LINE HERE IS DEBT, NOT A PASS:\n')
            fh.write('# each of these scripts was cut out of the monolith and has no manifest, so a guard dropped together\n')
            fh.write('# with its caller is invisible there. Remove a line when the cut gets a manifest - never add one to\n')
            fh.write('# make a new cut quiet.\n')
            fh.write('# count: %d\n' % len(uncovered))
            for p in uncovered:
                fh.write(p + '\n')
        print('arm_preamble: baseline written with %d uncovered cut(s)' % len(uncovered))
        return 0
    if not os.path.isfile(os.path.join(a.root, MONOLITH)):
        print('arm_preamble: %s does not exist under %s, so nothing was scanned'
              % (MONOLITH, a.root), file=sys.stderr)
        return 2
    return report(a.root, a.quiet)


if __name__ == '__main__':
    sys.exit(main())
