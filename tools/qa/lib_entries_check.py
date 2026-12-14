#!/usr/bin/env python3
"""A commit that touches a tools/qa/lib/ file must say how many gate entries it moves.

WHY. bedd45d1 edited lib/row_cells.inc.sh, which every gate member sources, and it was dispatched as a gate on the strength of
"the lib diff is empty" having been true two commits earlier. Run 49360027994 then reported all FOURTEEN entries STALE
("closure moved: tools/qa/lib/row_cells.inc.sh"): a one-line guard fix had un-certified the whole gate, nobody had been told,
and it was found 22 minutes into a run. The arithmetic is a lookup in gate_entry.json, so it is done here, offline.

WHAT IT CHECKS. For each commit in the range that changes a file under tools/qa/lib/, count the gate entries whose recorded
sources list names that file (the closure each entry certified). The commit message must contain "moves N gate entries" (or
"entry") with N equal to that count. N = 0 is a legitimate thing to write and is required to be written. An editing commit that
says nothing, or says the wrong number, is refused with the count it should have stated.

WHAT IT DOES NOT DO. It does not check that the entries are refreshed in the same commit: a refresh needs a gate run that
measured the new bytes, so it cannot be in the same commit as the edit. It makes the cost visible before the push.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
MSG_RE = re.compile(r'moves\s+(\d+)\s+(?:gate\s+)?entr', re.I)


def git(*a, root=None):
    return subprocess.run(['git', '-C', root or ROOT] + list(a), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          universal_newlines=True).stdout


def entries_at(rev, root=None):
    raw = git('show', '%s:tools/qa/gate_entry.json' % rev, root=root)
    try:
        d = json.loads(raw)
    except ValueError:
        return []
    return d if isinstance(d, list) else d.get('entries', [])


def moved_count(paths, entries):
    """How many entries certified a closure that names ANY of these files."""
    return sum(1 for e in entries if any(s.get('path') in paths for s in (e.get('sources') or [])))


def findings(rng, root=None):
    out = []
    for rev in git('rev-list', '--reverse', rng, root=root).split():
        files = [f for f in git('diff-tree', '--no-commit-id', '--name-only', '-r', rev, root=root).split()
                 if f.startswith('tools/qa/lib/')]
        if not files:
            continue
        parent_entries = entries_at(rev + '^', root=root) or entries_at(rev, root=root)
        want = set(files)
        touched = moved_count(want, parent_entries)
        msg = git('log', '-1', '--format=%B', rev, root=root)
        m = MSG_RE.search(msg)
        if not m:
            out.append('%s edits %s and its message does not say how many gate entries it moves; it moves %d. Write '
                       '"moves %d gate entries" in the message.' % (rev[:8], ', '.join(sorted(want)), touched, touched))
        elif int(m.group(1)) != touched:
            out.append('%s says it moves %s gate entries but %s moves %d' % (rev[:8], m.group(1), ', '.join(sorted(want)), touched))
    return out


def self_test():
    import tempfile
    d = tempfile.mkdtemp()

    def sh(*a):
        subprocess.run(['git', '-C', d, '-c', 'user.name=t', '-c', 'user.email=t@t'] + list(a), check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    sh('init', '-q')
    os.makedirs(os.path.join(d, 'tools/qa/lib'))
    json.dump([{'script': 'a.sh', 'sources': [{'path': 'tools/qa/lib/x.inc.sh'}]},
               {'script': 'b.sh', 'sources': [{'path': 'tools/qa/lib/x.inc.sh'}, {'path': 'tools/qa/lib/y.inc.sh'}]}],
              open(os.path.join(d, 'tools/qa/gate_entry.json'), 'w'))
    open(os.path.join(d, 'tools/qa/lib/x.inc.sh'), 'w').write('1\n')
    open(os.path.join(d, 'tools/qa/lib/y.inc.sh'), 'w').write('1\n')
    sh('add', '-A'); sh('commit', '-q', '-m', 'base')
    fails = 0

    def case(name, ok):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        fails += 0 if ok else 1

    def edit(f, msg):
        open(os.path.join(d, 'tools/qa/lib', f), 'a').write('x\n')
        sh('add', '-A'); sh('commit', '-q', '-m', msg)
        return findings('HEAD~1..HEAD', root=d)
    case('a lib edit that says nothing is refused with the count', len(edit('x.inc.sh', 'tweak')) == 1)
    case('the count is in the refusal', 'it moves 2' in (edit('x.inc.sh', 'tweak2') or [''])[0])
    case('a lib edit stating the right count passes', edit('x.inc.sh', 'tweak\n\nMoves 2 gate entries') == [])
    case('a lib edit stating the wrong count is refused', len(edit('x.inc.sh', 'tweak\n\nMoves 1 gate entry')) == 1)
    case('a lib no entry sources must still say 0', edit('z.inc.sh', 'new lib\n\nmoves 0 gate entries') == [])
    open(os.path.join(d, 'other.txt'), 'w').write('o\n'); sh('add', '-A'); sh('commit', '-q', '-m', 'not a lib')
    case('a commit that touches no lib is not asked', findings('HEAD~1..HEAD', root=d) == [])
    print('lib_entries_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    rng = argv[argv.index('--range') + 1] if '--range' in argv else 'origin/main..HEAD'
    got = findings(rng)
    for g in got:
        print('lib entries: ' + g)
    print('lib entries: %d finding(s) in %s' % (len(got), rng))
    return 1 if got else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
