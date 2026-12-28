#!/usr/bin/env python3
"""The chord table and the handlers that answer its chords have to agree about the chord.

Two ways they stop agreeing, and both of them shipped on 2026-12-25:

  DUPLICATE  the table assigns one chord to two commands. One of them can never run, and the palette shows both
             with the same keys, so a reader cannot tell which. Ctrl+Shift+M is assigned to "Terminal: Copy mode"
             and to "View: Problems".

  BLIND      a command advertises a chord that carries Shift, and the branch that claims that key never tests
             Shift. The branch therefore answers the plain chord and the shifted one alike, so the advertised
             command never runs. Ctrl+Shift+W is advertised as "Terminal: Close Terminal", and the KEYCODE_W
             branch in the activity's ctrl dispatch closes the active tab without asking whether Shift was down.

The scope is the app's own key dispatcher, MainActivity.dispatchKeyEvent, because that is where the table's chords
are answered. A terminal's key map, a diff viewer's keys and a completion window's keys are separate surfaces with
separate tables: a KEYCODE_W branch in TerminalPane is not a claim on the app-level table, and judging it as one is
how a reader produces ninety-seven findings nobody can act on.

A branch that tests Shift is not blind, and neither is one that names the modifier in a negation: the Alt+Shift+F
menu-bar guard reads `event.isAltPressed && !event.isShiftPressed`, which is a test, and it is what keeps the menu
bar from eating Format Document.

This is a static reader. It compiles nothing, it runs nothing, and it cannot see a chord that reaches the shell
through the IME - it reads the Kotlin source for the two shapes above.
"""
import os
import re
import sys

IDE = os.path.join('app', 'src', 'main', 'kotlin', 'app', 'keyport', 'ide')
DISPATCHER = 'MainActivity.kt'

# A token in a chord string to the KeyEvent constant the handler branches name.
KEYCODES = {
    '`': 'KEYCODE_GRAVE', ',': 'KEYCODE_COMMA', '\\': 'KEYCODE_BACKSLASH',
    '.': 'KEYCODE_PERIOD', '/': 'KEYCODE_SLASH', ';': 'KEYCODE_SEMICOLON',
    '[': 'KEYCODE_LEFT_BRACKET', ']': 'KEYCODE_RIGHT_BRACKET',
    '-': 'KEYCODE_MINUS', '=': 'KEYCODE_EQUALS', "'": 'KEYCODE_APOSTROPHE',
    'Tab': 'KEYCODE_TAB', 'PgUp': 'KEYCODE_PAGE_UP', 'PgDn': 'KEYCODE_PAGE_DOWN',
    'Up': 'KEYCODE_DPAD_UP', 'Down': 'KEYCODE_DPAD_DOWN', 'Left': 'KEYCODE_DPAD_LEFT',
    'Right': 'KEYCODE_DPAD_RIGHT', 'Space': 'KEYCODE_SPACE', 'Enter': 'KEYCODE_ENTER',
    'Esc': 'KEYCODE_ESCAPE', 'Home': 'KEYCODE_MOVE_HOME', 'End': 'KEYCODE_MOVE_END',
    'Del': 'KEYCODE_FORWARD_DEL', 'Backspace': 'KEYCODE_DEL',
}
for _c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
    KEYCODES[_c] = 'KEYCODE_' + _c
for _d in '0123456789':
    KEYCODES[_d] = 'KEYCODE_' + _d
for _n in range(1, 13):
    KEYCODES['F%d' % _n] = 'KEYCODE_F%d' % _n

MODS = {'Ctrl': 'ctrl', 'Shift': 'shift', 'Alt': 'alt', 'Meta': 'meta'}

# A chord that is a range, a two-stroke sequence or a choice is not one chord and cannot be checked here.
NOT_ONE_CHORD = (' ', '/', '..')

