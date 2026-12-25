#!/usr/bin/env python3
"""Refuse to export a patch whose base is not landed.

A patch cut on a tree that carries unlanded commits is not a patch, it is a
dependency nobody wrote down: the hunks look fine, they apply on the machine
that cut them, and they fail at someone else's desk. Four patches tonight cost a
round trip each that way, and the failure was invisible until it reached another
person.

The base is not remembered, it is read: `git format-patch` writes `From <sha>`
for the commit it exports, so the base is that commit's parent. When the parent
is reachable from origin/main the patch is exportable. When it is not, the patch
is refused unless its message carries

    DEPENDS ON: <sha>[, <sha>...]

naming the unlanded commits it stands on. Each named commit must exist, must
itself be unlanded, and one of them must carry the base - so the declaration is
a chain a reader can walk, not a word. Naming a landed commit is refused,
because that declares nothing.

A patch exported from another clone may name a commit this tree does not have;
then the message's own `BASE: <sha>` line is checked instead, so the rule still
holds where the commit objects are absent.

USAGE  patch_base_check.py [--main REF] FILE...      judge patches before export
       patch_base_check.py --self-test               the cases this must catch
"""
import re
import subprocess
import sys

FROM = re.compile(r'^From ([0-9a-f]{7,40}) ', re.M)
DEPENDS = re.compile(r'^DEPENDS ON:\s*(.+)$', re.M)
BASE = re.compile(r'^BASE:\s*([0-9a-f]{7,40})\s*$', re.M)
SHA = re.compile(r'[0-9a-f]{7,40}')


def judge_text(text, exists, is_ancestor, parent_of, main_ref='origin/main'):
    """(ok, why) for one patch's text. The git questions are injected so the
    cases below can answer them without a repository."""
    m = FROM.search(text)
    if not m:
        return False, 'no From line: not a format-patch export, so its base is unknown'
    cut = m.group(1)
    base = parent_of(cut) if exists(cut) else None
    if base is None:
        b = BASE.search(text)
        if not b:
            return False, ('cut commit %s is not in this repo and the message carries no BASE: '
                           'line, so its base cannot be checked' % cut[:8])
        base = b.group(1)
        if not exists(base):
            return False, 'BASE: names %s, which is not in this repo' % base[:8]
    if is_ancestor(base, main_ref):
        return True, 'base %s (parent of cut %s) is landed on %s' % (base[:8], cut[:8], main_ref)
    d = DEPENDS.search(text)
    if not d:
        return False, ('base %s (parent of cut %s) is not on %s and the message names no DEPENDS '
                       'ON: line - a patch on a patch is a dependency nobody wrote down'
                       % (base[:8], cut[:8], main_ref))
    named = [s for s in SHA.findall(d.group(1))]
    if not named:
        return False, 'DEPENDS ON: names no commit sha'
    for s in named:
        if not exists(s):
            return False, 'DEPENDS ON: names %s, which is not in this repo' % s[:8]
        if is_ancestor(s, main_ref):
            return False, ('DEPENDS ON: names %s, but that commit is already landed on %s, so it '
                           'declares nothing' % (s[:8], main_ref))
    if not any(is_ancestor(base, s) for s in named):
        return False, ('base %s is not reachable from any commit DEPENDS ON: names, so the '
                       'declaration does not lead to the base' % base[:8])
    return True, 'base %s (parent of cut %s) is unlanded and declared by DEPENDS ON: %s' % (
        base[:8], cut[:8], ', '.join(s[:8] for s in named))


def git(*a):
    return subprocess.run(('git',) + a, capture_output=True, text=True)


def real_git():
    def exists(sha):
        return git('cat-file', '-e', sha + '^{commit}').returncode == 0

    def is_ancestor(sha, ref):
        return git('merge-base', '--is-ancestor', sha, ref).returncode == 0

    def parent_of(sha):
        r = git('rev-parse', sha + '^')
        return r.stdout.strip() if r.returncode == 0 else None
    return exists, is_ancestor, parent_of


