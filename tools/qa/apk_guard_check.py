#!/usr/bin/env python3
"""Every leg that takes the APK from a positional argument must refuse a flag there, through lib/apk_arg.inc.sh.

WHY. 102 of the 107 legs under tools/qa assigned the APK with a bare `APK=$1`, so `lsp_typedef_rows.sh --selftest` set
APK to the string "--selftest" and ran the row against a device, printing cells; nothing failed and nothing said the flag
had been ignored. A leg invoked as `script.sh <apk> --flag` is the same mistake one argument later.

WHAT IT ASKS, per leg:
  * it sources tools/qa/lib/apk_arg.inc.sh (at the depth its own directory needs)
  * it assigns APK with `APK=$(apk_arg "$@") || exit 2` - the `||` is load-bearing, because `exit` inside a command
    substitution ends only the subshell, and without it the leg continues with an empty APK
A file that assigns APK from a positional and does neither is a finding, unless it is in apk_guard_exempt.txt with a
reason. An exemption that has started calling the guard is a stale line and a finding, so the list can only shrink.

Usage:
  python3 tools/qa/apk_guard_check.py              # check the tree
  python3 tools/qa/apk_guard_check.py --self-test  # prove the check can red
"""
import glob
import os
import re
import subprocess
import sys

QA = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(QA, 'lib', 'apk_arg.inc.sh')
EXEMPT = os.path.join(QA, 'apk_guard_exempt.txt')

# A LEG IS A SCRIPT THAT TAKES THE APK FROM ITS POSITIONAL ARGUMENTS, in either shape: the old bare assignment or the
# guarded one. Matching only the old shape would let a new leg be written with neither and never be looked at.
LEG = re.compile(r'APK=(?:\$1|"\$1"|\$\{1|\$\(apk_arg|"\$\(apk_arg)')
GUARDED = 'APK=$(apk_arg "$@") || exit 2'
# A LEG THAT CAN RUN ITS OWN CASES WITHOUT A DEVICE MUST STILL BE ABLE TO. The guard refuses a leading `-`, which is right
# for an APK and wrong for the leg's own --selftest mode: on 2026-12-25 lsp_refs_rows.sh took the guard above its
# --selftest branch and its 29 cases became unreachable - `script.sh --selftest` printed the guard's refusal instead. This
# check proved the guard was there and said nothing about the leg being able to measure itself, which is the question a
# reader actually has. So the order is checked too: a leg with a self-test branch keeps the guard after it.
SELFTEST_BRANCH = re.compile(r'^(?:if\s+\[\s*"?\$\{?1:?-?\}?"?\s*=\s*--selftest\s*\]|case\s+"?\$\{?1:?-?\}?"?\s+in)', re.M)
SOURCED = re.compile(r'\.\s+"\$\(dirname "\$0"\)/(?:\.\./)*lib/apk_arg\.inc\.sh"')


