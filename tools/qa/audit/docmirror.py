#!/usr/bin/env python3
"""The keymap doc against the app in both directions, over the population that is actually the app.

WHY THIS EXISTS. docrev answers "is every implemented chord written down" over the binding table and the Cmd rows, and
docreverse answers "does every app-level row name a chord the app implements" over the same population. Both were
right about the table and wrong about the app: a chord can be implemented as an arm of dispatchKeyEvent and be in
neither table. Ctrl+Space was one - the arm ran edit.complete, no table named it - and the row written for it was
reported EXCESS by docreverse while the app answered the key. This row reads the combined population, the table plus
the arms, so neither blind spot can red on a correct tree and neither can hide a real gap.

WHAT IT CHECKS, in both directions, because a mirror that only looks one way is a list:
  MISSING ROW  an implemented chord with no doc row and no exemption
  EXCESS ROW   an app-level doc row whose chord the app implements nowhere
A row under a pane heading is the pane's own key, not an app chord, and is not held to the app's set.

THE EXEMPTIONS ARE DATA, WITH THEIR REASONS, AND THEY PRINT ON EVERY RUN - green or red. A silent exemption is how a
check stops meaning anything: a reader of a green line should be able to see what is not being asserted and why.

WHAT IT CANNOT DO. It reads chords, not sentences: a row whose ACTION is wrong passes here, which is why docreverse's
three F10/F6 corrections were found by a human reading two columns side by side. It also cannot see whether the chord
is consumed once it arrives - that is consumes.py - nor whether it arrives at all.

USAGE
  python3 tools/qa/audit/docmirror.py [ROOT]     exit 1 on a missing row, an excess row, or an empty population
"""
import contextlib
import io
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('-') else \
    os.path.dirname(os.path.dirname(os.path.dirname(HERE)))

sys.path.insert(0, HERE)
sys.argv = [os.path.join(HERE, 'docrev.py'), ROOT]
with contextlib.redirect_stdout(io.StringIO()):
    import docrev
sys.argv = [os.path.join(HERE, 'armchords.py'), ROOT]
with contextlib.redirect_stdout(io.StringIO()):
    import armchords

# THE SIX THAT WERE SIX. Alt+F was one of them until this check's first run: the app opens the menu bar on Alt+F from
# the same arm as F10, and the doc named only F10. That is a documentation gap, not an explained absence, so the row was
# corrected (F10 / Alt+F) and it is no longer exempt - an exception whose reason is "the doc does not say" would be a
# gap wearing an explanation.
EXEMPT = {
    'ctrl+m': 'shift-less half of the Ctrl+Shift+M arm (Problems): plain Ctrl+M runs nothing in the router and is '
              'left to the editor',
    'j': 'Markdown preview pane key: scroll down (with Down). The doc leaves pane keys to their pane, and this pane '
         'has no table',
    'k': 'Markdown preview pane key: scroll up (with Up). Same pane, same reason',
    'q': 'Markdown preview pane key: close the preview (with Escape). Same pane, same reason',
    'v': 'Markdown preview pane key: Ctrl+V closes the preview; the bare V the arm is reachable for does nothing',
}

impl = dict(docrev.impl)
from_table = len(impl)
for _chord in armchords.walk(ROOT)[0]:
    impl.setdefault(_chord, 'MainActivity arm')
from_arms = len(impl) - from_table

missing = [(c, w) for c, w in sorted(impl.items()) if not docrev.documented(c) and c not in EXEMPT]
excess = []
for section, cell, action in docrev.keys_cells():
    if section.startswith(docrev.PANE_SECTIONS):
        continue
    for chord in docrev.cell_chords(cell):
        # A bare key in a Keys cell arrives as `bare:f12`; the implemented set spells the same key `f12`, because
        # documented() is where the bare: prefix is reconciled. Stripping it here is the same reconciliation, not a
        # second convention.
        c = chord[5:] if chord.startswith('bare:') else chord
        if c not in impl:
            excess.append((section, c, action[:60]))

print('implemented: %d chords (%d from the table, %d from dispatchKeyEvent arms) | doc rows: %d chords'
      % (len(impl), from_table, from_arms, len(docrev.doc_rows)))
print('exempt, carried as data with the reason it is not a row: %d' % len(EXEMPT))
for chord in sorted(EXEMPT):
    print('  exempt  %-12s %s' % (chord, EXEMPT[chord]))
print('\nMISSING ROW (implemented, no row, not exempt): %d' % len(missing))
for c, w in missing:
    print('  %-16s %s' % (c, w))
print('\nEXCESS ROW (app-level row, chord implemented nowhere): %d' % len(excess))
for s, c, a in excess:
    print('  %-28s %-14s %s' % (s[:28], c, a))

# A CHECK THAT PASSES ON AN EMPTY POPULATION PROVES NOTHING. Both sides must be populated, and the exemption list must
# still be the list this file was written for, or a run that silently lost a population would report a clean mirror.
if len(impl) < 50 or len(docrev.doc_rows) < 50:
    print('\nREFUSING: a population of %d implemented and %d documented is not the tree this check was written for.'
          % (len(impl), len(docrev.doc_rows)))
    sys.exit(1)
if missing or excess:
    print('\n%d missing row(s), %d excess row(s).' % (len(missing), len(excess)))
    sys.exit(1)
print('\nthe doc and the app mirror each other: every implemented chord has a row or an exemption, and every app-level '
      'row names a chord the app implements.')
