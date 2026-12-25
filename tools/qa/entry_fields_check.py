#!/usr/bin/env python3
"""Every field of a gate entry that can be checked without a network, checked against the tree.

WHY THIS EXISTS
  On 2026-12-14 the flow's entry was refreshed by recomputing every closure blob - and not sources_sha256, the one field
  that hashes them. The gate's own gate-entry job caught it twenty seconds into run 49284721818 and reded the whole gate:
  "records sources_sha256 601749b50190 but its own sources list hashes to 0b385535b104". The check was right and it is not
  reachable offline (it reads each entry's ledger from the run, so it needs a token and GITHUB_REPOSITORY), which is how a
  field I never looked at went out.

  So this is the offline half: the four fields an entry can be checked on with nothing but the tree. It is not a
  replacement for gate_entry_check - it does not read a ledger and cannot tell you a row passed - it just refuses an entry
  whose own numbers disagree with each other or with the commit it names, before a gate is spent finding out.

WHAT IT CHECKS, per entry
  sources_sha256   equals the hash of the entry's own sources list ("path blob" per file, in list order)
  script_sha256    equals the sha256 of tools/qa/<script> in the working tree, OR the history that moved those bytes
                   announced the move ("moves N gate entries"), in which case the entry is printed STALE and named
  product_tree     equals the git tree of app/ at run_commit
  run_commit       resolves in this repository

ONE STATE, ONE VERDICT. entry_drift_check judges the same bytes from the other side: it prints the entries whose
  script_sha256 the tree no longer has as DRIFT and does not fail, because a landing that changes a member script is
  supposed to make its record stale and reding that would forbid the landing that necessitates the re-record. This check
  reaches the same conclusion by a different route - the move is announced in the commit that made it - and the two must
  never disagree about one tree. They did: on origin/main 5fe207cc this check redded fifteen entries as "names bytes the
  tree does not have" while entry_drift_check printed the same fifteen as drift, because the announcement walk was gated
  on a push range being present. A red that another check explains away is how a real red gets ignored.

WHAT SHAPE THIS IS, AND WHICH OF TODAY'S FOUR FAILURES IT ACTUALLY COVERS
  Four things went out of agreement on 2026-12-14 and the question is whether they are one class. They are two classes and a
  third thing, and saying which is which is the point of this paragraph:

  1. sources_sha256 left at its old value when the closure blobs were recomputed. THIS FILE. The rule is: a field that
     summarizes other fields in the same record must equal a recomputation of the parts it names, checked where the record
     is written. It generalizes to any summary field whose parts are in the record, which is why it is a rule and not a
     patch - and it is the one this file implements.
  2. ROW_INDEX rendered against its own truncated target, then called stale. NOT THIS FILE, and not the same rule: the
     generator read the file it was writing, so the parts themselves were wrong when the summary was computed. The rule it
     needs is "a generator must not read its own output", and there is no check for it - it is fixed at the source (render
     before open) and a future generator can repeat it.
  3. The population cell reading "OK 5 of 5" beside a FAIL verdict. NOT THIS FILE and not a recomputation at all: the cell
     was TRUE and incomplete. The rule is "a summary must carry every dimension a reader needs to judge it", and it is
     enforced at the two call sites that know the verdicts, not in the checker that is verdict-blind by design.
  4. A derived table pushed without regeneration. THIS FILE'S RULE, different mechanism: the record's summary (the tables)
     must equal a recomputation of its parts (the scripts and the matrix), and the recomputation is derived_tables.sh,
     called from push.sh. Same rule as 1, applied to a different record.

  So: one rule covers 1 and 4 and would cover any summary field whose parts sit beside it; 2 is a generator reading its own
  output and has no check; 3 is completeness rather than agreement and is enforced where the verdict is known. Three shapes,
  not one, and the two this file does not cover are named above rather than assumed handled.

USAGE
  python3 tools/qa/entry_fields_check.py [--entries FILE] [--repo DIR]
  python3 tools/qa/entry_fields_check.py --self-test
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def sources_hash(pairs):
    """The same rule gate_entry_check uses: "path blob" per file, in the list's own order."""
    return hashlib.sha256("".join("%s %s\n" % (p, b) for p, b in pairs).encode('utf-8')).hexdigest()


def git(repo, *args):
    try:
        return subprocess.check_output(['git', '-C', repo] + list(args), text=True, stderr=subprocess.DEVNULL).strip()
    except subprocess.CalledProcessError:
        return None