def legs(paths=None):
    paths = paths or sorted(glob.glob(os.path.join(QA, '**', '*.sh'), recursive=True))
    out = []
    for p in paths:
        if os.path.abspath(p) == os.path.abspath(LIB):
            continue
        try:
            text = open(p, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        if LEG.search(text):
            out.append((p, text))
    return out


def exemptions(path=EXEMPT):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.split('#', 1)[0].strip()
        if line:
            out[os.path.abspath(line)] = line
    return out


def source_depth_ok(path, text):
    """Whether the source line resolves, from THIS file's own directory, to a lib/apk_arg.inc.sh that exists.

    The depth is the point: a leg at tools/qa/maestro/run_maestro.sh that says `$(dirname "$0")/lib/...` names a path that
    is not there, and the failure only appears at run time as a command not found. Resolving the path the way bash would
    is what catches it, rather than comparing against one expected spelling.
    """
    m = SOURCED.search(text)
    if not m:
        return False
    rel = m.group(0).split('"$(dirname "$0")/')[1].rsplit('"', 1)[0]
    return os.path.exists(os.path.join(os.path.dirname(os.path.abspath(path)), rel))


def problems(paths=None, exempt=None):
    exempt = exemptions() if exempt is None else exempt
    out = []
    seen = set()
    for p, text in legs(paths):
        rel = os.path.relpath(p)
        if not GUARDED in text:
            if os.path.abspath(p) in exempt:
                seen.add(os.path.abspath(p))
            else:
                out.append('%s: takes the APK from a positional and never refuses a flag there - source '
                           'lib/apk_arg.inc.sh and assign APK=$(apk_arg "$@") || exit 2' % rel)
            continue
        if not source_depth_ok(p, text):
            out.append('%s: calls apk_arg() but does not source lib/apk_arg.inc.sh at its own depth, so the call is a '
                       'command not found at run time' % rel)
        if os.path.abspath(p) in exempt:
            out.append('%s: is listed in apk_guard_exempt.txt and now calls the guard - delete its line, the list may '
                       'only shrink' % rel)
        branch = SELFTEST_BRANCH.search(text)
        if branch and text.index(GUARDED) < branch.start():
            out.append('%s: runs the APK guard above its own --selftest branch, so the leg cannot run its cases without a '
                       'device - `%s --selftest` meets the guard and is refused as a bad APK. Move the guard below the '
                       'branch: a leg with a self-test must be able to run it'
                       % (rel, os.path.basename(p)))
    for abs_path, rel in exempt.items():
        if abs_path not in seen and not os.path.exists(abs_path):
            out.append('%s: listed in apk_guard_exempt.txt and does not exist' % rel)
    return out


def guard_answer(args, lib=None):
    """What apk_arg answers for these arguments, run for real: (exit status, stderr)."""
    r = subprocess.run(['bash', '-c', '. "%s"; apk_arg "$@"' % (lib or LIB), '_'] + list(args),
                       capture_output=True, text=True)
    return r.returncode, r.stderr


def refused(args, lib=None):
    """Whether the guard refuses these arguments - THE DECISION THIS CHECK EXISTS FOR, asked of the guard itself.

    Declared as this subject's target in helper_targets.py. The walk breaks the comparison below and requires the
    self-test to red, which is the fixture looking at the refusal rather than at its own expectation: a subject whose
    sabotage cannot reach the thing it claims to test stays green over a guard that stopped refusing, which is the shape
    that cost two other re-cuts tonight.
    """
    rc, _err = guard_answer(args, lib)
    return rc == 2


def self_test():
    ok = bad = 0

    def case(name, got, want):
        nonlocal ok, bad
        if got == want:
            ok += 1
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (got %r, want %r)' % (name, got, want))

    import shutil
    import tempfile
    # THE FIXTURES MIRROR THE TREE'S SHAPE - a fake tools/qa with its own lib/ - so the depth rule is exercised the way it
    # runs, not against a temp directory whose relation to the real lib is a coincidence.
    d = tempfile.mkdtemp(prefix='apk-guard-')
    lib = os.path.join(QA, 'lib', 'apk_arg.inc.sh')
    fake_qa = os.path.join(d, 'tools', 'qa')
    os.makedirs(os.path.join(fake_qa, 'lib'), exist_ok=True)
    shutil.copy(lib, os.path.join(fake_qa, 'lib', 'apk_arg.inc.sh'))

    def leg(name, body, depth=0):
        sub = fake_qa
        for _ in range(depth):
            sub = os.path.join(sub, 'nested')
        os.makedirs(sub, exist_ok=True)
        p = os.path.join(sub, name)
        open(p, 'w', encoding='utf-8').write(body)
        return p

    bare = leg('bare.sh', '#!/bin/bash\nAPK=$1; OUT=${2:-qa-out}\n')
    guarded = leg('guarded.sh', '#!/bin/bash\n. "$(dirname "$0")/lib/apk_arg.inc.sh"\nAPK=$(apk_arg "$@") || exit 2\n')
    # A CALL WITHOUT THE `||` IS THE DEFECT THE GUARD EXISTS TO PREVENT, so a leg that has the call and not the status
    # check must still red.
    no_or = leg('no_or.sh', '#!/bin/bash\nAPK=$(apk_arg "$@")\n')
    deep = leg('deep.sh', '#!/bin/bash\n. "$(dirname "$0")/../../lib/apk_arg.inc.sh"\nAPK=$(apk_arg "$@") || exit 2\n',
               depth=2)
    shallow = leg('shallow.sh', '#!/bin/bash\n. "$(dirname "$0")/lib/apk_arg.inc.sh"\nAPK=$(apk_arg "$@") || exit 2\n',
                  depth=2)

    case('a leg that never refuses a flag is a finding',
         len([p for p in problems([bare], {}) if p.startswith(os.path.relpath(bare))]), 1)
    case('a leg that sources the lib and checks the status is not',
         [p for p in problems([guarded], {}) if p.startswith(os.path.relpath(guarded))], [])
    case('a leg that calls apk_arg without `|| exit 2` is still a finding - the exit only ends the subshell',
         len([p for p in problems([no_or], {}) if p.startswith(os.path.relpath(no_or))]), 1)
    case('a leg two directories down that names the lib at its own depth is not a finding',
         [p for p in problems([deep], {}) if 'does not source' in p], [])
    case('a leg two directories down that names it one level short is a finding - the path is not there',
         len([p for p in problems([shallow], {}) if 'does not source' in p]), 1)
    case('an exemption covers a leg that has not taken the guard yet',
         problems([bare], {os.path.abspath(bare): 'x'}), [])
    case('an exemption whose leg has taken the guard is a stale line and a finding',
         len([p for p in problems([guarded], {os.path.abspath(guarded): 'x'}) if 'delete its line' in p]), 1)

    # THE ORDER, because a guard above the leg's own self-test branch makes the leg unable to measure itself - the shape
    # that took lsp_refs_rows.sh's 29 cases off the device-free path for one night.
    early = leg('early.sh', '#!/bin/bash\n. "$(dirname "$0")/lib/apk_arg.inc.sh"\n'
                            'APK=$(apk_arg "$@") || exit 2\nif [ "${1:-}" = --selftest ]; then selftest; exit $?; fi\n')
    late = leg('late.sh', '#!/bin/bash\n. "$(dirname "$0")/lib/apk_arg.inc.sh"\n'
                          'if [ "${1:-}" = --selftest ]; then selftest; exit $?; fi\nAPK=$(apk_arg "$@") || exit 2\n')
    case('a guard above the self-test branch is a finding',
         len([p for p in problems([early], {}) if 'cannot run its cases without a device' in p]), 1)
    case('and it names the leg',
         len([p for p in problems([early], {}) if os.path.basename(early) in p]), 1)
    case('a guard below the self-test branch is not',
         [p for p in problems([late], {}) if 'cannot run its cases' in p], [])

    # THE GUARD ITSELF, RUN THROUGH refused(), which is the declared target. Both positions, because
    # `script.sh <apk> --flag` is as wrong as `script.sh --flag`.
    case('a flag in the first position is refused', refused(['--selftest']), True)
    case('a flag in the second position is refused', refused(['/tmp/x.apk', '--flag']), True)
    case('an apk and an outdir pass through', refused(['/tmp/x.apk', 'qa-out']), False)
    case('no argument is not the guard\'s business', refused([]), False)
    _rc, err = guard_answer(['--selftest'])
    case('the refusal names the token it refused', '--selftest' in err, True)
    print('apk guard check self-test: %d of %d cases as expected' % (ok, ok + bad))
    return 0 if bad == 0 else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    bad = problems()
    for p in bad:
        print('  RED %s' % p)
    n = len(legs())
    if bad:
        print('apk guard check: %d leg(s), %d finding(s)' % (n, len(bad)))
        return 1
    print('apk guard check: %d leg(s) take the APK from a positional, every one of them refuses a flag there (%d exempt)'
          % (n, len(exemptions())))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