TABLE_ENTRY = re.compile(r'Cmd\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\)')
CLAIM = re.compile(r'KEYCODE_[A-Z0-9_]+')
FUN_HEAD = re.compile(r'override fun dispatchKeyEvent\s*\(')
GUARD_HEAD = re.compile(r'^\s*(if|when|while)\s*\(')


def split_chord(keys):
    """('Ctrl+Shift+W') -> (['ctrl', 'shift'], 'KEYCODE_W'), or None when the entry is not one chord."""
    if not keys.strip():
        return None
    if any(tok in keys for tok in NOT_ONE_CHORD):
        return None
    parts = keys.split('+')
    if len(parts) < 2:
        return None
    mods, key = [], parts[-1].strip()
    for p in parts[:-1]:
        m = MODS.get(p.strip())
        if m is None:
            return None
        mods.append(m)
    kc = KEYCODES.get(key)
    if kc is None:
        return None
    return mods, kc


def table_entries(text):
    """Every advertised chord in the table, as name/keys/mods/keycode/line."""
    out = []
    for i, line in enumerate(text.splitlines(), 1):
        for m in TABLE_ENTRY.finditer(line):
            name, keys = m.group(1), m.group(2)
            parsed = split_chord(keys)
            if parsed is None:
                continue
            mods, kc = parsed
            out.append({'name': name, 'keys': keys, 'mods': mods, 'keycode': kc, 'line': i})
    return out


def dispatcher_lines(lines):
    """The lines of MainActivity.dispatchKeyEvent, and the number of its first line."""
    for i, line in enumerate(lines):
        if FUN_HEAD.search(line):
            out, depth = [], 0
            for j in range(i, len(lines)):
                out.append(lines[j])
                depth += lines[j].count('{') - lines[j].count('}')
                if j > i and depth <= 0:
                    break
            return out, i + 1
    return [], 0


def claims_in(lines, first_line):
    """Branches in the dispatcher that claim a keycode, with the guard that encloses them.

    A claim is a line that names a KEYCODE and either starts a when-branch (`->`) or compares it (`keyCode ==`).
    Its modifier tests come from two places: the if/when conditions enclosing it, and the branch body itself. That
    distinction is the whole point - the KEYCODE_W branch tests nothing, and the guard above it tests
    `ctrl && !alt`, so the branch answers Ctrl+W and Ctrl+Shift+W alike.
    """
    out, stack, depth = [], [], 0
    for i, line in enumerate(lines):
        code = line.strip()
        opened = line.count('{') - line.count('}')
        if GUARD_HEAD.match(line) and '{' in line:
            stack.append((depth + 1, code))
        commented = code.startswith('//') or code.startswith('*') or code.startswith('/*')
        if not commented and CLAIM.search(code) and ('->' in code or 'keyCode ==' in code or 'keyCode !=' in code):
            indent = len(line) - len(line.lstrip())
            body = [line]
            # THE BRANCH'S OWN BLOCK, NOT A FIXED NUMBER OF LINES AFTER IT. A branch that explains itself in comments
            # between its guard and its test is still the same branch, and a window counted in lines reads it as blind
            # - the Ctrl+Shift+backtick fix writes exactly that shape, and the first version of this reader called it
            # blind after the fix was in. So a branch that opens a block is read to the end of that block.
            depth_left = line.count('{') - line.count('}')
            if depth_left > 0:
                for nxt in lines[i + 1:i + 41]:
                    body.append(nxt)
                    depth_left += nxt.count('{') - nxt.count('}')
                    if depth_left <= 0:
                        break
            else:
                for nxt in lines[i + 1:i + 7]:
                    if not nxt.strip():
                        continue
                    deeper = (len(nxt) - len(nxt.lstrip())) > indent
                    if not deeper and not line.rstrip().endswith(('{', '(', '&&', '||', ',')):
                        break
                    body.append(nxt)
            out.append({'line': first_line + i,
                        'guard': ' '.join(c for _, c in stack),
                        'body': ' '.join(b.strip() for b in body if not is_comment(b)),
                        'keycodes': set(CLAIM.findall(code))})
        depth += opened
        while stack and depth < stack[-1][0]:
            stack.pop()
    return out


