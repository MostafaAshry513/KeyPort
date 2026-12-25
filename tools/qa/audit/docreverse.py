#!/usr/bin/env python3
"""The direction docrev cannot see: the rows the doc has and the app does not.

docrev answers "is every implemented chord written down". This answers the other half: take every row in
docs/KEYMAP.md and ask whether the chord in its Keys cell is one the app implements - and when it is not, whether
that is the pane-local policy the header states or a row that is simply wrong.

WHY IT EXISTS. The F10 / F6 / Shift+F6 correction found three rows that said the wrong thing and docrev passed all
three, because docrev only ever reports implemented-but-undocumented. A row whose chord is implemented nowhere, or
whose scope is not the scope of the table it sits in, is invisible to it. That direction has no other checker.

THE ANSWERS, and only EXCESS fails this check:
  pane-local  the row is in a pane table - the file tree, the palette, the diff view, the terminal, the find bar -
              and the app-level command set does not carry its chord. Expected, printed per section so the number is
              explained rather than tolerated.
  range       the Keys cell writes a range ("Alt+1 .. Alt+9"). The chord grammar matches the ENDPOINTS only, so
              alt+1 and alt+9 are visible to every chord check and alt+2 through alt+8 are visible to none. The row
              is named here because a real handler covering the whole range has no machine-readable row for its
              middle. Alt+1..9 is the only one today, and it also logs nothing when pressed (MainActivity's
              KEYCODE_1..KEYCODE_9 arm calls neither keyRan nor anything else), so no QA row could assert it.
  unreadable  the Keys cell has letters in it but no chord and no bare key: prose where a key belongs. Named, not
              failed - a parser cannot read it, which is the point.
  exempt      a chord with no row in Keymap.DEFAULTS and no Cmd, answered by a hand-written arm in dispatchKeyEvent.
              Listed below with the arm that answers it, so the exemption is a stated fact and not a silent pass.
  excess      an app-level row whose chord is in none of the above. This is the failure.

IF EVERY ROW COMES BACK EXCESS, THE PIPELINE IS BROKEN, NOT THE DOC. The first run of this check reported 130 of 130
rows, because it compared canon(chord) with the command set and dropped norm() from the pipeline docrev builds rows
with, so nothing matched. A reverse check that reports everything is broken in exactly the way one that reports
nothing is, and a saturated number is the tell.

WHAT IT CANNOT SEE: a pane-local row whose chord is right and whose action is wrong (the F8 class, found by reading
the row against the handler), and any row whose Keys cell no parser can read.

USAGE
  python3 tools/qa/audit/docreverse.py [ROOT]     exit 1 when an app-level row's chord is implemented nowhere
"""
import contextlib
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(HERE)))

# ONE PARSER, TWO CONSUMERS. docrev owns the chord grammar, the aliases and the implemented set. This reads them from
# it instead of parsing the doc a second way, because a second parser drifts from the first exactly as the router
# drifted from the keymap table.
sys.path.insert(0, HERE)
sys.argv = [os.path.join(HERE, 'docrev.py'), ROOT]
with contextlib.redirect_stdout(io.StringIO()):
    import docrev

# THE BINDING TABLE IS NOT THE POPULATION, AND THIS CHECK CALLED A REAL ROW EXCESS BECAUSE OF IT. A chord can be
# implemented as an arm of dispatchKeyEvent and appear in no binding row: Ctrl+Space runs edit.complete from an arm and
# is in neither Keymap.DEFAULTS nor a Cmd row, so the row written for it was reported EXCESS while the app answered the
# key. armchords.py resolves exactly that set, so the implemented population here is the table plus the arms - one
# parser for the chords the table cannot see, not a second parser of the table.
sys.argv = [os.path.join(HERE, 'armchords.py'), ROOT]
with contextlib.redirect_stdout(io.StringIO()):
    import armchords
from_arms = 0
for _chord in armchords.walk(ROOT)[0]:
    if _chord not in docrev.impl:
        docrev.impl[_chord] = 'MainActivity arm'
        from_arms += 1

# The pane tables, by the heading the file gives them. A row in one of these is the pane's own key, not an app chord.
PANE = ('File tree', 'Palette', 'Diff view', 'Terminal', 'Find and replace')

# Chords the app answers and no table carries. Each names the arm that answers it, so the exemption is a fact a
# reader can check rather than a way to make the check quiet.
# "Type" is a key in the palette table - the row means any character typed - and it is the only word in a Keys cell
# that names an action rather than a key. Allowed by name so it does not sit in every run's output as a false positive.
BARE_WORDS = {'type'}

# Both of these now come from the arm population below, so this map is the fallback if that walk ever loses them.
EXEMPT = {
    'alt+1': 'MainActivity KEYCODE_1..KEYCODE_9 arm (alt without ctrl switches tab); no binding, no Cmd',
    'alt+9': 'same arm: the range is one `in` test, not nine bindings',
}


def cells():
    section = '(top)'
    for line in open(os.path.join(ROOT, 'docs/KEYMAP.md'), encoding='utf-8').read().split('\n'):
        if line.startswith('## '):
            section = line[3:].strip()
            continue
        if not line.strip().startswith('|'):
            continue
        parts = [c.strip() for c in line.strip().strip('|').split('|')]
        if not parts or parts[0].lower() == 'keys' or set(parts[0]) <= set('- '):
            continue
        yield section, parts[0], (parts[1] if len(parts) > 1 else '')


pane_local, ranges, unreadable, excess, exempt_seen, ok = {}, [], [], [], [], 0
for section, cell, action in cells():
    chords = [docrev.canon(docrev.norm(m.group(0))) for m in re.finditer(docrev.CH, cell)]
    bare = []
    for tok in re.split(r'\s*/\s*|\s+or\s+|\s+', cell):
        low = tok.strip(' ,.').lower()
        if low and '+' not in low and (low in docrev.BAREK or low in BARE_WORDS or re.fullmatch(r'f\d{1,2}', low)):
            bare.append('bare:' + docrev.BAREK.get(low, low))
    if '..' in cell:
        ranges.append((section, cell, action[:60]))
    elif not chords and not bare:
        if re.search(r'[A-Za-z]', cell):
            unreadable.append((section, cell, action[:60]))
    for chord in chords:
        if chord in docrev.impl:
            ok += 1
        elif chord in EXEMPT:
            exempt_seen.append((section, chord, EXEMPT[chord]))
        elif section.startswith(PANE):
            pane_local.setdefault(section, []).append((chord, action[:45]))
        else:
            excess.append((section, chord, action[:60]))

print('implemented population: %d chords, %d of them from dispatchKeyEvent arms and not from the table'
      % (len(docrev.impl), from_arms))
print('rows read: %d chords implemented | %d in a pane table | %d range | %d unreadable | %d exempt | %d EXCESS'
      % (ok, sum(len(v) for v in pane_local.values()), len(ranges), len(unreadable), len(exempt_seen), len(excess)))
for s in sorted(pane_local):
    print('  pane-local %-52s %d' % (s[:52], len(pane_local[s])))
for s, cell, a in ranges:
    print('  RANGE      %-52s %s' % (s[:52], cell))
for s, cell, a in unreadable:
    print('  UNREADABLE %-52s %s' % (s[:52], cell))
for s, chord, why in exempt_seen:
    print('  exempt     %-14s %s' % (chord, why))
for s, chord, a in excess:
    print('  EXCESS     %-52s %-16s %s' % (s[:52], chord, a))
if excess:
    print('\n%d app-level row(s) whose chord the app implements nowhere.' % len(excess))
    sys.exit(1)
print('\nevery app-level row names a chord the app implements.')