def rows_naming_problems(entry, repo):
    """The mixed-ledger rule's reader half, through the one implementation in gate_entry_check.

    An entry that names judgements or rows that measured nothing must not be able to name ones that never happened.
    The reader that owns that rule is gate_entry_check.rows_naming_problems - the same function --mode pre calls - so
    there is one rule for what a name has to mean, not two that drift.
    """
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import gate_entry_check
    except Exception as ex:                      # a missing module is not a verdict about the entry
        return [] if not entry.get("rows") else ["%s carries a rows block and the reader for it could not load (%s)"
                                                 % (entry.get("script") or "?", ex)]
    return gate_entry_check.rows_naming_problems(entry, root=repo)


def rows_naming_unverifiable(entry, repo):
    """The names this clone cannot check, through the same one implementation. Printed, never counted as a problem."""
    try:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import gate_entry_check
    except Exception:
        return []
    return gate_entry_check.rows_naming_unverifiable(entry, root=repo)


def problems_for(entry, repo, read_file=None, stale_ok=None):
    """[problem] for one entry, from the tree alone. read_file(path) -> bytes, injected so the self-test can fake it.

    stale_ok is the set of scripts whose moved bytes a push ANNOUNCED ("moves N gate entries", N derived by
    lib_entries_check). Those entries are reported as STALE and named, never quietly passed: the caller prints them. Any
    other mismatch stays a problem, so an announcement cannot cover a stale entry it did not name.
    """
    out = []
    script = entry.get('script') or ''
    pairs = [(s.get('path', ''), s.get('blob', '')) for s in entry.get('sources', [])]
    if pairs and entry.get('sources_sha256'):
        h = sources_hash(pairs)
        if h != entry['sources_sha256']:
            out.append('%s records sources_sha256 %s but its own sources list hashes to %s: the list and the hash '
                       'disagree about what ran' % (script, str(entry['sources_sha256'])[:12], h[:12]))
    if script and entry.get('script_sha256'):
        path = os.path.join(repo, 'tools', 'qa', script)
        data = read_file(path) if read_file else (open(path, 'rb').read() if os.path.exists(path) else None)
        if data is None:
            out.append('%s has an entry but no file at tools/qa/%s' % (script, script))
        else:
            h = hashlib.sha256(data).hexdigest()
            if h != entry['script_sha256']:
                if script in (stale_ok or ()):
                    out.append('STALE %s records script_sha256 %s and tools/qa/%s now hashes to %s: announced as moved '
                               'by this push, refreshed only by a run on these bytes'
                               % (script, str(entry['script_sha256'])[:12], script, h[:12]))
                else:
                    out.append('%s records script_sha256 %s but tools/qa/%s hashes to %s: the entry names bytes the tree '
                               'does not have' % (script, str(entry['script_sha256'])[:12], script, h[:12]))
    # EVERY SOURCE THE ENTRY LISTS, AGAINST THE TREE IT SAYS IT RAN. A clean script_sha256 says nothing about the includes
    # beside it: on 2026-12-17 four entries held a lib/text_attrs.inc.sh blob that no longer matched the tree while their
    # script hash still matched, so a row could certify a closure that was not the one that ran. Comparing the list to the
    # tree is the same rule as script_sha256, applied to every path the entry names rather than only the first.
    rc = str(entry.get('run_commit') or '')
    rw = entry.get('run_commit_rewritten_as') or {}
    if rc and git(repo, 'cat-file', '-e', '%s^{commit}' % rc) is None and isinstance(rw, dict) and rw.get('commit'):
        rc = str(rw['commit'])
    if rc and entry.get('sources'):
        moved = []
        for src in entry['sources']:
            path = str(src.get('path') or '')
            blob = git(repo, 'rev-parse', '%s:%s' % (rc, path))
            if blob is None:
                moved.append('%s (not at that commit)' % path)
            elif blob != src.get('blob'):
                moved.append('%s (%s vs %s)' % (path, str(src.get('blob'))[:12], blob[:12]))
        if moved:
            out.append('%s lists %d source(s) that are not the bytes at run_commit %s: %s - the script hash alone cannot '
                       'see a stale include' % (script, len(moved), rc[:12], ', '.join(moved[:6])))
    # THE PRODUCT IS THE BUILD'S COMMIT (product_commit), NOT THE HARNESS COMMIT (run_commit): a run installs a build of another
    # commit, so app/ at run_commit is a fact about the harness branch. The second offline reader of this field now agrees with
    # gate_entry_check's, which is the point: two readers of one field that disagreed is how 14 entries held the wrong tree.
    commit = str(entry.get('product_commit') or '')
    # A COMMIT THE 2026-12-16 REWRITE DESTROYED: the recorded sha stays the fact, and <field>_rewritten_as carries a
    # pointer a clone can resolve plus the tree both commits share. Same rule as gate_entry_check's, read offline here.
    if commit and git(repo, 'cat-file', '-e', '%s^{commit}' % commit) is None:
        rw = entry.get('product_commit_rewritten_as')
        if isinstance(rw, dict) and rw.get('commit'):
            ptr = str(rw['commit'])
            tree_ptr = git(repo, 'rev-parse', '%s^{tree}' % ptr)
            if tree_ptr is None:
                out.append('%s names product_commit_rewritten_as %s, which does not resolve either' % (script, ptr[:12]))
            elif str(rw.get('tree')) != tree_ptr:
                out.append('%s names product_commit_rewritten_as %s whose tree is %s, but the entry records %s: the '
                           'pointer resolves and does not hold the bytes it claims' %
                           (script, ptr[:12], tree_ptr[:12], str(rw.get('tree'))[:12]))
            elif str(rw.get('old_commit')) != commit:
                out.append('%s carries a product_commit_rewritten_as about %s but records %s: the pointer is about a '
                           'different commit' % (script, str(rw.get('old_commit'))[:12], commit[:12]))
            else:
                commit = ptr
        else:
            out.append('%s names product_commit %s, which does not resolve here, and carries no '
                       'product_commit_rewritten_as' % (script, commit))
    if entry.get('product_tree') and not commit:
        out.append('%s records a product_tree and no product_commit, so the tree it names cannot be checked' % script)
    elif commit and entry.get('product_tree'):
        tree = git(repo, 'rev-parse', '%s:app' % commit)
        if tree is None:
            out.append('%s names product_commit %s, which does not resolve here' % (script, commit))
        elif tree != entry['product_tree']:
            out.append('%s records product_tree %s but app/ at product_commit %s is %s'
                       % (script, str(entry['product_tree'])[:12], commit, tree[:12]))
    out.extend(rows_naming_problems(entry, repo))
    return out