def is_comment(line):
    """True for a line that is a comment and nothing else.

    A COMMENT THAT NAMES A MODIFIER MUST NOT ANSWER FOR THE BRANCH. The window is raw .kt text joined into one string, and
    ten comment lines in this tree match `\\bctrl\\b|isCtrlPressed` - a doc line showing `KeyInput("p", ctrl = true)` is
    enough. A branch whose window contains one of those passes `_tests` for testing ctrl without testing it, which is the
    witness-reads-a-comment defect with a different token.

    WHOLE LINES ONLY, and that is deliberate: the window is one joined string, so a `//` inside it would swallow the rest
    of the branch - including a test that sits below an explanation, which is the shape this reader exists to read
    correctly (Ctrl+Shift+backtick). Dropping the comment lines leaves every code line, and the search itself unchanged.
    """
    c = line.strip()
    return c.startswith('//') or c.startswith('*') or c.startswith('/*') or c.startswith('*/')


def _tests(window, mod):
    if mod == 'ctrl':
        return bool(re.search(r'\bctrl\b|isCtrlPressed', window))
    if mod == 'shift':
        return bool(re.search(r'\bshift\b|isShiftPressed', window))
    if mod == 'alt':
        return bool(re.search(r'\balt\b|isAltPressed', window))
    return bool(re.search(r'\bmeta\b|isMetaPressed', window))


def _positive(window, mod):
    """True when the window requires the modifier, rather than naming it in a negation like `!alt`."""
    if mod == 'ctrl':
        return bool(re.search(r'(?<!!)\bctrl\b|(?<!!)isCtrlPressed', window))
    if mod == 'alt':
        return bool(re.search(r'(?<!!)\balt\b|(?<!!)isAltPressed', window))
    if mod == 'shift':
        return bool(re.search(r'(?<!!)\bshift\b|(?<!!)isShiftPressed', window))
    return bool(re.search(r'\bmeta\b|isMetaPressed', window))


def chord_problems(sources):
    """Every disagreement between the advertised chords and the branches that claim them.

    sources: {path: text}. Returns a list of (kind, path, line, message). Empty means they agree.
    """
    problems, entries = [], []
    for path, text in sources.items():
        for e in table_entries(text):
            entries.append(dict(e, path=path))

    # DUPLICATE: one chord, two commands.
    seen = {}
    for e in entries:
        seen.setdefault(e['keys'], []).append(e)
    for keys, group in sorted(seen.items()):
        if len(group) > 1:
            names = ', '.join('"%s" at line %d' % (g['name'], g['line']) for g in group)
            problems.append(('DUPLICATE', group[0]['path'], group[0]['line'],
                             'chord %s is assigned to %d commands: %s' % (keys, len(group), names)))

    # BLIND: an advertised chord whose claiming branch does not test one of its modifiers.
    dpath = None
    for path in sources:
        if path.endswith(DISPATCHER):
            dpath = path
    claims = []
    if dpath:
        region, first = dispatcher_lines(sources[dpath].splitlines())
        if region:
            claims = claims_in(region, first)
    for e in entries:
        mods = [m for m in e['mods'] if m != 'meta']
        for c in claims:
            if e['keycode'] not in c['keycodes']:
                continue
            text = c['guard'] + ' ' + c['body']
            # WHICH CHORD A BRANCH IS ABOUT. A branch is a claim on this chord only if it requires the modifiers the
            # chord carries and does not require one the chord lacks. That is what separates the app-level answer from
            # a surface's own local key: the preview viewer's KEYCODE_PAGE_DOWN scrolls the preview and never asks for
            # Ctrl, so it is not a claim on "Terminal: Next".
            if 'alt' not in mods and _positive(text, 'alt'):
                continue
            if any(m in mods and not _positive(text, m) for m in ('ctrl', 'alt')):
                continue
            # A BRANCH THAT ASKS FOR MORE THAN THE CHORD IS NOT A CLAIM ON IT. The two lines above reject a branch
            # that fails to require a modifier the chord carries; neither rejected a branch that requires a modifier
            # the chord does NOT carry, and that is the false positive this rule shipped with. Ctrl+Alt+T
            # (cycleTheme) was reported as a claim on the advertised Shift+Alt+T, and it can never answer that chord
            # because it demands Ctrl. Measured before the fix by adding `&& !shift` to that branch - no change to
            # the chord it answers - and watching the finding disappear: the verdict was on a token in the text, not
            # on whether the branch could ever see the chord. A check that cries wolf on a clean tree is the check
            # people learn to ignore, which costs more than the finding it was written for.
            if any(m not in mods and _positive(text, m) for m in ('ctrl', 'alt', 'shift')):
                continue
            missing = [m for m in mods if not _tests(text, m)]
            if not missing:
                continue
            problems.append(('BLIND', dpath, c['line'],
                             'chord %s is advertised by "%s" (line %d), but this branch claims %s and does not test '
                             '%s, so it answers the chord without it as well' %
                             (e['keys'], e['name'], e['line'], e['keycode'], '/'.join(missing))))
    deduped, seen_sites = [], set()
    for p in problems:
        key = (p[0], p[1], p[2], p[3])
        if key in seen_sites:
            continue
        seen_sites.add(key)
        deduped.append(p)
    return deduped