def self_test():
    ok = 0
    bad = 0

    def case(name, got, want):
        nonlocal ok, bad
        if got == want:
            ok += 1
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (got %r, want %r)' % (name, got, want))

    # 9999eeee is main; aaaa1111 is landed on it; bbbb2222, cccc3333 and dddd4444
    # are a chain of unlanded commits above it, which is tonight's shape.
    landed = {'9999eeee': True, 'aaaa1111': True, 'bbbb2222': True, 'cccc3333': True, 'dddd4444': True}
    parents = {'aaaa1111': '9999eeee', 'bbbb2222': 'aaaa1111',
               'cccc3333': 'bbbb2222', 'dddd4444': 'cccc3333'}
    tree = {'9999eeee': True, 'aaaa1111': True}

    def exists(sha):
        return sha in landed

    def is_ancestor(sha, ref):
        # a commit is its own ancestor, as git reports it
        return sha == ref or tree.get(sha, False)

    def parent_of(sha):
        return parents.get(sha)

    def patch(cut, body=''):
        return 'From %s Mon Sep 17 00:00:00 2001\nSubject: [PATCH] x\n\n%s\n\n---\n f | 1 +\n' % (cut, body)

    case('a patch cut on main exports',
         judge_text(patch('aaaa1111'), exists, is_ancestor, parent_of)[0], True)
    case('a patch cut on an unlanded commit is refused',
         judge_text(patch('cccc3333'), exists, is_ancestor, parent_of)[0], False)
    case('and the refusal names the missing declaration',
         'DEPENDS ON' in judge_text(patch('cccc3333'), exists, is_ancestor, parent_of)[1], True)
    case('and the refusal says which commit the base was read from',
         'parent of cut cccc3333' in judge_text(patch('cccc3333'), exists, is_ancestor, parent_of)[1], True)
    case('the same patch with its unlanded base declared exports',
         judge_text(patch('cccc3333', 'DEPENDS ON: bbbb2222'), exists, is_ancestor, parent_of)[0], True)
    case('a declaration that names a landed commit is refused',
         'already landed' in judge_text(
             patch('cccc3333', 'DEPENDS ON: 9999eeee'), exists, is_ancestor, parent_of)[1], True)
    case('a declaration that does not lead to the base is refused',
         'does not lead' in judge_text(
             patch('dddd4444', 'DEPENDS ON: bbbb2222'), exists, is_ancestor, parent_of)[1], True)
    case('a cut commit this tree does not have falls back to BASE:',
         judge_text(patch('ffff0000', 'BASE: aaaa1111'), exists, is_ancestor, parent_of)[0], True)
    case('and is refused when it names no BASE:',
         judge_text(patch('ffff0000'), exists, is_ancestor, parent_of)[0], False)
    case('a file that is not a format-patch export is refused',
         judge_text('diff --git a/x b/x\n', exists, is_ancestor, parent_of)[0], False)

    print('patch base check self-test: %d passed, %d failed' % (ok, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    main_ref = 'origin/main'
    if '--main' in argv:
        i = argv.index('--main')
        main_ref = argv[i + 1]
        argv = argv[:i] + argv[i + 2:]
    if not argv:
        print('patch base check: nothing to judge - name the patch files to export')
        return 2
    exists, is_ancestor, parent_of = real_git()
    bad = 0
    for p in argv:
        try:
            text = open(p, encoding='utf-8', errors='replace').read()
        except OSError as e:
            print('REFUSE %s: %s' % (p, e))
            bad += 1
            continue
        ok, why = judge_text(text, exists, is_ancestor, parent_of, main_ref)
        print('%s %s: %s' % ('PASS  ' if ok else 'REFUSE', p.rsplit('/', 1)[-1], why))
        if not ok:
            bad += 1
    print('patch base check: %d patch(es), %d refused' % (len(argv), bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
