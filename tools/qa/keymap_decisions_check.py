#!/usr/bin/env python3
"""Every command with no default chord must have a written decision, and only those commands may have one.

The item this closes read "52 commands ship with no default chord", which sounds like fifty-two oversights and
is not: most of them are decisions. A decision is only worth writing down if it stays true, so this check runs
both directions. A command that loses its chord and gains no line fails. A line that names a command which has
since gained a chord fails too, because that line is now a lie about the tree - the command it calls unbound is
bound, and whoever bound it has to say so here in the same commit.

The decision words are closed. `palette-only` is a deliberate no; `no-key` is a surface rather than a command;
`blocked` means the command does not work yet. A new word has to be added here on purpose, which is the point of a
closed set. There was a fourth, `bound-pending`, for a chord that worked on a branch but not on this tree; it is
gone because those nineteen landed, and the check red at every commit in between would have caught it if they had
not.

WHAT IT PROVES: every chordless command has a decision with a reason, and no decision describes a command that
has a chord. What it does NOT prove: that the reason is the right reason. Read the line before believing it.

Usage: keymap_decisions_check.py [--commands FILE] [--settings FILE] [--doc FILE] [--self-test]
"""
import argparse
import os
import re
import sys
import tempfile

DECISIONS = {'palette-only', 'no-key', 'blocked'}
ROW = re.compile(r'^\|\s*`([a-z]+\.[A-Za-z]+)`\s*\|\s*([a-z-]+)\s*\|\s*(.+?)\s*\|\s*$')
MIN_REASON = 20


def chordless(commands_path, settings_path):
    """Commands cmdIds declares that Settings.DEFAULTS gives no chord."""
    src = open(commands_path, encoding='utf-8').read()
    start = src.index('private val cmdIds')
    end = src.index('private fun reloadKeymap')
    ids = set(re.findall(r'"([a-z]+\.[A-Za-z]+)"\s*to\s*\{', src[start:end]))
    settings = open(settings_path, encoding='utf-8').read()
    block = re.search(r'val DEFAULTS: List<Binding> = listOf\((.*?)\)\.map', settings, re.S)
    if not block:
        raise SystemExit('DEFAULTS block not found in ' + settings_path)
    bound = {c for _, c in re.findall(r'"([^"]+)"\s*to\s+"([^"]+)"', block.group(1))}
    if not ids:
        raise SystemExit('no cmdIds found in ' + commands_path)
    return ids, bound, ids - bound


def read_doc(doc_path):
    rows, problems = {}, []
    for n, line in enumerate(open(doc_path, encoding='utf-8'), 1):
        m = ROW.match(line.rstrip('\n'))
        if not m:
            continue
        cmd, decision, reason = m.group(1), m.group(2), m.group(3)
        if cmd in rows:
            problems.append('line %d: %s is decided twice' % (n, cmd))
            continue
        if decision not in DECISIONS:
            problems.append('line %d: %s has decision %r, not one of %s'
                            % (n, cmd, decision, ', '.join(sorted(DECISIONS))))
        if len(reason) < MIN_REASON:
            problems.append('line %d: %s has no reason worth the name: %r' % (n, cmd, reason))
        rows[cmd] = (decision, reason)
    return rows, problems


def check(commands_path, settings_path, doc_path):
    ids, bound, unbound = chordless(commands_path, settings_path)
    rows, problems = read_doc(doc_path)
    missing = sorted(unbound - set(rows))
    stale = sorted(set(rows) - unbound)
    for cmd in missing:
        problems.append('%s has no default chord and no decision in %s' % (cmd, os.path.basename(doc_path)))
    for cmd in stale:
        why = 'it has a chord now' if cmd in bound else 'cmdIds does not declare it'
        problems.append('%s is decided in the doc but %s' % (cmd, why))
    counts = {}
    for decision, _ in rows.values():
        counts[decision] = counts.get(decision, 0) + 1
    summary = '%d commands, %d with a chord, %d without, %d decisions: %s' % (
        len(ids), len(bound), len(unbound), len(rows),
        ', '.join('%s %d' % (k, counts[k]) for k in sorted(counts)))
    return problems, summary


def self_test():
    """The check must go red on a tree that differs, or it proves nothing."""
    tmp = tempfile.mkdtemp()
    cmds = os.path.join(tmp, 'Commands.kt')
    settings = os.path.join(tmp, 'Settings.kt')
    doc = os.path.join(tmp, 'DOC.md')
    open(cmds, 'w').write(
        'private val cmdIds: Map<String, () -> Unit> = mapOf(\n'
        '    "a.one" to { runCmdId("a.one") },\n'
        '    "a.two" to { runCmdId("a.two") },\n'
        '    "a.three" to { runCmdId("a.three") },\n'
        ')\n\nprivate fun reloadKeymap() {}\n')
    open(settings, 'w').write(
        'val DEFAULTS: List<Binding> = listOf(\n'
        '    "ctrl+1" to "a.one",\n'
        ').map { it }\n')
    good = ('| command | decision | reason |\n|---|---|---|\n'
            '| `a.two` | palette-only | rare enough that a chord would be wasted |\n'
            '| `a.three` | blocked | the command refuses until its feature lands |\n')
    open(doc, 'w').write(good)
    problems, summary = check(cmds, settings, doc)
    if problems:
        print('SELFTEST FAIL: a correct doc was reported wrong: %s' % problems)
        return 1
    print('selftest: correct doc passes -> ' + summary)

    cases = {
        'a missing decision': good.replace(
            '| `a.three` | blocked | the command refuses until its feature lands |\n', ''),
        'a stale decision': good + '| `a.one` | palette-only | this one has a chord and should not be here |\n',
        'an invented word': good.replace('| `a.two` | palette-only |', '| `a.two` | someday-maybe |'),
        'a decision word that no longer exists': good.replace('| `a.two` | palette-only |', '| `a.two` | bound-pending |'),
        'a reason that says nothing': good.replace(
            'rare enough that a chord would be wasted', 'no'),
    }
    for name, text in cases.items():
        open(doc, 'w').write(text)
        problems, _ = check(cmds, settings, doc)
        if not problems:
            print('SELFTEST FAIL: %s went green' % name)
            return 1
        print('selftest: %s -> red (%s)' % (name, problems[0]))
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--commands', default='app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
    ap.add_argument('--settings', default='app/src/main/kotlin/app/keyport/ide/Settings.kt')
    ap.add_argument('--doc', default='docs/KEYMAP-DECISIONS.md')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    problems, summary = check(a.commands, a.settings, a.doc)
    for p in problems:
        print('FAIL ' + p)
    print(summary)
    print('RESULT: ' + ('FAIL' if problems else 'PASS'))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