def load_sources(root='.'):
    base = os.path.join(root, IDE)
    if not os.path.isdir(base):
        raise SystemExit('chord_check: no source tree at %s' % base)
    out = {}
    for name in sorted(os.listdir(base)):
        if name.endswith('.kt'):
            p = os.path.join(base, name)
            with open(p, encoding='utf-8') as fh:
                out[p] = fh.read()
    return out


SELFTEST_TABLE = '''        Cmd("Terminal: Copy mode", "Ctrl+Shift+M") { term?.let { it.startCopyMode() } },
        Cmd("View: Problems", "Ctrl+Shift+M") { openPalette(PalMode.PROBLEMS) },
        Cmd("Terminal: Close Terminal", "Ctrl+Shift+W") { closeTerminal() },
'''
SELFTEST_HEAD = '''    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
'''
SELFTEST_BLIND = SELFTEST_HEAD + '''        if (ctrl && !alt && event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_W -> { keyRan("tab.close"); closeActive(); return true }
                KeyEvent.KEYCODE_M -> if (shift) { openPalette(PalMode.PROBLEMS); return true }
            }
        }
        return false
    }
'''
SELFTEST_AWARE = SELFTEST_HEAD + '''        if (ctrl && !alt && event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_W -> if (shift) { closeTerminal(); return true } else { closeActive(); return true }
                KeyEvent.KEYCODE_M -> if (shift) { openPalette(PalMode.PROBLEMS); return true }
            }
        }
        return false
    }
'''
SELFTEST_ALT_ONLY = SELFTEST_HEAD + '''        if (alt && !ctrl && focus == Focus.EDITOR) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_W -> { keyRan("view.toggleWrap"); toggleWrap(); return true }
            }
        }
        return false
    }
'''
SELFTEST_T_TABLE = '''        Cmd("Edit: Trim Trailing Whitespace", "Shift+Alt+T") { trimTrailing() },
'''
# The shape that produced a false positive on the real tree: the branch claims the advertised key while requiring a
# modifier the chord does not have, so it cannot answer the chord. Ctrl+Alt+T next to an advertised Shift+Alt+T.
SELFTEST_EXTRA_MODIFIER = SELFTEST_HEAD + '''        if (ctrl && alt && event.action == KeyEvent.ACTION_DOWN) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_T -> { cycleTheme(); return true }
            }
        }
        return false
    }
'''
# The shape the rule exists for, on the same key and the same advertised chord: the branch requires only Alt and
# never asks whether Shift was down, so it answers the plain chord and the advertised one alike.
SELFTEST_T_BLIND = SELFTEST_HEAD + '''        if (alt && !ctrl && focus == Focus.EDITOR) {
            when (event.keyCode) {
                KeyEvent.KEYCODE_T -> { trimTrailing(); return true }
            }
        }
        return false
    }
'''
SELFTEST_COMMENTED = SELFTEST_HEAD + '''        if (event.keyCode == KeyEvent.KEYCODE_GRAVE && event.isCtrlPressed) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                // TWO CHORDS ON ONE KEY, AND THE TEST SITS BELOW THE EXPLANATION OF WHY IT IS THERE.
                // A window counted in lines reads this branch as blind; the branch is not blind.
                if (event.isShiftPressed) { keyRan("term.new"); newTerminal() } else { toggleTerminal() }
            }
            return true
        }
        return false
    }
'''
SELFTEST_COMMENTED_TABLE = '''        Cmd("Terminal: New Terminal", "Ctrl+Shift+`") { newTerminal() },
'''