def split_problems(probs, refusal):
    """(kept, dropped): when a refusal already explains the range, drop the problems it DERIVES.

    A commit in the range that lies about its count makes announced_stale return no scripts and one reason. Every
    legitimately announced member then also reports "the entry names bytes the tree does not have", because the
    announcement it relies on was thrown away by the lie - so the reader sees a dozen byte problems and the real cause
    is one line at the top. The refusal still reds; only the derived lines go, and the count line says how many.
    A problem that is not derived from the announcement (a product_tree that disagrees, a sources hash that does not
    match its own list) is never dropped: those stand on their own.
    """
    if not refusal:
        return probs, []
    derived = [p for p in probs if 'names bytes the tree does not have' in p]
    return [p for p in probs if p not in derived], derived


def run(entries_path, repo, stale_ok=None):
    """[(problem)] for the file. The names this clone cannot check are NOT problems: see run_unverifiable()."""
    doc = json.load(open(entries_path, encoding='utf-8'))
    out = []
    for e in doc.get('entries', []):
        out += problems_for(e, repo, stale_ok=stale_ok)
    return out


def run_unverifiable(entries_path, repo):
    """[(sentence)] for the entries whose named rows this clone cannot check - the third state, printed and not counted."""
    doc = json.load(open(entries_path, encoding='utf-8'))
    out = []
    for e in doc.get('entries', []):
        out += rows_naming_unverifiable(e, repo)
    return out


