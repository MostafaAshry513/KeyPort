#!/usr/bin/env python3
"""Every chord a palette entry displays must have something that receives it.

A palette label promising a chord that nothing handles is a lie the user cannot see through: they press it,
nothing happens, and no screen explains why. A comparison against Settings.DEFAULTS cannot find that, because
the keymap table is not the only receiver - a chord can be handled in dispatchKeyEvent instead.

THE MODIFIER RULE, and the failure that put it here: modifiers are read from the ENCLOSING BLOCK, not from the
line that mentions the key. dispatchKeyEvent tests modifiers once at the top and then switches on the key:

    if (alt && !ctrl && focus == Focus.EDITOR) {
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_DOWN -> { if (shift) duplicate(it) else moveLines(it, 1); return true }

The line that tests shift does not mention alt, so a checker that reads modifiers per line reports
Shift+Alt+Down as unhandled when it is handled two lines up. The first version of this check did exactly that
and produced 24 false positives on healthy code; a check that cries wolf on a clean tree gets deleted, so this
one walks the brace depth and collects the conditions of every enclosing if/when.

WHAT IT PROVES: something is wired to that key with those modifiers in scope. What it does NOT prove: that the
branch does what the label says (Ctrl+Shift+D could duplicate a line or format a file). Read the branch before
believing a label is right.

Usage: palette_chord_check.py [--commands FILE] [--settings FILE] [--src DIR] [--self-test]
"""
import argparse
import glob
import os
import re
import sys
import tempfile

KEYCODE = {'up': 'KEYCODE_DPAD_UP', 'down': 'KEYCODE_DPAD_DOWN', 'left': 'KEYCODE_DPAD_LEFT',
           'right': 'KEYCODE_DPAD_RIGHT', 'home': 'KEYCODE_MOVE_HOME', 'end': 'KEYCODE_MOVE_END',
           'enter': 'KEYCODE_ENTER', 'tab': 'KEYCODE_TAB', 'space': 'KEYCODE_SPACE',
           'escape': 'KEYCODE_ESCAPE', 'esc': 'KEYCODE_ESCAPE', 'pgup': 'KEYCODE_PAGE_UP',
           'pgdn': 'KEYCODE_PAGE_DOWN', 'plus': 'KEYCODE_PLUS', 'del': 'KEYCODE_FORWARD_DEL',
           '`': 'KEYCODE_GRAVE', '/': 'KEYCODE_SLASH', '\\': 'KEYCODE_BACKSLASH',
           '[': 'KEYCODE_LEFT_BRACKET', ']': 'KEYCODE_RIGHT_BRACKET', ',': 'KEYCODE_COMMA',
           '.': 'KEYCODE_PERIOD', '-': 'KEYCODE_MINUS', '=': 'KEYCODE_EQUALS', ';': 'KEYCODE_SEMICOLON',
           "'": 'KEYCODE_APOSTROPHE'}
for _c in 'abcdefghijklmnopqrstuvwxyz':
    KEYCODE[_c] = 'KEYCODE_' + _c.upper()
for _d in '0123456789':
    KEYCODE[_d] = 'KEYCODE_' + _d
for _i in range(1, 13):
    KEYCODE['f%d' % _i] = 'KEYCODE_F%d' % _i

# Any function that mentions a key event can be a receiver, not only the ones named like key handlers:
# TermKeys.classify(keyCode, ctrl, shift) is where the terminal's Ctrl+PgUp is handled, and a name-based
# filter misses it. Functions whose body never mentions a key event are dropped right after they are read.
KEYFN = re.compile(r'fun\s+([A-Za-z0-9_]+)\s*\(')


def handler_lines(text, fname):
    """[(file, line_no, fn, line_text, enclosing_headers)] for every line inside a key-handling function.

    enclosing_headers are the headers of the blocks still open at the START of that line (the `if (...)` or
    `when (...) {` text), found by a character scan that pushes a header on every '{' and pops on every '}'.
    That is what makes the modifier rule work: the line that tests shift does not mention alt, but the header
    two blocks up does.
    """
    out = []
    for m in KEYFN.finditer(text):
        fn = m.group(1)
        i = text.find('{', m.end())
        if i < 0:
            continue
        depth = 0
        j = i
        while j < len(text):
            if text[j] == '{':
                depth += 1
            elif text[j] == '}':
                depth -= 1
                if depth == 0:
                    break
            j += 1
        body = text[i:j]
        if not any(t in body for t in ('KeyEvent.', 'keyCode', 'isCtrlPressed', 'isAltPressed')):
            continue
        base = text.count('\n', 0, i) + 1
        stack = []
        snapshots = [list(stack)]
        for idx, ch in enumerate(body):
            if ch == '\n':
                snapshots.append(list(stack))
            elif ch == '{':
                hdr = body[body.rfind('\n', 0, idx) + 1:idx].strip()
                stack.append(hdr)
            elif ch == '}':
                if stack:
                    stack.pop()
        lines = body.split('\n')
        for n, line in enumerate(lines):
            conds = snapshots[n] if n < len(snapshots) else []
            # A branch header can carry the key while the modifier test sits in its body:
            #     KEYCODE_O -> {
            #         if (shift) folderLauncher.launch(null) else openLauncher.launch(...)
            # so the scope of a keycode line is the line plus the block it opens, when it opens one.
            extra = ''
            if '{' in line:
                depth, m2 = 0, n
                while m2 < len(lines) and m2 < n + 12:
                    depth += lines[m2].count('{') - lines[m2].count('}')
                    extra += ' ' + lines[m2]
                    if depth <= 0 and m2 > n:
                        break
                    m2 += 1
            out.append((fname, base + n, fn, line, conds, extra))
    return out