def self_test():
    """Every case drives chord_problems() itself.

    The table assigns Ctrl+Shift+M twice and advertises Ctrl+Shift+W. Under a dispatcher whose W branch tests
    nothing, both findings must appear; with a Shift-aware W branch only the duplicate may remain; and a W branch
    under an alt-only guard is a different chord and must not be reported at all.
    """
    cases = []
    both = chord_problems({'A.kt': SELFTEST_TABLE, 'MainActivity.kt': SELFTEST_BLIND})
    kinds = sorted(k for k, _, _, _ in both)
    cases.append(('duplicate and blind both found', kinds == ['BLIND', 'DUPLICATE'], kinds))
    aware = chord_problems({'A.kt': SELFTEST_TABLE, 'MainActivity.kt': SELFTEST_AWARE})
    kinds2 = sorted(k for k, _, _, _ in aware)
    cases.append(('a Shift-aware branch is not blind', kinds2 == ['DUPLICATE'], kinds2))
    alt = chord_problems({'A.kt': SELFTEST_TABLE, 'MainActivity.kt': SELFTEST_ALT_ONLY})
    kinds3 = sorted(k for k, _, _, _ in alt)
    cases.append(('an alt-only branch is a different chord', kinds3 == ['DUPLICATE'], kinds3))
    clean = chord_problems({'A.kt': 'Cmd("View: Problems", "Ctrl+Shift+M") { openPalette() },\n',
                            'MainActivity.kt': SELFTEST_AWARE})
    cases.append(('an agreeing table is silent', clean == [], clean))
    extra = chord_problems({'A.kt': SELFTEST_T_TABLE, 'MainActivity.kt': SELFTEST_EXTRA_MODIFIER})
    cases.append(('a branch that requires a modifier the chord lacks is not a claim on it', extra == [], extra))
    tblind = chord_problems({'A.kt': SELFTEST_T_TABLE, 'MainActivity.kt': SELFTEST_T_BLIND})
    kinds4 = sorted(k for k, _, _, _ in tblind)
    cases.append(('the same key with a branch that skips Shift is still blind', kinds4 == ['BLIND'], kinds4))
    commented = chord_problems({'A.kt': SELFTEST_COMMENTED_TABLE, 'MainActivity.kt': SELFTEST_COMMENTED})
    cases.append(('a test below comments still counts', commented == [], commented))
    bad = [c for c in cases if not c[1]]
    for name, ok, got in cases:
        print('%s %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '  got=%r' % (got,)))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    problems = chord_problems(load_sources())
    for kind, path, line, msg in problems:
        print('%s %s:%d: %s' % (kind, path, line, msg))
    if problems:
        print('chord check: %d disagreement(s) between the chord table and the branches that claim its chords'
              % len(problems))
        return 1
    print('chord check: every advertised chord is assigned once, and every chord is answered by a branch that '
          'tests the modifiers it advertises')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
