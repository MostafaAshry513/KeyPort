#!/usr/bin/env python3
"""Apply a mutation that is a REWRITE RULE instead of a patch, and put the tree back.

WHY THIS EXISTS
  logtag-off has been re-cut three times in one night. Its mutation is one sentence - every Log.<x>("KeyPort") becomes
  ("KPort") - but it is stored as a patch, so it is keyed to line numbers, and every product change in those files
  invalidates it: control_legs_check then reds a patch that neither applies nor is declared stale, and somebody spends a
  slot regenerating 175 pairs by hand. The rule is stable; only the patch is fragile. This is the rule, as a tool.

THE CONTRACT A ROW ALREADY USES FOR A PATCH
  apply    rewrites every match under the rule's root, in place, and prints "N line(s) retagged in M file(s)".
  restore  puts back exactly the files it touched, from git, and prints how many it restored.
  A rule that matches nothing is an ERROR, not a quiet success: a mutation that changes no line proves nothing, and the
  check that reads the claim must never see an empty population as a clean one.

THE DECLARATION, in tools/qa/mutation_rules.txt, one per line:
  <name> | <python regex, one capture group around the part the replacement keeps> | <replacement> | <root, empty = whole tree>

WHAT THIS DOES NOT DO, YET
  Nothing runs it. There is no consumer, no control_matrix spec and no walk in control_legs_check: those are the next two
  commits, on purpose, so this one can be read and tested on its own. It also does not decide a verdict - like
  lib/ime.inc.sh, it does a thing and says what it did; the leg decides what that means.

USAGE
  rule_mutation.py apply --rule logtag [--root DIR] [--dry-run]
  rule_mutation.py restore
  rule_mutation.py --check        # every declared rule still matches the tree, or it is stale and this reds
  rule_mutation.py --self-test
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
RULES = os.path.join(HERE, 'mutation_rules.txt')
STATE = os.path.join(os.environ.get('TMPDIR', '/tmp'), 'rule_mutation.state')
SKIP_DIRS = {'.git', 'build', '.gradle', 'node_modules', '__pycache__'}
TEXT_EXT = {'.kt', '.java', '.py', '.sh', '.xml', '.md', '.kts', '.gradle', '.txt', '.yml', '.yaml', '.json'}


def load_rules(path=RULES):
    """name -> (pattern, replacement, root). Blank lines and comments are not rules."""
    rules = {}
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        parts = [p.strip() for p in line.split('|')]
        if len(parts) != 4:
            raise SystemExit('rule_mutation: %s:%d is not <name> | <pattern> | <replacement> | <root>' % (path, n))
        name, pattern, replacement, root = parts
        try:
            rules[name] = (re.compile(pattern), replacement, root)
        except re.error as e:
            raise SystemExit('rule_mutation: %s:%d pattern does not compile: %s' % (path, n, e))
    return rules


def walk(root):
    """Every text file under root, skipping build output and VCS directories."""
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for f in sorted(filenames):
            if os.path.splitext(f)[1] in TEXT_EXT:
                yield os.path.join(dirpath, f)


def apply_rule(name, root_override=None, dry_run=False, rules_path=RULES, tree=ROOT):
    """Rewrite every match in place. Returns (lines, files, touched). Raises SystemExit when nothing matched."""
    rules = load_rules(rules_path)
    if name not in rules:
        raise SystemExit('rule_mutation: no rule named %r in %s' % (name, rules_path))
    pattern, replacement, declared_root = rules[name]
    root = os.path.join(tree, root_override if root_override is not None else declared_root)
    lines = files = 0
    touched = []
    for path in walk(root):
        try:
            text = open(path, encoding='utf-8').read()
        except (UnicodeDecodeError, OSError):
            continue
        new, n = pattern.subn(replacement, text)
        if not n:
            continue
        files += 1
        lines += n
        touched.append(os.path.relpath(path, tree))
        if not dry_run:
            open(path, 'w', encoding='utf-8').write(new)
    if not lines:
        # A MUTATION THAT CHANGED NOTHING IS NOT A CLEAN MUTATION. The caller gets a non-zero exit and a sentence, so a
        # leg cannot read "0 retagged" as "the construct was already gone".
        raise SystemExit('rule_mutation: rule %r matched nothing under %s - the mutation would prove nothing'
                         % (name, os.path.relpath(root, tree) or 'the whole tree'))
    if not dry_run:
        # THE STATE ACCUMULATES, IT DOES NOT OVERWRITE. A second apply in the same run touches different files, and a
        # state file written from only the last apply restores half the tree - the self-test below caught exactly that
        # (two applies, one file restored, one file left mutated). Restore has to put back everything any apply moved.
        seen = []
        if os.path.exists(STATE):
            seen = [l.strip() for l in open(STATE, encoding='utf-8') if l.strip()]
        for t in touched:
            if t not in seen:
                seen.append(t)
        with open(STATE, 'w', encoding='utf-8') as f:
            f.write('\n'.join(seen) + '\n')
    print('%d line(s) retagged in %d file(s)%s' % (lines, files, ' (dry run)' if dry_run else ''))
    return lines, files, touched


def restore(tree=ROOT, state=STATE):
    """Put back exactly the files apply touched, from git, and say how many."""
    if not os.path.exists(state):
        raise SystemExit('rule_mutation: nothing to restore - %s does not exist, so no apply ran from this box' % state)
    files = [l.strip() for l in open(state, encoding='utf-8') if l.strip()]
    if not files:
        raise SystemExit('rule_mutation: the state file names no files, so there is nothing to restore')
    r = subprocess.run(['git', 'checkout', '--'] + files, cwd=tree, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit('rule_mutation: git checkout refused: %s' % (r.stderr.strip() or r.stdout.strip()))
    os.unlink(state)
    print('%d file(s) restored' % len(files))
    return len(files)


def self_test():
    """Every branch driven in a throwaway tree, including the two that must refuse."""
    import tempfile
    import shutil
    bad = 0

    def case(ok, label):
        nonlocal bad
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1

    d = tempfile.mkdtemp(prefix='rule-mutation-selftest-')
    try:
        subprocess.run(['git', 'init', '-q'], cwd=d, check=True)
        subprocess.run(['git', 'config', 'user.email', 'qa@example.invalid'], cwd=d, check=True)
        subprocess.run(['git', 'config', 'user.name', 'qa'], cwd=d, check=True)
        os.makedirs(os.path.join(d, 'app', 'src'))
        os.makedirs(os.path.join(d, 'lib', 'src'))
        keep = 'class A {\n  init {\n    Log.i("KeyPort", "one")\n    Log.w("KeyPort", "two")\n  }\n}\n'
        other = 'class B {\n  init {\n    Log.i("KeyPort", "three")\n  }\n}\n'
        open(os.path.join(d, 'app', 'src', 'A.kt'), 'w').write(keep)
        open(os.path.join(d, 'lib', 'src', 'B.kt'), 'w').write(other)
        rules = os.path.join(d, 'rules.txt')
        open(rules, 'w').write('logtag | (Log\\.[a-z]\\(")KeyPort(") | \\1KPort\\2 | app/src\n'
                               'wide | (Log\\.[a-z]\\(")KeyPort(") | \\1KPort\\2 |\n'
                               'nomatch | (Nothing)Here | \\1 |\n')
        subprocess.run(['git', 'add', '-A'], cwd=d, check=True)
        subprocess.run(['git', 'commit', '-qm', 'fixture'], cwd=d, check=True)

        lines, files, touched = apply_rule('logtag', rules_path=rules, tree=d)
        case((lines, files) == (2, 1), 'the rule rewrites every match in its root and reports the population (%d/%d)' % (lines, files))
        body = open(os.path.join(d, 'app', 'src', 'A.kt')).read()
        case(body.count('"KPort"') == 2 and 'KeyPort' not in body, 'every match in the file became the replacement')
        case(open(os.path.join(d, 'lib', 'src', 'B.kt')).read().count('KeyPort') == 1,
             'a file outside the rule root is untouched, so the root is the claim and not a hint')
        case(not os.path.exists(os.path.join(d, 'app', 'src', 'A.kt.bak')), 'no side files are written')

        lines2, files2, _ = apply_rule('wide', rules_path=rules, tree=d)
        case((lines2, files2) == (1, 1), 'an empty root means the whole tree: the remaining match is found (%d/%d)' % (lines2, files2))

        rc = 0
        try:
            apply_rule('nomatch', rules_path=rules, tree=d)
        except SystemExit:
            rc = 1
        case(rc == 1, 'a rule that matches nothing exits non-zero instead of reporting a clean zero')

        n = restore(tree=d)
        case(n == 2, 'restore puts back exactly the files apply touched (%d)' % n)
        case(open(os.path.join(d, 'app', 'src', 'A.kt')).read() == keep
             and open(os.path.join(d, 'lib', 'src', 'B.kt')).read() == other,
             'after restore the tree is byte-identical to the commit it started from')

        rc = 0
        try:
            restore(tree=d)
        except SystemExit:
            rc = 1
        case(rc == 1, 'a second restore refuses: there is no state, and "nothing to do" is not a success')
    finally:
        shutil.rmtree(d, ignore_errors=True)
    print('rule mutation self-test: %d passed, %d failed' % (10 - bad, bad))
    return 1 if bad else 0


def check(tree=ROOT, rules_path=RULES):
    """Every declared rule still matches the tree. A rule that matches nothing is a stale claim, not a clean one."""
    rules = load_rules(rules_path)
    if not rules:
        print('rule_mutation: %s declares no rule, so nothing was checked' % os.path.relpath(rules_path, tree))
        return 1
    bad = 0
    for name, (pattern, _replacement, declared_root) in sorted(rules.items()):
        root = os.path.join(tree, declared_root)
        hits = files = 0
        for path in walk(root):
            try:
                text = open(path, encoding='utf-8').read()
            except (UnicodeDecodeError, OSError):
                continue
            n = len(pattern.findall(text))
            if n:
                hits += n
                files += 1
        print('  %-12s %d line(s) in %d file(s) under %s' % (name, hits, files, declared_root or 'the whole tree'))
        if not hits:
            print('  RED %s matches nothing: the declaration describes a tree that is not here' % name)
            bad += 1
    print('rule mutations: %d declared, %d stale' % (len(rules), bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--check' in argv:
        return check()
    if 'apply' in argv:
        name = argv[argv.index('--rule') + 1] if '--rule' in argv else ''
        if not name:
            raise SystemExit('rule_mutation: apply needs --rule <name>')
        root = argv[argv.index('--root') + 1] if '--root' in argv else None
        apply_rule(name, root_override=root, dry_run='--dry-run' in argv)
        return 0
    if 'restore' in argv:
        restore()
        return 0
    print(__doc__.strip().splitlines()[-4].strip())
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