def mods_in(text):
    low = text.lower()
    found = set()
    if 'ctrl' in low:
        found.add('ctrl')
    if 'alt' in low:
        found.add('alt')
    if 'shift' in low:
        found.add('shift')
    return found


def chord_parts(chord):
    raw = chord.replace('\\\\', '\\')
    parts = [p.strip().lower() for p in raw.replace('+', ' ').split()]
    return (parts[:-1], parts[-1]) if parts else ([], '')


def check(commands_file, settings_file, src_dir):
    ma = open(commands_file).read()
    st = open(settings_file).read()
    blk = st[st.index('val DEFAULTS'):]
    blk = blk[:blk.index(').map {')]
    defaults = {k.lower(): v for k, v in re.findall(r'"([^"]+)"\s+to\s+"([^"]+)"', blk)}

    handlers = []
    for f in sorted(glob.glob(os.path.join(src_dir, '*.kt'))):
        handlers.extend(handler_lines(open(f, errors='ignore').read(), os.path.basename(f)))

    cmds = re.findall(r'Cmd\("([^"]*)",\s*"([^"]*)"\)', ma)
    total = table = wired = 0
    unhandled = []
    for label, chord in cmds:
        if not chord:
            continue
        total += 1
        if chord.lower() in defaults:
            table += 1
            continue
        mods, key = chord_parts(chord)
        kc = KEYCODE.get(key)
        hit = None
        if kc:
            for fname, lineno, fn, line, conds, extra in handlers:
                if kc not in line:
                    continue
                # the modifier rule: the line, the block it opens, and every enclosing condition
                scope = mods_in(line) | mods_in(extra) | mods_in(' '.join(conds))
                if set(mods) <= scope:
                    hit = '%s:%d %s' % (fname, lineno, fn)
                    break
        if hit:
            wired += 1
        else:
            unhandled.append((label, chord, kc or 'no keycode for %r' % key))
    return total, table, wired, unhandled


def self_test():
    global check
    if os.environ.get('SABOTAGE') == '1':
        print('SABOTAGE=1: the check is replaced by one that finds nothing')
        check = lambda *a, **k: (0, 0, 0, [])
    d = tempfile.mkdtemp(prefix='chord-check-')
    settings = os.path.join(d, 'Settings.kt')
    open(settings, 'w').write('val DEFAULTS: List<Binding> = listOf(\n'
                              '  "ctrl+s" to "file.save"\n'
                              ').map { (k, c) -> Binding(KeySeq.parse(k)!!, c) }\n')
    src = os.path.join(d, 'src')
    os.makedirs(src)
    # the shape that broke the first version: modifiers in the enclosing if, shift in the branch
    open(os.path.join(src, 'MainActivity.kt'), 'w').write('''
private val commands: List<Cmd> by lazy { listOf(
    Cmd("File: Save", "Ctrl+S") { save() },
    Cmd("Edit: Duplicate Line", "Shift+Alt+Down") { dup() },
    Cmd("Edit: Copy Line Up", "Shift+Alt+Up") { dupUp() },
    Cmd("Edit: Nowhere", "Ctrl+Shift+Q") { nothing() },
) }
override fun dispatchKeyEvent(event: KeyEvent): Boolean {
    if (alt && !ctrl && focus == Focus.EDITOR) {
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_DOWN -> { if (shift) editOp { duplicate(it) }; return true }
            KeyEvent.KEYCODE_DPAD_UP -> { if (shift) editOp { duplicateUp(it) }; return true }
        }
    }
    return super.dispatchKeyEvent(event)
}
''')
    commands = os.path.join(src, 'MainActivity.kt')
    total, table, wired, unhandled = check(commands, settings, src)
    cases = [
        ('counts every displayed chord', 4, total),
        ('finds the one the keymap table binds', 1, table),
        ('finds the two handled in the enclosing alt block', 2, wired),
        ('names the chord nothing receives', [('Edit: Nowhere', 'Ctrl+Shift+Q', 'KEYCODE_Q')], unhandled),
    ]
    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('palette_chord_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--commands', default='app/src/main/kotlin/app/keyport/ide/MainActivity.kt')
    ap.add_argument('--settings', default='app/src/main/kotlin/app/keyport/ide/Settings.kt')
    ap.add_argument('--src', default='app/src/main/kotlin/app/keyport/ide')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    total, table, wired, unhandled = check(a.commands, a.settings, a.src)
    print('chords displayed by palette entries: %d' % total)
    print('  received by the keymap table (Settings.DEFAULTS): %d' % table)
    print('  received by a key handler (dispatchKeyEvent and friends): %d' % wired)
    print('  with no receiver at all: %d' % len(unhandled))
    print('note: a receiver is not a guarantee. This proves something is wired to the chord, not that the')
    print('      branch does what the label says: a chord can be received and do something else entirely.')
    for label, chord, why in unhandled:
        print('   %-50s %-16s %s' % (label, chord, why))
    return 1 if unhandled else 0


if __name__ == '__main__':
    sys.exit(main())
