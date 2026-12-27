#!/usr/bin/env python3
"""A commit that touches a tools/qa/lib/ file must say how many gate entries it moves.

WHY. bedd45d1 edited lib/row_cells.inc.sh, which every gate member sources, and it was dispatched as a gate on the strength of
"the lib diff is empty" having been true two commits earlier. Run 49360027994 then reported all FOURTEEN entries STALE
("closure moved: tools/qa/lib/row_cells.inc.sh"): a one-line guard fix had un-certified the whole gate, nobody had been told,
and it was found 22 minutes into a run. The arithmetic is a lookup in gate_entry.json, so it is done here, offline.

WHAT IT CHECKS. For each commit in the range that changes a file under tools/qa/lib/ OR a gate member's own script, count
the gate entries it moves - the entries whose recorded sources name a changed lib file, plus the entry whose recorded
script_sha256 no longer matches the script this commit writes. The commit message must contain "moves N gate entries" (or
"entry") with N equal to that count. N = 0 is a legitimate thing to write and is required to be written. An editing commit
that says nothing, or says the wrong number, is refused with the count it should have stated.

WHY THE SCRIPT'S OWN BYTES ARE IN THE SAME COUNT. entry_fields_check reds a tree whose member script no longer hashes to its
entry's script_sha256, and that check is a pre-push subject, so a script edit could not be pushed at all: the entry can only
be refreshed from a run that measured the new bytes, and the run needs the bytes on the remote. One count, one statement,
one enforcement point - gate-entry-post still refuses to certify a stale entry - is the way out that does not make any
check advisory. The statement makes the cost visible before the push; it never makes the entry fresh.

WHAT IT DOES NOT DO. It does not check that the entries are refreshed in the same commit: a refresh needs a gate run that
measured the new bytes, so it cannot be in the same commit as the edit. It makes the cost visible before the push.
"""
import hashlib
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


