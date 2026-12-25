#!/usr/bin/env python3
"""A mutation that leaves part of its own claim alive, and the check that says so.

WHY THIS EXISTS
  2026-12-20, ratifying a re-cut of logtag-off.patch: the pair sets held exactly - 80 removed lines and 80 added, identical
  to the previous version, both directions - and the patch still left 24 lines of the tree logging under "KeyPort",
  including all eleven picker lines the newest rows read. The re-cut had compared the new patch against the OLD PATCH,
  which can only catch a flip that was LOST. It cannot see a line the tree GAINED, so every re-cut proved no loss and
  nothing about an omission, and the mutation's own claim - no line logs under KeyPort - had been false since the picker
  and git.blame lines arrived.

  Two comparisons, and neither one is a control alone:
    - against the previous patch: catches LOSS (a flip that disappeared from the mutation);
    - against the tree: catches OMISSION (a matching line the mutation never covered).
  This file is the second one. The first is the set comparison a re-cut does by hand.

  AND COUNT PAIRS BY CONTENT, NOT BY ADJACENCY. The ratification that found this reported "74 pairs on each side" where
  the patch carries 80: 74 is how many removals are immediately followed by their addition, and six flips sit at the end
  of a multi-line block, so their addition is not adjacent. A comparison that walks adjacent lines covers 74 of the 80 and
  would not notice a change in the other six. The set comparison used here pairs by content and counts 80.

WHAT IT CHECKS
  tools/qa/mutation_coverage.txt declares, per mutation, a pattern and the root it applies to. For each declaration:
    1. the patch is readable, and it APPLIES to this tree (the hunks are replayed in memory, context and all, so a stale
       patch reds here as well as in control_legs_check - with the reason);
    2. after that apply, NO line under the root matches the pattern. A survivor is named file:line, and the count is
       printed with its population so "0 survivors" cannot be read as "nothing was read";
    3. the pattern matches at least one line of the tree BEFORE the apply, because a coverage claim about a construct
       that has left the tree is stale and would otherwise pass forever.
  Exit 0 clean, 1 on any red, 2 when a declaration could not be read at all - a check that reached nothing is not a pass.

USAGE
  python3 tools/qa/mutation_coverage_check.py              every declaration
  python3 tools/qa/mutation_coverage_check.py --self-test prove each red fires
"""
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DECL = os.path.join(HERE, 'mutation_coverage.txt')
HUNK_RE = re.compile(r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@')


class ApplyError(Exception):
    pass


def parse_patch(text):
    """{path: [hunk, ...]}, a hunk being (old_start, old_count, new_count, [(kind, line)])."""
    files, cur, hunk = {}, None, None
    for raw in text.splitlines():
        if raw.startswith('diff --git'):
            cur, hunk = None, None
            continue
        if raw.startswith('--- '):
            hunk = None
            continue
        if raw.startswith('+++ '):
            cur = raw[4:].strip()
            if cur.startswith('b/'):
                cur = cur[2:]
            files.setdefault(cur, [])
            continue
        m = HUNK_RE.match(raw)
        if m:
            if cur is None:
                raise ApplyError('a hunk before any file header')
            hunk = [int(m.group(1)), int(m.group(2) or 1), int(m.group(4) or 1), []]
            files[cur].append(hunk)
            continue
        if hunk is None:
            continue
        if raw.startswith('\\'):  # \ No newline at end of file
            continue
        if raw[:1] in (' ', '-', '+'):
            hunk[3].append((raw[0], raw[1:]))
    return files


def _matches_at(lines, at, want):
    if at < 0 or at + len(want) > len(lines):
        return False
    return all(lines[at + i].rstrip('\r\n') == w.rstrip() for i, w in enumerate(want))


def apply_hunks(lines, hunks, path):
    """Apply one file's hunks to its lines; returns the new lines. Raises ApplyError on any mismatch."""
    out = []
    pos = 0
    delta = 0
    for old_start, old_count, new_count, body in hunks:
        start = old_start - 1 + delta
        # GIT APPLY FINDS A HUNK BY ITS CONTEXT, NOT BY ITS LINE NUMBER, and this applier has to do the same or it
        # reports a patch as stale that git applies: logtag-off's hunks name lines that moved when the syntax and
        # popup-pos commits landed, git found them by context, and a line-number-only apply called two of them broken.
        # The line number is the starting guess; when the context there does not match, the nearest match wins.
        want = [text for kind, text in body if kind in (' ', '-')]
        if want and not _matches_at(lines, start, want):
            found = None
            for cand in range(0, len(lines) - len(want) + 1):
                if _matches_at(lines, cand, want):
                    found = cand
                    break
            if found is None:
                raise ApplyError('%s: the context of the hunk at line %d is nowhere in the file' % (path, old_start))
            start = found
        if start < pos:
            raise ApplyError('%s: hunks overlap at line %d' % (path, old_start))
        out.extend(lines[pos:start])
        pos = start
        for kind, text in body:
            if kind == ' ':
                if pos >= len(lines) or lines[pos].rstrip('\r\n') != text.rstrip():
                    raise ApplyError('%s: context does not match at line %d' % (path, pos + 1))
                out.append(lines[pos])
                pos += 1
            elif kind == '-':
                if pos >= len(lines) or lines[pos].rstrip('\r\n') != text.rstrip():
                    raise ApplyError('%s: the line to remove does not match at line %d' % (path, pos + 1))
                pos += 1
                delta -= 1
            else:
                out.append(text + '\n')
                delta += 1
    out.extend(lines[pos:])
    return out


def read_tree(path):
    try:
        with open(path, encoding='utf-8', errors='replace') as f:
            return f.readlines()
    except OSError:
        return None


def walk(root, suffixes):
    for base, _dirs, names in os.walk(root):
        for n in sorted(names):
            if n.endswith(suffixes):
                yield os.path.join(base, n)


def load_rule(name, decl):
    """(pattern, replacement, root) for a rule:<name> declaration, refusing a declaration that disagrees with the rule."""
    path = os.path.join(HERE, 'mutation_rules.txt')
    try:
        text = open(path, encoding='utf-8').read()
    except OSError as e:
        return ['rule %s: %s cannot be read (%s)' % (name, path, e)]
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        parts = [q.strip() for q in line.split('|')]
        if len(parts) != 4 or parts[0] != name:
            continue
        _n, pattern, replacement, root = parts
        # THE TWO FILES MUST DESCRIBE THE SAME CONSTRUCT. mutation_rules.txt carries the rewrite; this file carries the
        # claim. If their patterns differ, the coverage check would be proving a claim about one construct while the leg
        # applies another, and both would read clean.
        if pattern != decl:
            return ['rule %s: mutation_rules.txt declares %r and mutation_coverage.txt declares %r - two files describing '
                    'two different constructs' % (name, pattern, decl)]
        return pattern, replacement, root
    return ['rule %s: no such rule in mutation_rules.txt' % name]


def check_rule(name, pattern, replacement, subroot, quiet=False):
    """(problems, survivors, tree_matches) for a rule declaration: apply in memory, nothing under the root may survive."""
    rx = re.compile(pattern)
    root = os.path.join(ROOT, subroot)
    tree_matches, survivors = 0, []
    for full in walk(root, ('.kt', '.java', '.xml')):
        rel = os.path.relpath(full, ROOT)
        lines = read_tree(full) or []
        text = ''.join(lines)
        tree_matches += sum(1 for l in lines if rx.search(l))
        after = rx.sub(replacement, text)
        for n, l in enumerate(after.splitlines(), 1):
            if rx.search(l):
                survivors.append('%s:%d %s' % (rel, n, l.strip()[:120]))
    problems = []
    if tree_matches == 0:
        problems.append('%s: nothing on this tree matches %r, so the coverage claim is stale and this check read nothing'
                        % (name, pattern))
    if survivors:
        problems.append('%s: %d line(s) still match %r after the rule is applied, so the mutation leaves part of its own '
                        'claim alive' % (name, len(survivors), pattern))
    if not quiet:
        print('  %-24s %d line(s) match before the apply, %d survive it' % (name, tree_matches, len(survivors)))
    return problems, survivors, tree_matches


def check_one(name, pattern, subroot, quiet=False):
    """(problems, survivors, tree_matches) for one declaration, patch-keyed or rule-keyed."""
    if name.startswith('rule:'):
        got = load_rule(name[5:], pattern)
        if isinstance(got, list):
            return got, [], 0
        rx_pattern, replacement, declared_root = got
        # THE DECLARATION'S ROOT WINS ONLY IF IT AGREES: the rule owns the root it rewrites, and a coverage entry that
        # claims less than the rewrite touches would pass while part of the claim went unmeasured.
        if (subroot or '') != (declared_root or ''):
            return ['%s: the coverage entry says root %r and the rule says %r' % (name, subroot, declared_root)], [], 0
        return check_rule(name, rx_pattern, replacement, subroot, quiet)
    rx = re.compile(pattern)
    patch_path = os.path.join(ROOT, 'tools', 'qa', 'mutations', name)
    problems, survivors = [], []
    try:
        text = open(patch_path, encoding='utf-8', errors='replace').read()
    except OSError as e:
        return ['%s: the declared patch cannot be read (%s)' % (name, e)], [], 0
    try:
        files = parse_patch(text)
    except ApplyError as e:
        return ['%s: %s' % (name, e)], [], 0
    if not files:
        return ['%s: carries no file diff this reader could see' % name], [], 0
    tree_matches = 0
    for path, hunks in sorted(files.items()):
        full = os.path.join(ROOT, path)
        before = read_tree(full)
        if before is None:
            problems.append('%s: %s is in the patch and not on this tree' % (name, path))
            continue
        if subroot and not path.startswith(subroot):
            continue
        tree_matches += sum(1 for l in before if rx.search(l))
        try:
            after = apply_hunks(before, hunks, path)
        except ApplyError as e:
            problems.append('%s: the patch does not apply - %s' % (name, e))
            continue
        for n, l in enumerate(after, 1):
            if rx.search(l):
                survivors.append('%s:%d %s' % (path, n, l.strip()[:120]))
    # A LINE THE PATCH DOES NOT TOUCH AT ALL IS STILL PART OF THE CLAIM. The patch's own file list is not the population:
    # the population is every file under the root, which is how the picker lines in MainActivity were found to be covered
    # by nothing - they were in a file the patch edits, so counting only the patch's files would have found them, but a
    # construct in a file the patch never names would not have been.
    for full in walk(os.path.join(ROOT, subroot) if subroot else ROOT, ('.kt', '.java', '.xml')):
        rel = os.path.relpath(full, ROOT)
        if rel in files:
            continue
        for n, l in enumerate(read_tree(full) or [], 1):
            if rx.search(l):
                tree_matches += 1
                survivors.append('%s:%d %s (this file is not in the patch at all)' % (rel, n, l.strip()[:110]))
    if tree_matches == 0:
        problems.append('%s: nothing on this tree matches %r, so the coverage claim is stale and this check read nothing'
                        % (name, pattern))
    if survivors:
        problems.append('%s: %d line(s) still match %r after the patch is applied, so the mutation leaves part of its own '
                        'claim alive' % (name, len(survivors), pattern))
    if not quiet:
        print('  %-24s %d line(s) match before the apply, %d survive it'
              % (name, tree_matches, len(survivors)))
    return problems, survivors, tree_matches


def read_declarations(path):
    out = []
    for raw in open(path, encoding='utf-8'):
        line = raw.strip()
        if not line or line.startswith('#'):
            continue
        parts = [p.strip() for p in line.split('|')]
        if len(parts) < 3:
            raise ValueError('a declaration needs patch | pattern | root: %r' % line)
        out.append((parts[0], parts[1], parts[2]))
    return out


def run():
    try:
        decls = read_declarations(DECL)
    except (OSError, ValueError) as e:
        print('mutation coverage: %s' % e)
        return 2
    if not decls:
        print('mutation coverage: %s declares nothing, so no mutation was checked' % DECL)
        return 2
    problems = []
    print('mutation coverage: %d declaration(s)' % len(decls))
    for name, pattern, subroot in decls:
        probs, survivors, _ = check_one(name, pattern, subroot)
        problems += probs
        for s in survivors[:6]:
            print('    SURVIVOR ' + s)
        if len(survivors) > 6:
            print('    ... and %d more' % (len(survivors) - 6))
    for p in problems:
        print('RED ' + p)
    print('mutation coverage: %d of %d declaration(s) clean' % (len(decls) - len({p.split(':')[0] for p in problems}), len(decls)))
    return 1 if problems else 0


def self_test():
    """Four trees that differ only in whether the mutation covers its own claim. A check nobody has seen red is not a check."""
    fails = 0
    src = ('package x\n'
           'fun a() {\n'
           '    android.util.Log.i("KeyPort", "one")\n'
           '    android.util.Log.i("KeyPort", "two")\n'
           '}\n')
    pat = r'Log\.[a-z]\("KeyPort"'
    cases = [
        # name, second-file, patch body, want_red
        ('covers every line', None,
         'diff --git a/app/A.kt b/app/A.kt\n--- a/app/A.kt\n+++ b/app/A.kt\n@@ -1,5 +1,5 @@\n'
         ' package x\n fun a() {\n-    android.util.Log.i("KeyPort", "one")\n-    android.util.Log.i("KeyPort", "two")\n'
         '+    android.util.Log.i("KPort", "one")\n+    android.util.Log.i("KPort", "two")\n }\n', False),
        ('leaves one line alive', None,
         'diff --git a/app/A.kt b/app/A.kt\n--- a/app/A.kt\n+++ b/app/A.kt\n@@ -1,5 +1,5 @@\n'
         ' package x\n fun a() {\n-    android.util.Log.i("KeyPort", "one")\n'
         '+    android.util.Log.i("KPort", "one")\n     android.util.Log.i("KeyPort", "two")\n }\n', True),
        ('never touches a second file', 'package y\nfun b() { android.util.Log.i("KeyPort", "three") }\n',
         'diff --git a/app/A.kt b/app/A.kt\n--- a/app/A.kt\n+++ b/app/A.kt\n@@ -1,5 +1,5 @@\n'
         ' package x\n fun a() {\n-    android.util.Log.i("KeyPort", "one")\n-    android.util.Log.i("KeyPort", "two")\n'
         '+    android.util.Log.i("KPort", "one")\n+    android.util.Log.i("KPort", "two")\n }\n', True),
        ('a patch that does not apply', None,
         'diff --git a/app/A.kt b/app/A.kt\n--- a/app/A.kt\n+++ b/app/A.kt\n@@ -1,5 +1,5 @@\n'
         ' package x\n fun a() {\n-    android.util.Log.i("KeyPort", "gone")\n'
         '+    android.util.Log.i("KPort", "gone")\n }\n', True),
    ]
    global ROOT
    real_root = ROOT
    for name, second, patch, want_red in cases:
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, 'tools', 'qa', 'mutations'))
            os.makedirs(os.path.join(d, 'app'))
            open(os.path.join(d, 'app', 'A.kt'), 'w').write(src)
            if second:
                open(os.path.join(d, 'app', 'B.kt'), 'w').write(second)
            open(os.path.join(d, 'tools', 'qa', 'mutations', 'm.patch'), 'w').write(patch)
            ROOT = d
            problems, survivors, matches = check_one('m.patch', pat, 'app', quiet=True)
            got_red = bool(problems)
            ok = got_red == want_red
            print('  %-34s %s (expected %s) %s' % (name, 'RED' if got_red else 'clean',
                                                   'red' if want_red else 'clean',
                                                   '' if ok else '  <- WRONG'))
            if not ok:
                fails += 1
                for p in problems:
                    print('      ' + p)
        finally:
            ROOT = real_root
            import shutil
            shutil.rmtree(d, ignore_errors=True)
    # A declaration whose construct has left the tree is stale, not clean.
    d = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(d, 'tools', 'qa', 'mutations'))
        os.makedirs(os.path.join(d, 'app'))
        open(os.path.join(d, 'app', 'A.kt'), 'w').write('package x\n')
        open(os.path.join(d, 'tools', 'qa', 'mutations', 'm.patch'), 'w').write(
            'diff --git a/app/A.kt b/app/A.kt\n--- a/app/A.kt\n+++ b/app/A.kt\n@@ -1,1 +1,1 @@\n-package x\n+package y\n')
        ROOT = d
        problems, _s, _m = check_one('m.patch', pat, 'app', quiet=True)
        ok = any('stale' in p for p in problems)
        print('  %-34s %s (expected stale-red)' % ('a pattern nothing matches', 'RED' if ok else 'clean'))
        if not ok:
            fails += 1
    finally:
        ROOT = real_root
        import shutil
        shutil.rmtree(d, ignore_errors=True)
    print('mutation coverage self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 2


def main(argv):
    if '--self-test' in argv:
        return self_test()
    return run()


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
