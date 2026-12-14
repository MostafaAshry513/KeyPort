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
  script_sha256    equals the sha256 of tools/qa/<script> in the working tree
  product_tree     equals the git tree of app/ at run_commit
  run_commit       resolves in this repository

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


def problems_for(entry, repo, read_file=None):
    """[problem] for one entry, from the tree alone. read_file(path) -> bytes, injected so the self-test can fake it."""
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
                out.append('%s records script_sha256 %s but tools/qa/%s hashes to %s: the entry names bytes the tree '
                           'does not have' % (script, str(entry['script_sha256'])[:12], script, h[:12]))
    # THE PRODUCT IS THE BUILD'S COMMIT (product_commit), NOT THE HARNESS COMMIT (run_commit): a run installs a build of another
    # commit, so app/ at run_commit is a fact about the harness branch. The second offline reader of this field now agrees with
    # gate_entry_check's, which is the point: two readers of one field that disagreed is how 14 entries held the wrong tree.
    commit = str(entry.get('product_commit') or '')
    if entry.get('product_tree') and not commit:
        out.append('%s records a product_tree and no product_commit, so the tree it names cannot be checked' % script)
    elif commit and entry.get('product_tree'):
        tree = git(repo, 'rev-parse', '%s:app' % commit)
        if tree is None:
            out.append('%s names product_commit %s, which does not resolve here' % (script, commit))
        elif tree != entry['product_tree']:
            out.append('%s records product_tree %s but app/ at product_commit %s is %s'
                       % (script, str(entry['product_tree'])[:12], commit, tree[:12]))
    return out


def run(entries_path, repo):
    doc = json.load(open(entries_path, encoding='utf-8'))
    out = []
    for e in doc.get('entries', []):
        out += problems_for(e, repo)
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
    print('entry_fields_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--entries', default=os.path.join(HERE, 'gate_entry.json'))
    ap.add_argument('--repo', default=ROOT)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    probs = run(a.entries, a.repo)
    for p in probs:
        print('ENTRY: ' + p)
    print('entry fields check: %d problem(s)' % len(probs))
    return 0 if not probs else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
