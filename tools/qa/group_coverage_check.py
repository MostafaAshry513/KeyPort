#!/usr/bin/env python3
"""Every *_rows.sh in the tree, against the groups the QA workflow dispatches.

WHY THIS EXISTS
    landing_rows.sh was written, declared in QA_MATRIX, and reachable by nothing: the workflow dispatches the scripts
    named in its GROUPS map, and a script nobody names never runs. A broken script fails and says so; an undispatched
    one produces no row at all, which reads exactly like a night where everything passed.

WHAT IT COUNTS, AND WHAT IT DOES NOT
    It reads the GROUPS map out of .github/workflows/qa-multi.yml and the script names on disk. A script that is not in
    any group is counted and named. It does not judge whether a group's rows belong together - that is a reading.

    The count prints at zero as well. A line that appears only when it is non-zero makes its own absence the signal, and
    absence is what an undispatched script produces.
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WF = os.path.join(REPO, '.github', 'workflows', 'qa-multi.yml')


def grouped():
    text = open(WF, encoding='utf-8').read()
    start = text.index('GROUPS = {')
    end = text.index('\n            }', start)
    return set(re.findall(r"'([A-Za-z0-9_]+_rows\.sh)'", text[start:end]))


def main(argv):
    base = None
    if '--baseline' in argv:
        base = argv[argv.index('--baseline') + 1]
    files = {os.path.basename(f) for f in glob.glob(os.path.join(HERE, '*_rows.sh'))}
    have = grouped()
    missing = sorted(files - have)
    print('group coverage: %d script(s) on disk, %d in a dispatched group, %d with no group'
          % (len(files), len(files & have), len(missing)))
    for m in missing:
        print('  NO GROUP %-34s nothing in qa-multi.yml dispatches this script' % m)
    if not base:
        return 0
    ceiling = None
    for line in open(base, encoding='utf-8'):
        if line.startswith('ungrouped='):
            ceiling = int(line.split('=', 1)[1].split()[0])
    if ceiling is None:
        print('  the baseline needs ungrouped=')
        return 2
    if len(missing) > ceiling:
        print('  RED %d > %d - a script was added and no group dispatches it; the ceiling may only fall'
              % (len(missing), ceiling))
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
