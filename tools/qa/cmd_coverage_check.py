#!/usr/bin/env python3
"""Every command in the app's own command table, against the rows that name it.

WHY THIS EXISTS
    palcmd_check asks ROW -> COMMAND: a row that types a palette query must land on a command that exists. Nothing asked
    the other direction - COMMAND -> ROW - and on 2026-12-28 sixteen commands landed in one commit with no row anywhere
    under tools/qa naming any of them. A feature lane shipped, the QA lane did not measure, and both lanes did their jobs:
    nothing had been asked to notice.

WHAT IT COUNTS, AND WHAT IT CANNOT SEE
    It reads `Cmd("...")` out of MainActivity.kt and every tools/qa/*.sh, and counts a command as covered when a row
    carries its name. It does not judge whether the row is good, reachable, or ever ran.

    A COMMAND REACHED BY A CHORD IS COUNTED BY ITS CHORD, NOT BY ITS NAME, and this reader does not follow the keymap: a
    row that sends Ctrl+Shift+F exercises "Search: Find in Files" without typing its name. Those commands are named in the
    baseline with that reason, and the ceiling only falls - either the row types the name, or the reader learns the keymap.
    Stating the limit is the point: an instrument that silently missed a population would report a smaller number and look
    better for it.

    The count prints at zero as well. A line that appears only when it is non-zero makes its own absence the signal.
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
APP = os.path.join(REPO, 'app', 'src', 'main', 'kotlin', 'app', 'keyport', 'ide', 'MainActivity.kt')
CMD = re.compile(r'Cmd\("([^"]+)"')


def commands(root=REPO):
    path = APP if root == REPO else os.path.join(root, 'app', 'src', 'main', 'kotlin', 'app', 'keyport', 'ide', 'MainActivity.kt')
    if not os.path.exists(path):
        return set()
    return set(CMD.findall(open(path, encoding='utf-8', errors='replace').read()))


def row_text(root=REPO):
    qa = os.path.join(root, 'tools', 'qa')
    out = []
    for p in glob.glob(os.path.join(qa, '*.sh')):
        out.append(open(p, encoding='utf-8', errors='replace').read())
    return '\n'.join(out)


def main(argv):
    base = None
    if '--baseline' in argv:
        base = argv[argv.index('--baseline') + 1]
    names = commands()
    text = row_text()
    covered = {n for n in names if n in text}
    missing = sorted(names - covered)
    # THE LIMIT TRAVELS WITH THE NUMBER, ON THE SAME LINE. 106 with its bound written beside it is a different claim from
    # 106 alone: the first says which population this reader can see, the second reads as "106 unmeasured features" - the
    # same mistake as reading a zero from a failed read, one step out. A ceiling only stops the number from growing; it does
    # not stop a reader from misreading it, and this line is the only place every reader of a red will look.
    print('command coverage: %d command(s) in MainActivity.kt, %d named by a row, %d with no row '
          '(the reader does not walk the keymap: a command a row exercises by chord counts as unnamed)'
          % (len(names), len(covered), len(missing)))
    for m in missing:
        print('  NO ROW  %-46s no tools/qa script carries this command name' % m)
    if not base:
        return 0
    ceiling = None
    for line in open(base, encoding='utf-8'):
        if line.startswith('norow='):
            ceiling = int(line.split('=', 1)[1].split()[0])
    if ceiling is None:
        print('  the baseline needs norow=')
        return 2
    if len(missing) > ceiling:
        print('  RED %d > %d - a command was added and no row names it; the ceiling may only fall'
              % (len(missing), ceiling))
        return 1
    if len(missing) < ceiling:
        print('  baseline can drop to %d' % len(missing))
    return 0


def self_test():
    """A tree with three commands and rows that name one of them."""
    import shutil
    import tempfile
    root = tempfile.mkdtemp()
    failed = 0
    try:
        ide = os.path.join(root, 'app', 'src', 'main', 'kotlin', 'app', 'keyport', 'ide')
        qa = os.path.join(root, 'tools', 'qa')
        os.makedirs(ide)
        os.makedirs(qa)
        open(os.path.join(ide, 'MainActivity.kt'), 'w').write(
            'val c = listOf(\n'
            '    Cmd("Go: One") { one() },\n'
            '    Cmd("Go: Two") { two() },\n'
            '    Cmd("Edit: Three") { three() },\n'
            ')\n')
        open(os.path.join(qa, 'rows_one.sh'), 'w').write('palcmd "Go: One"\n')
        names = commands(root)
        text = row_text(root)
        covered = {n for n in names if n in text}
        missing = sorted(names - covered)
        cases = [
            ('every command in the table is in the population', len(names), 3),
            ('the row that types one command covers it', sorted(covered), ['Go: One']),
            ('the two nobody names are named as missing', missing, ['Edit: Three', 'Go: Two']),
        ]
        for label, got, want in cases:
            ok = got == want
            print('%-58s %s' % (label, 'ok' if ok else 'FAIL (got %r want %r)' % (got, want)))
            failed += 0 if ok else 1
    finally:
        shutil.rmtree(root, ignore_errors=True)
    print('command coverage self-test: %d failed' % failed)
    return 0 if failed == 0 else 2


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    sys.exit(main(sys.argv[1:]))
