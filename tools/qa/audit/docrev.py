#!/usr/bin/env python3
"""Compare docs/KEYMAP.md with the code, in both directions.

Two populations, because the doc makes two different claims:
  - a BINDING ROW: a chord in a table's Keys cell. That is the doc saying "this key does this".
  - a MENTION: a chord anywhere in the file, prose included. That is the doc talking about the key.

So the report has two lists:
  missing_row - implemented chords with no row at all (the binding gap)
  silent      - of those, the ones the file never mentions anywhere (the silent gap)

It reads chords, not sentences: a row whose ACTION is wrong passes here. F10 documented as "pdb next" while
the code opens the menu bar is invisible to this script; that needs a human reading the two side by side.
"""
import os
import re, sys
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
md = open(ROOT + '/docs/KEYMAP.md').read()
src = open(ROOT + '/app/src/main/kotlin/app/keyport/ide/MainActivity.kt').read()
st = open(ROOT + '/app/src/main/kotlin/app/keyport/ide/Settings.kt').read()

CH = (r'(?:Ctrl|Alt|Shift)(?:\+(?:Ctrl|Alt|Shift))*\+(?:PageUp|PageDown|PgUp|PgDn|Enter|Esc|Space|Tab|'
      r'Home|End|Up|Down|Left|Right|Del|F\d{1,2}|[A-Za-z0-9]|\[|\]|\\|/|,|\.|;|\'|`|=|\+|-)')
BAREK = {'tab': 'tab', 'esc': 'escape', 'enter': 'enter', 'space': 'space', 'home': 'home', 'end': 'end',
         'pageup': 'pageup', 'pagedown': 'pagedown', 'pgup': 'pageup', 'pgdn': 'pagedown',
         'up': 'up', 'down': 'down', 'left': 'left', 'right': 'right'}
ALIAS = {'esc': 'escape', 'del': 'delete', 'pgup': 'pageup', 'pgdn': 'pagedown', 'plus': '+'}


def norm(ch):
    parts = [p.strip() for p in ch.split('+')]
    order = {'ctrl': 0, 'shift': 1, 'alt': 2, 'meta': 3}
    key = ALIAS.get(parts[-1].lower(), parts[-1].lower())
    mods = sorted([p.lower() for p in parts[:-1] if p.lower() in order], key=lambda p: order[p])
    return '+'.join(mods + [key])


def canon(n):
    if n is None:
        return None
    n = n.replace('\\\\', '\\')
    return 'ctrl+=' if n == 'ctrl++' else n


PANE_SECTIONS = ('File tree', 'Palette', 'Diff view', 'Terminal', 'Find and replace')


def keys_cells():
    """(section, Keys cell, Action cell) for every binding row in the doc.

    The section is carried because two of the three checks need it: a row under a pane heading is that pane's own key,
    not an app chord, and holding it to the app's chord set is how a correct doc row gets called wrong.
    """
    section = '(top)'
    for line in md.split('\n'):
        if line.startswith('## '):
            section = line[3:].strip()
            continue
        if not line.strip().startswith('|'):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if not cells:
            continue
        cell = cells[0]
        if cell.lower() == 'keys' or set(cell) <= set('- '):
            continue
        yield section, cell, (cells[1] if len(cells) > 1 else '')


def cell_chords(cell):
    """The chords a Keys cell names, canon'd - modifiers, a bare key, or a bare F-key. One place, three readers."""
    out = [canon(norm(m.group(0))) for m in re.finditer(CH, cell)]
    for tok in re.split(r'\s*/\s*|\s+or\s+|\s+', cell):
        tok = tok.strip(' ,')
        if not tok or '+' in tok:
            continue
        low = tok.lower()
        if low in BAREK:
            out.append('bare:' + BAREK[low])
        elif re.fullmatch(r'f\d{1,2}', low):
            out.append('bare:' + low)
    return out


doc_rows, doc_any = set(), set()
for m in re.finditer(CH, md):
    doc_any.add(canon(norm(m.group(0))))
for _section, cell, _action in keys_cells():
    for chord in cell_chords(cell):
        doc_rows.add(chord)
        if chord.startswith('bare:'):
            doc_any.add(chord)

dm = re.search(r'val DEFAULTS: List<Binding> = listOf\((.*?)\n\s*\)\.map', st, re.S)
impl = {}
for k, c in re.findall(r'"([^"]+)"\s+to\s+"([^"]+)"', dm.group(1)):
    # A MULTI-CHORD DEFAULT IS TWO CHORDS, AND norm() CANNOT SEE THAT. norm("ctrl+k ctrl+s") takes the last '+'
    # segment as the key and keeps only the modifiers it recognises, so it collapses to "ctrl+s" - which in the first
    # version of this script overwrote ctrl+s -> file.save with settings.keybindings, and ctrl+t -> goto.line with
    # view.cycleTheme. gen_keymap_defaults.py excludes the two multi-chord defaults for the same reason ("54
    # single-chord bindings, 2 multi-chord excluded"). They are skipped here rather than mis-read.
    if ' ' in k:
        continue
    impl[canon(norm(k))] = c
for name, keys in re.findall(r'Cmd\("([^"]*)",\s*"([^"]*)"', src):
    for part in keys.split():
        impl.setdefault(canon(norm(part)), 'Cmd: ' + name)


def documented(ch):
    c = canon(ch)
    return c in doc_rows or ('bare:' + c) in doc_rows


def mentioned(ch):
    c = canon(ch)
    return c in doc_any or ('bare:' + c) in doc_any


missing_row = [(c, w) for c, w in sorted(impl.items()) if not documented(c)]
silent = [(c, w) for c, w in missing_row if not mentioned(c)]
print('implemented chords: %d | documented as a row: %d' % (len(impl), len(doc_rows)))
print('\nMISSING ROW (implemented, no row in the doc): %d' % len(missing_row))
for c, w in missing_row:
    print('  %-20s %s' % (c, w))
print('\nSILENT (and the file never mentions them anywhere): %d' % len(silent))
for c, w in silent:
    print('  %-20s %s' % (c, w))
