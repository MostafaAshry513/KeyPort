#!/usr/bin/env python3
"""Every chord the router answers says so on the log, and every chord the editor answers does not.

docs/KEYMAP.md states the rule: a feature a person can trigger with a key has to be observable from logcat, because
a key that does nothing must say the state it landed in - "no line at all" and "a line saying it failed" are
different facts and only one of them is a defect. This checks that rule against the code, in both directions, and
the two directions are separate failures because they are separate bugs in separate files:

  NO WITNESS   a chord the router answers whose command id appears in no keyRan(...) call anywhere. A QA row cannot
               tell that chord running from it being dead, which is how F9, F11, Shift+F11 and Ctrl+Shift+Y stayed
               bound, listed and dead. The fix is in dispatchKeyEvent.
  STOLEN       a chord gen_keymap_defaults.EDITOR_CHORDS owns that DOES appear in a keyRan call: the router has
               started answering a chord the vendored sora editor owns, which takes the key away from the editor's
               own paste, copy, undo or indent. The fix is in dispatchKeyEvent too, but the bug is the opposite one.

THE INVARIANT, in one line: the chords with no witness are exactly EDITOR_CHORDS. On the tree this was written for
that is 47 router chords witnessed and 7 editor chords deliberately silent.

IT FAILS LOUDLY WHEN IT CANNOT MEASURE. An equality between two empty sets passes, so an empty implemented set, an
empty EDITOR_CHORDS, no router chords at all, or no keyRan call anywhere are each their own failure with its own
message: a check that goes green when the thing it measures disappears is worse than no check.

WHAT IT CANNOT SEE: a branch that logs the WRONG id (the id is present, so it passes), a keyRan call in dead code,
chords declared only as Cmd rows (their id lives in a cmdIds lambda, not in a keyRan branch, so they are counted and
reported as not-measured rather than silently skipped), and the pane routes - the file tree, palette, diff view,
terminal and find bar answer keys through their own handlers and are not parsed here. Ids are read out of
keyRan(...) with balanced parentheses, so keyRan(if (s) "a" else "b") counts both; a regex for quoted literals alone
reported 33 chords with no witness where the tree had 7.

USAGE
  python3 tools/qa/audit/witness.py [ROOT]     exit 1 on a router chord with no witness, a stolen editor chord, or a
                                              population that vanished
"""
import contextlib
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.dirname(HERE)
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(QA))

# ONE PARSER, TWO CONSUMERS: docrev owns the chord grammar and the implemented set, gen_keymap_defaults owns the set
# of chords the vendored editor answers. Neither is re-derived here, so this cannot drift from either.
sys.path.insert(0, HERE)
sys.argv = [os.path.join(HERE, 'docrev.py'), ROOT]
with contextlib.redirect_stdout(io.StringIO()):
    import docrev
sys.path.insert(0, QA)
import gen_keymap_defaults as gkd

SOURCES = ('MainActivity.kt', 'KpEditor.kt', 'TerminalPane.kt', 'LocalShell.kt')


def keyran_ids():
    """Every id inside a keyRan(...) call, arguments included: keyRan(if (s) "a" else "b") gives both."""
    ids = set()
    for name in SOURCES:
        path = os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide', name)
        if not os.path.exists(path):
            continue
        src = open(path, encoding='utf-8').read()
        for m in re.finditer(r'keyRan\(', src):
            i = m.end()
            depth, j = 1, i
            while j < len(src) and depth:
                if src[j] == '(':
                    depth += 1
                elif src[j] == ')':
                    depth -= 1
                j += 1
            ids.update(re.findall(r'"([^"]+)"', src[i:j]))
    return ids


def broken(why):
    print('CANNOT MEASURE: %s' % why)
    print('  An equality between two empty sets passes, so this is a failure rather than a pass: the check would go')
    print('  green exactly when the thing it measures disappeared.')
    sys.exit(1)


witnessed = keyran_ids()
if not docrev.impl:
    broken('the implemented set is empty - Keymap.DEFAULTS and the palette Cmd rows both parsed to nothing')
