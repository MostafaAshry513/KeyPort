#!/usr/bin/env python3
"""Every arm of dispatchKeyEvent, and the chord it answers: keycode plus the guards that reach it.

WHY THIS EXISTS. Three things in this tree needed the same missing fact and none of them could get it: the doc-mirror
check (a chord the app implements that KEYMAP.md has no row for) cannot be written over the binding table alone,
because a chord that exists only as an arm is not in that table; witness.py's STOLEN rule cannot tell a router chord
consuming an editor chord, because it compares ids; and arms.py walks the arms without knowing which modifiers reach
them. Three parsers were written for it in one night and gave three answers - 79, 80 and 60 chords - because each one
approximated the guards instead of resolving them.

WHAT IT DOES. For every arm it prints the chord as the app would see it: the keycode, plus ctrl/shift/alt from the
conjunction of the enclosing guards and from the arm line itself. A guard is resolved, not inherited: `if (ctrl &&
!alt)` sets ctrl and clears alt for everything inside it, `if (alt && !ctrl)` does the reverse, and a guard that
mentions no modifier leaves them as they were. The guards are printed next to the chord, so a reader can see what was
resolved and disagree with it.

WHAT IT CANNOT DO. A guard whose modifier depends on something not written in the guard (a variable set in another
branch, a helper call) is reported as UNRESOLVED rather than guessed, and the count is printed. Arms inside a lambda
handed to another function are not walked. It reads dispatchKeyEvent only: panelKey, treeKey, barKey, copyKey and the
diff and viewer handlers answer keys too and are out of scope.

USAGE
  python3 tools/qa/audit/armchords.py [ROOT]        a table, always exit 0
  python3 tools/qa/audit/armchords.py --chords      one chord per line, for a check to compare against the doc
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('-') else os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
def walk(root):
    """The arms of dispatchKeyEvent and their chords: ({chord: line}, rows). Importable, so a check that needs
    the implemented chord set reads it from here instead of parsing the function a fourth time."""
    global ROOT, PATH, code
    ROOT = root
    PATH = os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide/MainActivity.kt')

    KEY = {}
    for i in range(26):
        KEY['KEYCODE_' + chr(65 + i)] = chr(97 + i)
    for i in range(10):
        KEY['KEYCODE_' + str(i)] = str(i)
    for i in range(1, 13):
        KEY['KEYCODE_F%d' % i] = 'f%d' % i
    KEY.update({
        'KEYCODE_ENTER': 'enter', 'KEYCODE_NUMPAD_ENTER': 'enter', 'KEYCODE_TAB': 'tab',
        'KEYCODE_ESCAPE': 'escape', 'KEYCODE_SPACE': 'space', 'KEYCODE_PAGE_UP': 'pageup',
        'KEYCODE_PAGE_DOWN': 'pagedown', 'KEYCODE_MOVE_HOME': 'home', 'KEYCODE_MOVE_END': 'end',
        'KEYCODE_DPAD_UP': 'up', 'KEYCODE_DPAD_DOWN': 'down', 'KEYCODE_DPAD_LEFT': 'left',
        'KEYCODE_DPAD_RIGHT': 'right', 'KEYCODE_DEL': 'backspace', 'KEYCODE_FORWARD_DEL': 'delete',
        'KEYCODE_LEFT_BRACKET': '[', 'KEYCODE_RIGHT_BRACKET': ']', 'KEYCODE_BACKSLASH': '\\',
        'KEYCODE_GRAVE': '`', 'KEYCODE_COMMA': ',', 'KEYCODE_PERIOD': '.', 'KEYCODE_SLASH': '/',
        'KEYCODE_EQUALS': '=', 'KEYCODE_MINUS': '-', 'KEYCODE_SEMICOLON': ';', 'KEYCODE_APOSTROPHE': "'",
    })
    BARE = {'KEYCODE_SHIFT_LEFT', 'KEYCODE_SHIFT_RIGHT', 'KEYCODE_CTRL_LEFT', 'KEYCODE_CTRL_RIGHT',
            'KEYCODE_ALT_LEFT', 'KEYCODE_ALT_RIGHT'}


    def strip(src):
        """Remove string literals and line comments so braces and guards can be counted."""
        out = []
        for line in src.split('\n'):
            buf = []
            i, n, instr = 0, len(line), False
            while i < n:
                c = line[i]
                if instr:
                    if c == '\\':
                        i += 2
                        continue
                    if c == '"':
                        instr = False
                    i += 1
                    continue
                if c == '"':
                    instr = True
                    i += 1
                    continue
                if c == '/' and i + 1 < n and line[i + 1] == '/':
                    break
                buf.append(c)
                i += 1
            out.append(''.join(buf))
        return out


    def guard_mods(cond):
        """ctrl/shift/alt as a guard sets them, or None for a modifier the guard does not mention.

        Both spellings appear in this file - the local booleans (ctrl, shift, alt) and the raw event calls
        (event.isCtrlPressed and friends) - and so do both polarities: `!event.isShiftPressed` must read as shift OFF, which
        a plain word search reads as shift ON and which made Ctrl+T come out as Ctrl+Shift+Alt+T.
        """
        low = cond.lower()
        mods = {}
        for m in ('ctrl', 'shift', 'alt'):
            off = re.search(r'!\s*(?:event\.)?(?:is)?%s(?:pressed)?\b' % m, low)
            on = re.search(r'\b(?:is)?%s(?:pressed)?\b' % m, low)
            if off:
                mods[m] = False
            elif on:
                mods[m] = True
        return mods


    code = strip(open(PATH, encoding='utf-8').read())
    start = next((i for i, l in enumerate(code) if 'override fun dispatchKeyEvent' in l), None)
    if start is None:
        sys.exit('armchords: dispatchKeyEvent not found - the parser is out of date')
    depth, end, opened = 0, len(code), False
    for i in range(start, len(code)):
        depth += code[i].count('{') - code[i].count('}')
        if '{' in code[i]:
            opened = True
        if opened and depth <= 0:
            end = i
            break

    rows, depth, stack = [], 0, []
    for i in range(start, end + 1):
        while stack and stack[-1][0] > depth:
            stack.pop()
        line = code[i]
        s = line.strip()
        # A GUARD IS A LINE THAT IS AN if OR A when, not one that merely contains the word: an arm whose body calls
        # keyRan(if (shift) ...) was being pushed as its own guard and made every such arm look shift-only.
        if (s.startswith('if (') or s.startswith('when (') or s.startswith('when(')) and '{' in s:
            stack.append((depth + 1, s))
        if 'KEYCODE_' in s and ('->' in s or 'if (' in s):
            mods, unresolved = {}, False
            for _, cond in stack:
                g = guard_mods(cond)
                for m, v in g.items():
                    if m in mods and mods[m] != v:
                        unresolved = True
                    mods[m] = v
            # THE ARM'S OWN MODIFIERS COME FROM ITS CONDITION, NOT FROM ITS BODY. An arm whose body says
            # `keyRan(if (shift) "a" else "b")` is answering two chords, not guarded by shift - reading the whole line
            # made every such arm look shift-only and hid its plain form.
            cond = s.split('->')[0] if '->' in s else s
            own = guard_mods(cond)
            mods.update(own)
            ctrl, shift, alt = mods.get('ctrl', False), mods.get('shift', False), mods.get('alt', False)
            for a in re.findall(r'KeyEvent\.(KEYCODE_[A-Z0-9_]+)', s):
                if a in BARE:
                    continue
                name = KEY.get(a)
                if not name:
                    continue
                chord = '+'.join([m for m, f in (('ctrl', ctrl), ('shift', shift), ('alt', alt)) if f] + [name])
                rows.append((i + 1, chord, ' | '.join(c for _, c in stack)[:70], unresolved))
                # A BRANCH INSIDE THE ARM ANSWERS A SECOND CHORD. `-> { if (shift) closeTerminal() else closeActive() }` is
                # Ctrl+Shift+W and Ctrl+W from one arm, and only the body says so. Emit the shifted form too, marked, so the
                # table shows both chords and a reader can see which arm produced them.
                body = s.split('->', 1)[1] if '->' in s else ''
                if re.search(r'\bshift\b|isShiftPressed', body) and not shift:
                    name = chord.split('+')[-1]
                    shifted = [m for m, f in (('ctrl', ctrl), ('shift', True), ('alt', alt)) if f]
                    rows.append((i + 1, '+'.join(shifted + [name]), ' | '.join(c for _, c in stack)[:70], unresolved))
        depth += line.count('{') - line.count('}')

    seen, table = {}, []
    for ln, chord, guards, unresolved in rows:
        if chord in seen:
            table.append((ln, chord, guards, unresolved, 'dup of :%d' % seen[chord]))
        else:
            seen[chord] = ln
            table.append((ln, chord, guards, unresolved, ''))
    return seen, rows

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
PATH = os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide/MainActivity.kt')


def main():
    seen, rows = walk(ROOT)
    if '--chords' in sys.argv:
        print('\n'.join(sorted(seen)))
        return
    print('arms with a chord: %d | distinct chords: %d | unresolved guards: %d'
          % (len(rows), len(seen), sum(1 for r in rows if r[3])))
    first, built = {}, []
    for ln, chord, guards, unresolved in rows:
        note = '' if chord not in first else 'dup of :%d' % first[chord]
        first.setdefault(chord, ln)
        built.append((ln, chord, guards, unresolved, note))
    for ln, chord, guards, unresolved, note in built:
        print('  :%-5d %-18s %-6s %s' % (ln, chord, 'UNRES' if unresolved else '', (note + ' ' + guards).strip()))


if __name__ == '__main__':
    main()