def announced_stale(rng, repo=None, entries=None):
    """(scripts, refusal): the scripts ANNOUNCED as moved since each stale entry was last refreshed, or the reasons an
    announcement does not hold.

    THE ANNOUNCEMENT IS A PROPERTY OF THE HISTORY, NOT OF ONE PUSH. The first version read only the range a push was adding,
    so an entry announced by the commit that moved it went back to blocking the very next push - and the edit that has to
    land before the solo run could not land at all. The range that matters for an entry is from the commit it names
    (run_commit) to HEAD: that is where a commit has to have said, in its own message, how many entries it moves.

    ONE IMPLEMENTATION, NOT TWO: the count and the announcement are lib_entries_check's, the same reader the push runs, so
    the number in the commit message and the set this check tolerates cannot disagree. What is per entry here is only WHICH
    history is walked - the commits that touched that entry's script - because an announcement is a property of the commit
    that made the move, and a range is a property of a push.
    """
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import lib_entries_check
    out, refusal = set(), []
    for e in entries or []:
        script = e.get('script') or ''
        rc = str(e.get('run_commit') or '')
        if not script or not rc:
            continue
        if moved_and_announced(script, repo, lib_entries_check):
            out.add(script)
    # A PUSH RANGE IS AN ADDITION, NOT A PRECONDITION. Its commits are judged by lib_entries_check, which the push runs on
    # the range it is adding; here the range adds those findings to the report and never erases what the history already
    # announced for other scripts. It used to erase it: announced_scripts answers "nothing" for a range that holds one
    # unannounced commit, so two unrelated commits in main's history turned fifteen announced moves into fifteen "names
    # bytes the tree does not have" problems - one unannounced lib edit, fifteen wrong verdicts.
    if rng:
        extra, found = lib_entries_check.announced_scripts(rng, root=repo)
        out |= extra
        refusal += found
    return out, refusal


def moved_and_announced(script, repo, lib):
    """Did a commit that moved tools/qa/<script> say, in its own message, how many entries it moves?

    THE COMMITS THAT TOUCH THIS SCRIPT, WHEREVER THEY ARE. An entry cites the run_commit of the run that measured it, and
    on a fix branch that commit is often not an ancestor of HEAD, so `run_commit..HEAD` answers with the branch's whole
    history - 773 findings, none of them in the push. Narrowing to the push's own range instead was wrong in the other
    direction: a script announced by an EARLIER push went back to blocking the next one, so five entries that 17dc6f8f
    announced redded a push that did not touch them. The announcement is a property of the history, so what matters is the
    commits that touched THIS script: if one of them said how many entries it moves and this script is among them, the
    move is announced. The count is per commit, not per file - a commit that moves seven entries states 7, and judging it
    by the one script being asked about would read 7 against 2 and call an honest message a lie.

    A SCRIPT ANNOUNCED ONCE STAYS ANNOUNCED. That is why this asks whether ANY commit that moved it announced, rather than
    only the newest: a later unannounced edit is a lib_entries_check finding against the commit that made it, not a reason
    to call the bytes the entry already lost a mystery.
    """
    for rev in lib.git('log', '--format=%H', 'HEAD', '--', 'tools/qa/%s' % script, root=repo).split():
        parent = lib.entries_at(rev + '^', root=repo) or lib.entries_at(rev, root=repo)
        files = lib.git('show', '--name-only', '--format=', rev, root=repo).split()
        mv = lib.moved_for_commit(rev, files, parent, root=repo)
        if script not in mv:
            continue
        m = lib.MSG_RE.search(lib.git('log', '-1', '--format=%B', rev, root=repo))
        if m and int(m.group(1)) == len(mv):
            return True
    return False


SHA256 = re.compile(r'^[0-9a-f]{64}$')
COMMIT = re.compile(r'^[0-9a-f]{40}$')
DATE = re.compile(r'^\d{4}-\d{2}-\d{2}$')
RUN = re.compile(r'^\d{6,}$')


