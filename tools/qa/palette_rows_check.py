#!/usr/bin/env python3
"""Every chord in the keymap table is shown by a palette row, and the row says which command it runs.

The table and the palette are two lists that have to meet: the table says which chord runs which command id, and a
palette row says which command it stands for. Nothing used to join them. A chord could sit in the table with no row
anywhere a user could find it - the shipped defaults were discoverable only by pressing them - and a row could name
a command the table never bound, which is what the palette's own chord string used to do before the row began
reading the table.

AT LEAST ONE ROW, NOT EXACTLY ONE. A command may have more than one way in, and `terminal.new` does: "Terminal: New
Terminal" and "Terminal: Local shell (new tab)" both run `newTerminal()`, so both rows carry `id = "terminal.new"`.
The id names the command, not the row. A rule of "exactly one" would have reddened on that pair and pushed someone
to invent a second id for a second label, which would have hidden the fact that the two rows are one command.

WHAT IT PROVES: every command the table binds is reachable from the palette by name. What it does NOT prove: that
the row's lambda is the command the id names - a row can carry an id and run something else. That is
gen_palette_reach's body match, and it is a different question.

Usage: palette_rows_check.py [--settings FILE] [--main FILE] [--self-test]
"""
import argparse
import re
import sys
import tempfile

ROW = re.compile(r'Cmd\("[^"]*",\s*id\s*=\s*"([^"]*)"\)')


def check(settings_path, main_path):
    settings = open(settings_path, encoding='utf-8').read()
    m = re.search(r'val DEFAULTS: List<Binding> = listOf\((.*?)\)\.map', settings, re.S)
    if not m:
        raise SystemExit('the DEFAULTS block was not found in ' + settings_path)
    # Every binding, single-chord and multi-chord alike: view.cycleTheme is bound to ctrl+k ctrl+t and appears in no
    # generated single-chord table, so a check that read that table would quietly skip the sequences.
    bound = {cmd for _, cmd in re.findall(r'"([^"]+)"\s*to\s+"([^"]+)"', m.group(1))}
    if len(bound) < 20:
        raise SystemExit('DEFAULTS parsed to %d commands, too few to be the shipped table: refusing to pass on it'
                         % len(bound))
    main = open(main_path, encoding='utf-8').read()
    rows = set(ROW.findall(main))
    problems = []
    missing = sorted(bound - rows)
    for cmd in missing:
        problems.append('%s has a default chord and no palette row carrying its id' % cmd)
    # THE REVERSE DIRECTION IS NOT A DEFECT, and it is worth saying why: eighteen commands carry a palette row and
    # no chord, on purpose. They are the palette-only and no-key decisions in docs/KEYMAP-DECISIONS.md - a sort, a
    # settings page, the three pdb commands - and a row is exactly what they should have. Only the direction the
    # claim names is checked.
    return problems, '%d bound commands, %d palette rows with an id, %d commands with no row' % (
        len(bound), len(rows), len(missing))


def self_test():
    tmp = tempfile.mkdtemp()
    settings = tmp + '/Settings.kt'
    main = tmp + '/MainActivity.kt'
    open(settings, 'w').write(
        'val DEFAULTS: List<Binding> = listOf(\n'
        + ''.join('    "ctrl+%d" to "cmd.one%d",\n' % (i, i) for i in range(25))
        + '    "ctrl+k ctrl+t" to "view.cycleTheme",\n'
        + ').map { it }\n')
    full = ''.join('        Cmd("Row %d", id = "cmd.one%d") { run() },\n' % (i, i) for i in range(25)) \
        + '        Cmd("View: Cycle Color Theme", id = "view.cycleTheme") { cycleTheme() },\n'
    open(main, 'w').write(full)
    problems, summary = check(settings, main)
    if problems:
        print('SELFTEST FAIL: a complete tree was reported wrong: %s' % problems)
        return 1
    print('selftest: a complete tree passes -> ' + summary)

    # EACH CASE NAMES ITS OWN FIXTURE AND ITS OWN MESSAGE.
    #
    # These cases used to share one branch keyed on the case's own name - `if name == 'a table that parsed to nothing'` -
    # and every case then asserted only that SOMETHING went red. So the branch could be inverted and all three still
    # passed: the wrong fixture produced a different problem, and `if not problems` never came true. That is a test
    # asserting a fixture it built rather than the result it produced. A case now says which file is broken and which
    # message it must get back, so the branch that picks the fixture cannot be flipped without the message changing.
    settings_table = ('val DEFAULTS: List<Binding> = listOf(\n'
                      + ''.join('    "ctrl+%d" to "cmd.one%d",\n' % (i, i) for i in range(25))
                      + '    "ctrl+k ctrl+t" to "view.cycleTheme",\n'
                      + ').map { it }\n')
    cases = [
        ('a bound command with no row',
         (settings_table, full.replace('        Cmd("Row 7", id = "cmd.one7") { run() },\n', '')),
         'cmd.one7 has a default chord and no palette row carrying its id'),
        ('a multi-chord command with no row',
         (settings_table,
          full.replace('        Cmd("View: Cycle Color Theme", id = "view.cycleTheme") { cycleTheme() },\n', '')),
         'view.cycleTheme has a default chord and no palette row carrying its id'),
        ('a table that parsed to nothing',
         ('val DEFAULTS: List<Binding> = listOf(\n).map { it }\n', full),
         'DEFAULTS parsed to 0 commands, too few to be the shipped table: refusing to pass on it'),
    ]
    for name, (settings_text, main_text), want in cases:
        open(settings, 'w').write(settings_text)
        open(main, 'w').write(main_text)
        try:
            problems, _ = check(settings, main)
        except SystemExit as e:
            problems = [str(e)]
        if want not in problems:
            print('SELFTEST FAIL: %s -> %s' % (name, problems))
            return 1
        print('selftest: %s -> red (%s)' % (name, problems[0][:90]))
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--settings', default='app/src/main/kotlin/app/keyport/ide/Settings.kt')
    ap.add_argument('--main', default='app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    problems, summary = check(a.settings, a.main)
    for p in problems:
        print('FAIL ' + p)
    print(summary)
    print('RESULT: ' + ('FAIL' if problems else 'PASS'))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
