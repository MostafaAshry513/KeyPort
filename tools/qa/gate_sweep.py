#!/usr/bin/env python3
"""What is red on this head, as a list: one line per gate, its exit code and the line that carries the finding.

WHY THIS EXISTS. On 2026-12-28 a note said "fourteen reds on 38115ef4" and it shaped four hours of judgement about
which reds belonged to a landing and which were main's noise. When somebody finally went to re-measure it, the script
that produced the number did not exist in any reachable git object - it had been a loose file on a machine that was
gone. The list could not be asked for twice, so nobody could tell whether a red was theirs, and two of the fourteen
were not red at either head anybody could check.

So the number is not the deliverable and neither is a baseline to diff against. This is: one command that runs the
gates and prints what each one said, at whatever head you are on, with a missing script reported as missing rather
than as a red - a file that is not there measured nothing, and a red that means "not found" is the same silent
substitution the rest of this suite is written against.

WHAT IT READS. host_all.CHECKS, the registry the host job runs, at run time. Nothing here re-declares a subject: a
second list would drift from the first and the drift would be invisible. An entry whose argv names a script under
tools/qa is run as that script; an entry whose argv is a shell one-liner is run as the one-liner, because that is what
host_all does with it.

WHAT IT DOES NOT DO. It does not compare against a baseline, decide which reds are acceptable, or know which reds are
a reader's fault rather than the code's. A red is printed as a red. The judgement about whose it is belongs in the
todo, not in the tool that measures.

USAGE
  python3 tools/qa/gate_sweep.py              run every subject, print one line each, exit 1 if any is red
  python3 tools/qa/gate_sweep.py --quick      the checkers that carry the matrix and the instruments, in seconds
  python3 tools/qa/gate_sweep.py --json       the same list as JSON, for a script that wants to read it
  python3 tools/qa/gate_sweep.py --timeout N  per-gate ceiling in seconds (default 600)
"""
import argparse
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))   # the repository root: argv paths are relative to it
sys.path.insert(0, HERE)

# THE QUICK SET IS THE INSTRUMENTS THAT READ THE MATRIX AND THE HARNESS ITSELF, not a sample of the full registry: these
# are the ones whose red changes what every other lane may claim, and they run in seconds rather than minutes. A name
# that is not in the registry is printed as MISSING rather than skipped, so the quick set cannot quietly shrink.
QUICK = [
    # the instruments that read the matrix: a red here changes what every other lane may claim
    'step declarations',
    'declaration check',
    'the matrix and the scripts agree',
    'matrix counts',
    'row population matches what the script declares',
    'every row script is executable',
    'doc citations',
    'keymap set check',
    'keymap decisions',
    'source paths resolve',
    # AND THE NAMES A NOTE USED THAT ARE NOT SUBJECTS AT ALL. They stay in this list on purpose: the sweep prints them
    # as MISSING with "no subject of that name", which is the finding - on 2026-12-28 four of a fourteen-item note were
    # names of things that had never been registered, and the note was read for four hours as if they had been.
    'doc rows check',
    'entry fields check',
    'swallowed read',
    'mutation harness self-test',
]


def registry():
    import host_all
    return host_all.CHECKS


def script_of(argv):
    """the tools/qa script an entry runs, or None when the entry is a shell one-liner"""
    for a in argv:
        # A SHELL ONE-LINER IS NOT A PATH. host_all runs some subjects as `bash -c 'a && b'`, and the first version of
        # this read the whole one-liner as a filename because it ended in .py, then reported the subject MISSING - the
        # exact silent substitution this file exists to stop, committed inside it.
        if not isinstance(a, str) or ' ' in a or not (a.endswith('.py') or a.endswith('.sh')):
            continue
        return a
    return None


def run(argv, ceiling):
    t0 = time.time()
    try:
        p = subprocess.run(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           universal_newlines=True, timeout=ceiling, cwd=ROOT)
        rc, out = p.returncode, p.stdout
    except subprocess.TimeoutExpired as e:
        rc, out = 124, (e.output or '') if isinstance(e.output, str) else ''
    except OSError as e:
        return 127, 'could not be started: %s' % e, time.time() - t0
    return rc, out, time.time() - t0


def finding(out):
    """the line that carries the finding: the last non-empty one, which is where these checks print their verdict"""
    for line in reversed([l.strip() for l in (out or '').split('\n')]):
        if line:
            return line[:160]
    return 'no output'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--quick', action='store_true')
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--timeout', type=int, default=600)
    ap.add_argument('--only', action='append', default=[])
    a = ap.parse_args()

    checks = registry()
    wanted = a.only or (QUICK if a.quick else None)
    rows = []
    seen = set()
    for label, argv, opts in checks:
        if wanted is not None and label not in wanted:
            continue
        seen.add(label)
        script = script_of(argv)
        if script and not os.path.exists(os.path.join(ROOT, script)):
            rows.append({'gate': label, 'state': 'MISSING', 'rc': None, 'script': script,
                         'finding': 'the script this gate runs is not in the tree', 'seconds': 0.0})
            continue
        rc, out, secs = run(argv, a.timeout)
        state = 'GREEN' if rc == 0 else 'RED'
        rows.append({'gate': label, 'state': state, 'rc': rc, 'script': script,
                     'finding': finding(out), 'seconds': round(secs, 1)})
    for label in sorted(set(wanted or []) - seen):
        rows.append({'gate': label, 'state': 'MISSING', 'rc': None, 'script': None,
                     'finding': 'no subject of that name in host_all.CHECKS', 'seconds': 0.0})

    if a.json:
        print(json.dumps({'head': head(), 'gates': rows}, indent=1))
    else:
        print('head %s' % head())
        for r in rows:
            if r['state'] == 'GREEN':
                print('  green   %-46s %5.1fs' % (r['gate'], r['seconds']))
            elif r['state'] == 'MISSING':
                print('  MISSING %-46s %s' % (r['gate'], r['finding']))
            else:
                print('  RED     %-46s rc=%-3s %s' % (r['gate'], r['rc'], r['finding']))
        red = [r for r in rows if r['state'] == 'RED']
        miss = [r for r in rows if r['state'] == 'MISSING']
        print('%d gate(s): %d red, %d missing, %d green'
              % (len(rows), len(red), len(miss), len(rows) - len(red) - len(miss)))
        # A QUICK RUN THAT PRINTS FOUR GREENS READS LIKE A FULL RUN THAT PRINTED FOUR GREENS, and the difference is
        # every subject it did not run. So it says so, in its own output, with the number and the way to get the rest.
        if a.quick or a.only:
            skipped = len(checks) - len([r for r in rows if r['gate'] in seen])
            print('SCOPE: this was a %s run - %d of %d subject(s) in host_all.CHECKS were not run; run without %s to '
                  'run every one of them'
                  % ('--quick' if a.quick else '--only', skipped, len(checks),
                     '--quick' if a.quick else '--only'))
    return 1 if any(r['state'] in ('RED', 'MISSING') for r in rows) else 0


def head():
    try:
        return subprocess.run(['git', 'rev-parse', 'HEAD'], stdout=subprocess.PIPE, universal_newlines=True,
                              cwd=ROOT).stdout.strip()
    except OSError:
        return 'unknown'


if __name__ == '__main__':
    sys.exit(main())
