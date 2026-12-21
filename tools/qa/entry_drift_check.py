#!/usr/bin/env python3
"""Which gate entries name bytes the tree no longer has, said before a push rather than after a gate.

WHY THIS EXISTS
  On 2026-12-21 the full gate run 50801711119 redded at gate-entry-post with thirteen entries whose script_sha256 no longer
  matched the file: arabic_ime_rows.sh, bar_clipboard_rows.sh, bracket_rows.sh, caret_rows.sh, completion_ime_rows.sh,
  folder_open_rows.sh, gap_rows.sh, gate_walk.sh, merged_flip_rows.sh, pal_rail_rows.sh, pty_rows.sh, qa_touch.sh and
  tablet_rows.sh. Every one of them was legitimate drift - a landing changed the script - and the landing had no way to
  know it would cost a gate run, because nothing on the host side said so before the push.

  It cannot be fixed by rewriting the hashes. script_sha256 is "the script's sha256 AT run_commit, the bytes that ran"; a
  hash recomputed from the working tree would make an old run claim it measured bytes it never saw, which is the same lie
  as a row that cannot fail. The entry is re-baselined by the next green gate run, whose post step prints the block and
  whose refresh step writes it - so the only useful thing a push can do is SAY which entries are waiting for that run.

WHAT IT DOES, AND WHAT IT DELIBERATELY DOES NOT DO
  For every entry in gate_entry.json whose script is in the tree, it compares the recorded script_sha256 with the sha256
  of tools/qa/<script> now. A mismatch is printed as DRIFT and does not fail: a landing that changes a script is supposed
  to make its record stale, and reding that would forbid the very landing that necessitates the re-record.

  What DOES fail is a record that cannot be trusted at all: a script_sha256 that is not a sha256, an entry whose script
  does not exist in the tree, or an entry with no script or no hash. Those are corrupt, not stale, and no future gate run
  can re-baseline a record that does not name a file.

  The output is one line per drifted entry with both hashes abbreviated, then a count, so a landing reads it as "these
  thirteen will red the post step and the next green run re-records them" rather than as a failure.

USAGE
  entry_drift_check.py                     the drift list, exit 0 unless a record is corrupt
  entry_drift_check.py --entries PATH      a different gate_entry.json (the self-test uses this)
  entry_drift_check.py --self-test         proves both directions on a tree built to break it
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ENTRIES = os.path.join(HERE, 'gate_entry.json')
ROOT = os.path.dirname(os.path.dirname(HERE))


def entries_of(path):
    d = json.load(open(path, encoding='utf-8'))
    if isinstance(d, dict):
        return d.get('entries', []), d
    return d, None


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, 'rb') as fh:
        for chunk in iter(lambda: fh.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


def judge(path=ENTRIES, root=ROOT):
    """(drifted, corrupt) - drifted entries are reported, corrupt ones are the only red."""
    ents, _ = entries_of(path)
    drifted, corrupt = [], []
    for e in ents:
        script = e.get('script') or ''
        rec = e.get('script_sha256') or ''
        if not script:
            corrupt.append(('(no script)', 'entry names no script, so no file can ever match it'))
            continue
        if len(rec) != 64 or any(c not in '0123456789abcdef' for c in rec.lower()):
            corrupt.append((script, 'script_sha256 is not a sha256: %r' % (rec[:24] or '')))
            continue
        fp = os.path.join(root, 'tools', 'qa', script)
        if not os.path.exists(fp):
            corrupt.append((script, 'the script is not in this tree at tools/qa/%s' % script))
            continue
        cur = sha256_of(fp)
        if cur != rec:
            drifted.append((script, rec[:8], cur[:8]))
    return drifted, corrupt


def main(argv):
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument('--entries', default=ENTRIES)
    ap.add_argument('--root', default=ROOT)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)

    if a.self_test:
        return self_test()

    drifted, corrupt = judge(a.entries, a.root)
    for script, was, now in drifted:
        print('DRIFT  %-28s recorded %s, the tree has %s' % (script, was, now))
    if drifted:
        print('entry drift: %d entry(s) name bytes this tree no longer has. That is not a red: the next green gate run '
              'prints their blocks and re-records them. It does mean gate-entry-post will red until it does.' % len(drifted))
    else:
        print('entry drift: every entry names the bytes this tree has')
    for script, why in corrupt:
        print('CORRUPT  %-26s %s' % (script, why), file=sys.stderr)
    return 1 if corrupt else 0


def self_test():
    """Both directions on a scratch tree: a drifted record is reported and exit 0, a corrupt one reds."""
    tmp = tempfile.mkdtemp(prefix='entrydrift-')
    ok = True

    def case(name, got, want):
        nonlocal ok
        if got != want:
            ok = False
            print('FAIL %s: got %r want %r' % (name, got, want))

    try:
        os.makedirs(os.path.join(tmp, 'tools', 'qa'))
        s = os.path.join(tmp, 'tools', 'qa', 'a_rows.sh')
        open(s, 'w').write('#!/bin/sh\necho hi\n')
        cur = sha256_of(s)
        ent = os.path.join(tmp, 'gate_entry.json')

        # 1. an entry naming the bytes the tree has: no drift, nothing corrupt
        json.dump({'entries': [{'script': 'a_rows.sh', 'script_sha256': cur}]}, open(ent, 'w'))
        d, c = judge(ent, tmp)
        case('a fresh entry is neither drifted nor corrupt', (d, c), ([], []))

        # 2. the script changes under the entry: drift, still exit 0, and the script is named
        open(s, 'a').write('# a later line\n')
        d, c = judge(ent, tmp)
        case('a changed script is drift', (len(d), len(c), d[0][0]), (1, 0, 'a_rows.sh'))
        case('drift does not fail the check', main(['--entries', ent, '--root', tmp]), 0)

        # 3. a hash that is not a sha256: corrupt, and it reds
        json.dump({'entries': [{'script': 'a_rows.sh', 'script_sha256': 'deadbeef'}]}, open(ent, 'w'))
        d, c = judge(ent, tmp)
        case('a short hash is corrupt', (len(d), len(c)), (0, 1))
        case('a corrupt record reds', main(['--entries', ent, '--root', tmp]), 1)

        # 4. an entry whose script is not in the tree: corrupt, because no gate run can ever re-baseline it
        json.dump({'entries': [{'script': 'gone_rows.sh', 'script_sha256': 'a' * 64}]}, open(ent, 'w'))
        d, c = judge(ent, tmp)
        case('a missing script is corrupt', (len(d), len(c)), (0, 1))

        # 5. an entry with no script at all: corrupt
        json.dump({'entries': [{'script_sha256': 'a' * 64}]}, open(ent, 'w'))
        d, c = judge(ent, tmp)
        case('an entry with no script is corrupt', (len(d), len(c)), (0, 1))

        print('entry drift self-test: %s' % ('passed' if ok else 'FAILED'))
        return 0 if ok else 1
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