if not gkd.EDITOR_CHORDS:
    broken('EDITOR_CHORDS is empty - gen_keymap_defaults no longer names the chords the vendored editor answers')
if not witnessed:
    broken('no keyRan(...) call was found in %s' % ', '.join(SOURCES))

# A COMMAND MAY HAVE SEVERAL BINDINGS, AND THAT IS NOT A DEFECT. Tab and Ctrl+] both indent; the editor answers the
# first and a router arm answers the second. The id they share is a command id, not a chord. So an id that cmdIds also
# names is a command the router runs, and logging it says nothing about the editor's chord. STOLEN therefore fires only
# when an editor chord's id is logged and that id names no router command at all - which is the case where the only
# thing the id can mean is the editor chord itself. What this still cannot see: an id shared by an editor chord and a
# router chord where the router has genuinely started consuming the editor's chord. That needs the arms' modifier
# context, which this check does not parse; arms.py is where that walk lives.
src_main = open(os.path.join(ROOT, 'app/src/main/kotlin/app/keyport/ide/MainActivity.kt'), encoding='utf-8').read()
cmdid_keys = set(re.findall(r'"([a-zA-Z][a-zA-Z0-9.]*)" to', src_main[src_main.index('val cmdIds'):]))

with_id = {c: i for c, i in docrev.impl.items() if not i.startswith('Cmd: ')}
router = {c: i for c, i in with_id.items() if c not in gkd.EDITOR_CHORDS}
editor = {c: i for c, i in with_id.items() if c in gkd.EDITOR_CHORDS}
if not router:
    broken('no chord in the implemented set is outside EDITOR_CHORDS - the two populations cannot be compared')

no_witness = sorted(c for c, i in router.items() if i not in witnessed)
stolen = sorted(c for c, i in editor.items() if i in witnessed and i not in cmdid_keys)
unrowed_editor = sorted(c for c in gkd.EDITOR_CHORDS if c not in docrev.impl)

cmd_only = sorted(c for c, i in docrev.impl.items() if i.startswith('Cmd: '))
print('router chords with a command id: %d | witnessed: %d | no witness: %d'
      % (len(router), len(router) - len(no_witness), len(no_witness)))
# NOT MEASURED, AND SAID OUT LOUD. A Cmd row carries (name, keys, run) and no command id - the ids live in a separate
# cmdIds map under strings the row does not record - so there is nothing here to look for in keyRan. Those chords are
# advertised in the palette and none of them is in tools/qa/keymap_defaults.txt either (that table is generated from
# Keymap.DEFAULTS, 54 single-chord rows), so no device row presses them and this check cannot see them: measuring them
# needs a walker over dispatchKeyEvent's if/ when structure, which is a different tool. The number is printed so it is
# never mistaken for the whole table: %d chords are advertised and unmeasured, not %d.
print('declared only as Cmd rows, NOT MEASURED here: %d (no command id on the row; no keymap_defaults row either)'
      % len(cmd_only))
if cmd_only:
    print('  ' + ' '.join(cmd_only))
print('editor chords: %d | among the implemented set: %d | answered by the router: %d | with no doc row: %d'
      % (len(gkd.EDITOR_CHORDS), len(editor), len(stolen), len(unrowed_editor)))
for c in unrowed_editor:
    print('  NO DOC ROW  %-14s the editor answers it and no row in the doc carries it' % c)

failed = False
if no_witness:
    failed = True
    print('\nNO WITNESS (a router chord that logs nothing, so a row cannot tell it ran from it being dead):')
    for c in no_witness:
        print('  %-14s %-24s no keyRan("%s") anywhere - add the witness to its branch in dispatchKeyEvent'
              % (c, router[c], router[c]))
if stolen:
    failed = True
    print('\nSTOLEN (an editor chord the router now answers, taking the key away from the editor):')
    for c in stolen:
        print('  %-14s %-24s EDITOR_CHORDS owns this chord and a keyRan branch logs it running - remove the branch'
              % (c, editor[c]))
if failed:
    sys.exit(1)
print('\nthe chords with no witness are exactly EDITOR_CHORDS: every router chord is witnessed and every editor chord'
      '\nis left to the editor.')