def record_problems(entry):
    """[problem] for an entry's OWN record: the fields the emitter writes are present and shaped like what they claim.

    WHAT THIS IS FOR, AND THE ONE THING IT DELIBERATELY DOES NOT DO. script_sha256 records the bytes that ran at
    run_commit. A landing that changes a script makes the record legitimately stale, and the thing that re-baselines it is
    the next green gate run, which the push has to happen for. So a check that reds hash-against-tree at push forbids the
    very landing that necessitates the re-record. Hash-versus-tree stays in the full check, where the gate's post step
    runs it, and there a red means "the tree moved since the last recorded run and a re-record is owed": true at that
    moment, false at push time.

    THIS MODE IS WHAT A PUSH CAN SAY: the record is complete and internally shaped - every field the block emitter writes
    is there, every hash is a sha256, every commit and tree is a git object name, the date is a date, the runs are run
    ids, and the sources list is a list of path/blob pairs. The next person to look at this file will see a check that
    could obviously compare one more thing to the tree; that comparison is above, in the full check, for the reason in
    the paragraph before this one. Do not add it here.
    """
    out = []
    script = entry.get('script')
    if not isinstance(script, str) or not script.strip():
        out.append('an entry names no script, so nothing it records can be attributed')
        return out
    import gate_entry_block
    # same_rows_as IS A CLAIM ABOUT A PAIR OF RUNS AND IS ABSENT WHEN THERE IS NO PAIR. The block emitter writes it as
    # null and json drops a null, so requiring it would red every solo entry on the tree for a field that has nothing to
    # say. Every other block field is a claim the record makes and must be there.
    required = [f for f in gate_entry_block.BLOCK_FIELDS if f != 'same_rows_as']
    missing = [f for f in required if f not in entry]
    if missing:
        out.append('%s is missing field(s) the block emitter writes: %s - a reader cannot tell a field that was never '
                   'written from one that was dropped' % (script, ', '.join(missing)))
    for field, pat, what in (('script_sha256', SHA256, 'a sha256'), ('sources_sha256', SHA256, 'a sha256'),
                             ('row_ids_sha256', SHA256, 'a sha256'), ('run_commit', COMMIT, 'a commit'),
                             ('product_tree', COMMIT, 'a tree'), ('product_commit', COMMIT, 'a commit')):
        v = entry.get(field)
        if v is None:
            continue
        if not isinstance(v, str) or not pat.match(v):
            out.append('%s records %s %r, which is not %s' % (script, field, v, what))
    d = entry.get('date')
    if d is not None:
        ok = isinstance(d, str) and bool(DATE.match(d))
        if ok:
            try:
                import datetime
                datetime.date.fromisoformat(d)
            except ValueError:
                ok = False
        if not ok:
            out.append('%s records date %r, which is not a date' % (script, d))
    for field in ('passing_run', 'build_run'):
        v = entry.get(field)
        # A RUN ID ARRIVES AS A STRING OR AS A NUMBER depending on who wrote the block, and both are the same claim.
        if v is not None and not RUN.match(str(v)):
            out.append('%s records %s %r, which is not a run id' % (script, field, v))
    srcs = entry.get('sources')
    if srcs is not None:
        if not isinstance(srcs, list) or not srcs:
            out.append('%s records a sources list that is not a non-empty list, so its closure names nothing' % script)
        else:
            for i, src in enumerate(srcs):
                if not isinstance(src, dict) or not src.get('path') or not COMMIT.match(str(src.get('blob') or '')):
                    out.append('%s sources[%d] is not a path/blob pair (blob %r)' % (script, i, (src or {}).get('blob')
                                                                                      if isinstance(src, dict) else src))
    return out


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    pairs = [('a.sh', 'b1'), ('b.sh', 'b2')]
    good = {'script': 'x.sh', 'sources': [{'path': p, 'blob': b} for p, b in pairs],
            'sources_sha256': sources_hash(pairs), 'script_sha256': hashlib.sha256(b'body').hexdigest()}
    case('a consistent entry is quiet', problems_for(good, '/nonexistent', read_file=lambda p: b'body') == [],
         problems_for(good, '/nonexistent', read_file=lambda p: b'body'))
    bad = dict(good, sources_sha256='0' * 64)
    case('a sources hash that does not match its list is a red',
         any('sources list hashes to' in p for p in problems_for(bad, '/nonexistent', read_file=lambda p: b'body')),
         problems_for(bad, '/nonexistent', read_file=lambda p: b'body'))
    bad2 = dict(good, script_sha256='0' * 64)
    case('a script hash the tree does not have is a red',
         any('names bytes the tree' in p for p in problems_for(bad2, '/nonexistent', read_file=lambda p: b'body')),
         problems_for(bad2, '/nonexistent', read_file=lambda p: b'body'))
    case('an entry with no sources and no hashes is quiet',
         problems_for({'script': 'x.sh'}, '/nonexistent') == [])
    # THE ANNOUNCED STALE SET: reported, named, and never quietly passed - and it covers only the scripts it names.
    st = problems_for(bad2, '/nonexistent', read_file=lambda p: b'body', stale_ok={'x.sh'})
    case('an announced move is reported as STALE and named',
         len(st) == 1 and st[0].startswith('STALE ') and 'x.sh' in st[0], st)
    case('an announced move is not counted as a problem',
         not any('names bytes the tree' in p for p in st), st)
    # THE DERIVED SYMPTOM MUST NOT BURY THE CAUSE: with a refusal in the range, the byte problems it derives are dropped
    # and the refusal is the first line a reader sees. Without a refusal nothing is dropped.
    kept, dropped = split_problems(['x.sh names bytes the tree does not have: 1111 vs 2222',
                                    'x.sh records product_tree 3333 but app/ is 4444'], ['commit says 2, moves 0'])
    case('a refusal suppresses the byte problems it derives', kept == ['x.sh records product_tree 3333 but app/ is 4444']
         and len(dropped) == 1, (kept, dropped))
    kept2, dropped2 = split_problems(['x.sh names bytes the tree does not have: 1111 vs 2222'], [])
    case('with no refusal the byte problem stands', len(kept2) == 1 and not dropped2, (kept2, dropped2))
    other = problems_for(dict(bad2, script='y.sh'), '/nonexistent', read_file=lambda p: b'body', stale_ok={'x.sh'})
    case('a stale entry the announcement does not name is still a problem',
         any('names bytes the tree' in p for p in other), other)
    # THE RECORD MODE: complete and shaped, and NOT the tree. The cases below are the four ways a record goes wrong
    # without the tree being involved, plus the one that must stay quiet in this mode even though the full check reds it.
    rec = {'script': 'x.sh', 'basis': 'solo', 'row': 'PASS', 'passing_run': '50579917182', 'build_run': '50576241636',
           'run_commit': '9f0e7f229b4f58021c0f437010948709ea601156',
           'product_tree': '4805e0aa0f230e60f098b2db35b753c2f5eff8ae',
           'product_commit': '605eb79002ba3952fe8e9a1614cc550d49babc54',
           'script_sha256': '0' * 64, 'sources': [{'path': 'tools/qa/x.sh', 'blob': '1' * 40}],
           'sources_sha256': '2' * 64, 'row_ids_sha256': '3' * 64, 'same_rows_as': None, 'date': '2026-12-20'}
    case('a complete record is quiet in record mode', record_problems(rec) == [], record_problems(rec))
    case('a record missing a field the emitter writes is a red',
         any('missing field' in p for p in record_problems({k: v for k, v in rec.items() if k != 'date'})),
         record_problems({k: v for k, v in rec.items() if k != 'date'}))
    case('a hash that is not a sha256 is a red',
         any('not a sha256' in p for p in record_problems(dict(rec, script_sha256='abc'))))
    case('a run that is not a run id is a red',
         any('not a run id' in p for p in record_problems(dict(rec, passing_run='latest'))))
    case('a date that is not a date is a red',
         any('not a date' in p for p in record_problems(dict(rec, date='2026-13-45'))))
    # THE ONE THAT MUST STAY QUIET HERE: the record names bytes the tree does not have, which the full check reds and
    # this mode must not, because at push time that is what a landing looks like.
    case('a record naming bytes the tree does not have is quiet in record mode',
         record_problems(dict(rec, script_sha256='f' * 64)) == [])
    # THE WALK IS NOT GATED ON A PUSH RANGE, AND IT IS THE SAME VERDICT AS entry_drift_check. These three cases build a
    # real repository: an entry recorded at one commit, then the script's bytes moved. What decides the verdict is what
    # the moving commit SAID, and the first case is the one that was wrong on origin/main 5fe207cc - fifteen entries
    # called "bytes the tree does not have" by this check and "drift" by the sibling, because no push range was in hand.
    import tempfile, contextlib, io

    def repo_with(script_msg, extra=None):
        d = tempfile.mkdtemp()

        def g(*a):
            subprocess.run(['git', '-C', d, '-c', 'user.name=t', '-c', 'user.email=t@t'] + list(a), check=True,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        g('init', '-q')
        os.makedirs(os.path.join(d, 'tools/qa/lib'))
        body = b'body\n'
        open(os.path.join(d, 'tools/qa/x.sh'), 'wb').write(body)
        path = os.path.join(d, 'tools/qa/gate_entry.json')
        open(path, 'w').write(json.dumps({'entries': [{'script': 'x.sh',
                                                       'script_sha256': hashlib.sha256(body).hexdigest()}]}))
        g('add', '-A'); g('commit', '-q', '-m', 'one')
        rc = subprocess.run(['git', '-C', d, 'rev-parse', 'HEAD'], stdout=subprocess.PIPE, text=True).stdout.strip()
        open(path, 'w').write(json.dumps({'entries': [{'script': 'x.sh', 'run_commit': rc,
                                                       'script_sha256': hashlib.sha256(body).hexdigest()}]}))
        g('add', '-A'); g('commit', '-q', '-m', 'two: the entry records the run')
        if extra:
            open(os.path.join(d, 'tools/qa/lib/z.inc.sh'), 'w').write('z\n')
            g('add', '-A'); g('commit', '-q', '-m', extra)
        open(os.path.join(d, 'tools/qa/x.sh'), 'ab').write(b'echo more\n')
        g('add', '-A'); g('commit', '-q', '-m', script_msg)
        return d, path

    def judged(d, path, *extra):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = main(['--repo', d, '--entries', path] + list(extra))
        return rc, buf.getvalue()

    d1, p1 = repo_with('qa: the row reads the new window\n\nmoves 1 gate entry (x.sh)')
    rc1, out1 = judged(d1, p1)
    case('an announced move is STALE, not a problem, with no push range in hand',
         rc1 == 0 and '1 entry(ies) stale' in out1 and 'names bytes the tree' not in out1, (rc1, out1))
    d2, p2 = repo_with('qa: the row reads the new window')
    rc2, out2 = judged(d2, p2)
    case('an unannounced move is still a red with no push range in hand',
         rc2 == 1 and 'names bytes the tree' in out2, (rc2, out2))
    d3, p3 = repo_with('qa: the row reads the new window\n\nmoves 1 gate entry (x.sh)',
                       extra='qa: an unrelated lib edit that says nothing')
    rc3, out3 = judged(d3, p3, '--pushed-range', 'HEAD~2..HEAD')
    case('an unannounced commit in the range does not erase another script\'s announcement',
         'names bytes the tree' not in out3 and '1 entry(ies) stale' in out3 and 'does not say how many' in out3,
         (rc3, out3))
    case('that range is still refused for the commit that said nothing', rc3 == 1, rc3)
    print('entry_fields_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--entries', default=os.path.join(HERE, 'gate_entry.json'))
    ap.add_argument('--repo', default=ROOT)
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--record-only', action='store_true',
                    help='the record is complete and shaped; NOT whether it matches the tree, which is the gate post step')
    ap.add_argument('--pushed-range', default=os.environ.get('KP_PUSHED_RANGE'),
                    help='the range a push is adding; a member it announces as moved is reported STALE, not failed')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if a.record_only:
        doc = json.load(open(a.entries, encoding='utf-8'))
        entries = doc.get('entries', [])
        probs = [p for e in entries for p in record_problems(e)]
        for p in probs:
            print('RECORD: ' + p)
        print('entry record check: %d problem(s) across %d entry(ies); the tree is not compared here, by design'
              % (len(probs), len(entries)))
        return 0 if not probs else 1
    # THE WALK IS NOT GATED ON A PUSH RANGE. An announcement lives in the commit that moved the bytes, and that commit is
    # in this tree's history whether or not a push is in progress. Run outside a push - on main, before a gate run, from a
    # reader - this check used to count every announced move as "names bytes the tree does not have", while
    # entry_drift_check printed the same entries as drift: one state, two verdicts, and the red one was the wrong one.
    doc = json.load(open(a.entries, encoding='utf-8'))
    stale_ok, refusal = announced_stale(a.pushed_range or '', a.repo, doc.get('entries', []))
    for r in refusal:
        print('ENTRY: ' + r)
    probs = [p for p in run(a.entries, a.repo, stale_ok) if not p.startswith('STALE ')]
    stales = [p for p in run(a.entries, a.repo, stale_ok) if p.startswith('STALE ')]
    probs, derived = split_problems(probs, refusal)
    for p in probs:
        print('ENTRY: ' + p)
    for p in stales:
        print('STALE: ' + p[6:])
    # THE THIRD STATE IS PRINTED, NOT COUNTED. An entry whose named rows this clone cannot check is neither certified
    # nor refused, and folding it into either number would claim more than was read.
    unver = run_unverifiable(a.entries, a.repo)
    for u in unver:
        print('UNVERIFIABLE: ' + u)
    print('entry fields check: %d problem(s), %d entry(ies) stale, %d unverifiable%s%s'
          % (len(probs), len(stales), len(unver), (' and announced in ' + a.pushed_range) if a.pushed_range else '',
             ('; %d derived byte problem(s) suppressed because a refusal explains the range' % len(derived))
             if derived else ''))
    return 0 if not probs and not refusal else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