def script_blob(rev, script, root=None):
    """sha256 of tools/qa/<script> as that commit wrote it, or None when the commit has no such file."""
    raw = subprocess.run(['git', '-C', root or ROOT, 'show', '%s:tools/qa/%s' % (rev, script)],
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
    return hashlib.sha256(raw).hexdigest() if raw else None


SABOTAGE = os.environ.get('SABOTAGE') == '1'


def moved_for_commit(rev, files, parent_entries, root=None):
    """the set of gate entries this commit moves: lib closure plus the entries whose own script bytes it changes."""
    moved = set()
    # ANY FILE AN ENTRY'S OWN SOURCES NAME MOVES THAT ENTRY - not only the ones under tools/qa/lib/. gap_rows.sh is in
    # gate_walk.sh's sources as well as its own, so editing it moves TWO entries, and a rule keyed on the lib prefix would
    # have said one. The sources list is the recorded closure; it is what to read.
    tracked = set()
    for f in files:
        if any(s.get('path') == f for e in parent_entries for s in (e.get('sources') or [])):
            tracked.add(f)
    if tracked:
        for e in parent_entries:
            if any(s.get('path') in tracked for s in (e.get('sources') or [])):
                moved.add(e.get('script'))
    for f in files:
        if SABOTAGE:   # SABOTAGE=1: a member's own bytes stop moving its entry, which is the defect this rule covers
            break
        if not (f.startswith('tools/qa/') and f.endswith(('.sh', '.py'))):
            continue
        name = os.path.basename(f)
        e = next((x for x in parent_entries if x.get('script') == name), None)
        if not e:
            continue
        blob = script_blob(rev, name, root)
        if blob and blob != e.get('script_sha256'):
            moved.add(name)
    return moved


def announced_scripts(rng, root=None):
    """the scripts the range announces as moved - ({scripts}, findings). Empty when the range states nothing or lies."""
    found = findings(rng, root=root)
    if found:
        return set(), found
    out = set()
    for rev in git('rev-list', '--reverse', rng, root=root).split():
        files = git('diff-tree', '--no-commit-id', '--name-only', '-r', rev, root=root).split()
        if not files:
            continue
        parent_entries = entries_at(rev + '^', root=root) or entries_at(rev, root=root)
        out |= moved_for_commit(rev, files, parent_entries, root=root)
    return out, []


def findings(rng, root=None):
    out = []
    for rev in git('rev-list', '--reverse', rng, root=root).split():
        files = git('diff-tree', '--no-commit-id', '--name-only', '-r', rev, root=root).split()
        libs = [f for f in files if f.startswith('tools/qa/lib/')]
        scripts = [f for f in files if f.startswith('tools/qa/') and f.endswith(('.sh', '.py'))]
        if not libs and not scripts:
            continue
        parent_entries = entries_at(rev + '^', root=root) or entries_at(rev, root=root)
        moved = moved_for_commit(rev, files, parent_entries, root=root)
        touched = len(moved)
        what = ', '.join(sorted(libs + scripts))
        msg = git('log', '-1', '--format=%B', rev, root=root)
        m = MSG_RE.search(msg)
        # A MEASURED ZERO NEEDS NO DECLARATION. The count is computed here - `touched` is this check's own arithmetic over
        # the entries the commit moved - so demanding that the author restate a zero it just measured is a formality, and
        # a formality is what gets copied without being read. What the declaration is FOR is the case the tool cannot
        # settle by itself: a commit that moves entries must say so, because a reader of the log cannot see which rows
        # changed hands. Zero is not that case, and four commits on fixes/next were refused for not declaring it.
        # A DECLARATION THAT DISAGREES IS STILL A PROBLEM IN BOTH DIRECTIONS, including a non-zero claim about a commit
        # that moved none: the branch below is unchanged, so saying "moves 3" here still reds.
        if touched == 0 and not m:
            continue
        if not m:
            out.append('%s edits %s and its message does not say how many gate entries it moves; it moves %d (%s). Write '
                       '"moves %d gate entries" in the message.'
                       % (rev[:8], what, touched, ', '.join(sorted(moved)) or 'no entry', touched))
        elif int(m.group(1)) != touched:
            out.append('%s says it moves %s gate entries but %s moves %d (%s)'
                       % (rev[:8], m.group(1), what, touched, ', '.join(sorted(moved)) or 'no entry'))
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
    # A GATE MEMBER'S OWN BYTES: a.sh and b.sh are members with a recorded script_sha256, so editing one moves its entry.
    open(os.path.join(d, 'tools/qa/a.sh'), 'w').write('echo a\n')
    open(os.path.join(d, 'tools/qa/b.sh'), 'w').write('echo b\n')
    ents = json.load(open(os.path.join(d, 'tools/qa/gate_entry.json')))
    # b.sh's closure names a.sh: a member script can sit in another member's sources, and then editing it moves two.
    for e in ents:
        if e['script'] == 'b.sh':
            e['sources'] = e['sources'] + [{'path': 'tools/qa/a.sh'}]
    for e in ents:
        e['script_sha256'] = hashlib.sha256(open(os.path.join(d, 'tools/qa', e['script']), 'rb').read()).hexdigest()
    json.dump(ents, open(os.path.join(d, 'tools/qa/gate_entry.json'), 'w'))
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
    def edit_script(msg):
        open(os.path.join(d, 'tools/qa/a.sh'), 'a').write('echo more\n')
        sh('add', '-A'); sh('commit', '-q', '-m', msg)
        return findings('HEAD~1..HEAD', root=d)
    case('a member script edit that says nothing is refused with the count', len(edit_script('row fix')) == 1)
    case('a member script edit stating the right count passes', edit_script('row fix\n\nmoves 2 gate entries') == [])
    case('a member script edit stating too low a count is refused',
         len(edit_script('row fix\n\nmoves 1 gate entries')) == 1)
    case('a member script edit stating too high a count is refused',
         len(edit_script('row fix\n\nmoves 3 gate entries')) == 1)
    ann = announced_scripts('HEAD~3..HEAD~2', root=d)
    case('the announced set names the member whose bytes moved AND the entry that sources it',
         ann[0] == {'a.sh', 'b.sh'} and ann[1] == [])
    lying = announced_scripts('HEAD~4..HEAD', root=d)
    case('a range holding a commit whose count is wrong announces nothing',
         lying[0] == set() and lying[1] != [])
    # A MEASURED ZERO IS NOT A DECLARATION THE AUTHOR OWES. Both directions, on a lib no entry sources: silence passes,
    # and a claim of a non-zero move about a commit that moved none is refused - the second is what stops the rule from
    # being "say nothing and you are fine".
    case('a commit whose measured count is zero needs no declaration',
         edit('w.inc.sh', 'new lib, nothing sources it') == [])
    case('a commit that moved no entry but claims three is refused',
         len(edit('v.inc.sh', 'new lib\n\nmoves 3 gate entries')) == 1)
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
    # THE POPULATION IS PRINTED WITH THE COUNT, BECAUSE A RANGE CAN BE EMPTY. In a clone whose HEAD is main the default
    # range holds no commits, and "0 finding(s)" then reads as "clean" while nothing was judged at all. A green over
    # nothing is the shape this check was added to catch in other people's work, so it must not print one itself.
    commits = [c for c in git('rev-list', rng).split() if c]
    if not commits:
        print('lib entries: nothing to judge - %s holds no commit in this clone (a clone whose HEAD is main has an empty '
              'default range), so this is not a clean result' % rng)
        return 0
    print('lib entries: %d finding(s) in %s, over %d commit(s)' % (len(got), rng, len(commits)))
    return 1 if got else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
