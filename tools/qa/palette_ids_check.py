#!/usr/bin/env python3
"""Every palette row that shows a chord must name a command id, and the rows that do not can only get rarer.

A palette row used to print `c.keys`, a chord string written beside the label. That is a second copy of a fact the
keymap table owns, and the two drifted: the palette advertised Ctrl+Alt+T for "View: Cycle Color Theme" while the
table bound ctrl+k ctrl+t, so the row promised a chord keybindings.json could not reach and the table had never
heard of. The row now reads its chord from the loaded keymap, which means it needs the command id - and an entry
with no id shows nothing at all, because a blank cell is a gap a reader can see while an unverified chord is a lie.

This check holds the two halves of that:

  IDS   every `id = "x"` on a Cmd entry names a command cmdIds declares. A typo here is silent at runtime: the row
        simply draws no chord, and nothing else in the suite reads that string.
  COUNT the entries with no id are counted against tools/qa/palette_ids_baseline.txt and may only fall. It is a
        ratchet in both directions: a branch that adds an entry without an id fails, and a branch that gives one an
        id must lower the baseline in the same commit, or the number stays wrong and the next reader trusts it.

WHAT IT PROVES: the ids are real and the population of id-less rows is not growing. What it does NOT prove: that the
id a row carries is the command the row runs. That is gen_palette_reach's body match, and it is a different question.

Usage: palette_ids_check.py [--main FILE] [--baseline FILE] [--self-test]
"""
import argparse
import os
import re
import sys
import tempfile

# A palette entry is `Cmd("label", id = "file.save") { ... }` when it names a command, and `Cmd("label",
# keys = "Ctrl+PgDn") { ... }` when it does not. The id is the first thing after the label and is what this check
# counts; `keys` is the string the row used to print and no longer does.
ENTRY = re.compile(r'Cmd\("([^"]*)"(?:,\s*id\s*=\s*"([^"]*)")?(?:,\s*keys\s*=\s*"[^"]*")?\)\s*\{')


def measure(main_path, baseline_path):
    src = open(main_path, encoding='utf-8').read()
    start = src.index('private val cmdIds')
    end = src.index('private fun reloadKeymap')
    declared = set(re.findall(r'"([a-z]+\.[A-Za-z]+)"\s*to\s*\{', src[start:end]))
    if not declared:
        raise SystemExit('no cmdIds found in ' + main_path)
    entries = ENTRY.findall(src)
    if not entries:
        raise SystemExit('the Cmd list parsed to zero entries in ' + main_path)
    problems = []
    for label, cid in entries:
        if cid and cid not in declared:
            problems.append('%r carries id=%r, which cmdIds does not declare' % (label, cid))
    with_id = [e for e in entries if e[1]]
    without = [e for e in entries if not e[1]]
    baseline = None
    if os.path.exists(baseline_path):
        for line in open(baseline_path, encoding='utf-8'):
            line = line.split('#')[0].strip()
            if line:
                baseline = int(line)
                break
    if baseline is None:
        problems.append('%s declares no number, so the id-less rows are not counted' % baseline_path)
    elif len(without) > baseline:
        problems.append('%d palette entries have no command id, and the baseline allows %d: %s'
                        % (len(without), baseline, ', '.join(repr(e[0]) for e in without[:5])))
    elif len(without) < baseline:
        problems.append('the baseline is stale: it says %d and the tree has %d - lower it in the same commit'
                        % (baseline, len(without)))
    summary = '%d palette entries, %d with a command id, %d without (baseline %s)' % (
        len(entries), len(with_id), len(without), baseline)
    return problems, summary


def self_test():
    tmp = tempfile.mkdtemp()
    main = os.path.join(tmp, 'Main.kt')
    base = os.path.join(tmp, 'baseline.txt')
    open(main, 'w').write(
        'private val cmdIds: Map<String, () -> Unit> = mapOf(\n'
        '    "file.save" to { save() },\n'
        '    "view.cycleTheme" to { cycleTheme() },\n'
        ')\n\nprivate fun reloadKeymap() {}\n'
        'private class Cmd(val name: String, val id: String? = null, val keys: String = "", val run: () -> Unit)\n'
        'val commands = listOf(\n'
        '    Cmd("File: Save", id = "file.save") { save() },\n'
        '    Cmd("View: Cycle Color Theme", id = "view.cycleTheme") { cycleTheme() },\n'
        '    Cmd("Terminal: Next", keys = "Ctrl+PgDn") { switchTerminal(1) },\n'
        ')\n')
    open(base, 'w').write('# palette entries with no command id\n1\n')
    problems, summary = measure(main, base)
    if problems:
        print('SELFTEST FAIL: a correct tree was reported wrong: %s' % problems)
        return 1
    print('selftest: correct tree passes -> ' + summary)

    cases = {}
    cases['a new id-less entry'] = (open(main).read().replace(
        '    Cmd("Terminal: Next", keys = "Ctrl+PgDn") { switchTerminal(1) },\n',
        '    Cmd("Terminal: Next", keys = "Ctrl+PgDn") { switchTerminal(1) },\n'
        '    Cmd("Terminal: Previous", keys = "Ctrl+PgUp") { switchTerminal(-1) },\n'), None)
    cases['an id cmdIds does not declare'] = (open(main).read().replace(
        'id = "file.save"', 'id = "file.saves"'), None)
    cases['a baseline nobody lowered'] = (open(main).read().replace(
        '    Cmd("Terminal: Next", keys = "Ctrl+PgDn") { switchTerminal(1) },\n', ''), None)
    cases['a baseline with no number'] = (open(main).read(), '')
    for name, (text, baseline_text) in cases.items():
        open(main, 'w').write(text)
        open(base, 'w').write('# palette entries with no command id\n' + (baseline_text if baseline_text is not None else '1\n'))
        problems, _ = measure(main, base)
        if not problems:
            print('SELFTEST FAIL: %s went green' % name)
            return 1
        print('selftest: %s -> red (%s)' % (name, problems[0][:90]))
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--main', default='app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
    ap.add_argument('--baseline', default='tools/qa/palette_ids_baseline.txt')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    problems, summary = measure(a.main, a.baseline)
    for p in problems:
        print('FAIL ' + p)
    print(summary)
    print('RESULT: ' + ('FAIL' if problems else 'PASS'))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
