# Keymap audit scripts

Ten read-only checks over a KeyPort tree. None of them writes anything. Seven are run by hand and are not gate rows -
see the rule at the bottom for why that is deliberate. Three, docmirror.py, docreverse.py and witness.py, run in host_all's registry
and therefore in prepush, because they have verdicts rather than heuristics.

    python3 tools/qa/audit/chords.py       # every advertised chord has a route
    python3 tools/qa/audit/arms.py         # the key arms of dispatchKeyEvent that log nothing
    python3 tools/qa/audit/armchords.py    # every arm's chord, with its guards resolved
    python3 tools/qa/audit/consumes.py     # every arm's return path: does it stop the key or let it through
    python3 tools/qa/audit/args.py         # a branch runs its own command's action, with the same argument
    python3 tools/qa/audit/docrev.py       # docs/KEYMAP.md in both directions
    python3 tools/qa/audit/sim_test.py     # a JVM-free port of KeymapDispatchTest's two checks
    python3 tools/qa/audit/docmirror.py    # the doc and the app mirror each other, over the table plus the arms  (gate row)
    python3 tools/qa/audit/docreverse.py   # every doc row names a chord the app implements  (gate row)
    python3 tools/qa/audit/witness.py      # router chords are witnessed, editor chords are not (gate row)

Each takes an optional repo root and defaults to the tree it lives in, so they run from anywhere.

## What each one checks, and what it cannot

**chords.py** parses the palette's `Cmd("name", "keys")` rows, the Keymap.DEFAULTS table and the body of
dispatchKeyEvent, then reports advertised chords whose keycode no branch mentions, and table chords no branch
answers. It compares KEYCODES, not modifiers: a branch that answers Ctrl+W but not Ctrl+Shift+W passes, which is
exactly how Ctrl+Shift+W survived in the tree until an audit read the branch. Use it to find chords with no
route, never to judge whether a route is the right one.

**arms.py** walks the arms of dispatchKeyEvent instead of the binding table, so a chord with no command id is
covered - which is where the defects were: Alt+P, Alt+E and Alt+G were advertised, answered, and silent. It reports
the arms whose own text calls nothing that logs, and marks the ones whose first callee logs. Both are candidates and
not verdicts: a callee that logs deeper is fine, and a callee that logs only on its failure path (showTerminalErrors,
outline) is the shape that reads as coverage. 29 arms are silent here or one call down on the tree it was written
for; about ten of them are app-level chords.

**armchords.py** is the primitive the other two needed and neither had: for every arm of dispatchKeyEvent it emits the
chord that reaches it - keycode plus ctrl/shift/alt from the conjunction of the enclosing guards - and prints the
guards beside the chord so a reader can disagree with the resolution. When an arm's body branches on shift it emits
the second chord too, because `-> { if (shift) closeTerminal() else closeActive() }` is two chords from one arm. On the
tree it was written for: 108 arms, 97 distinct chords, 0 unresolved guards. It exists because three parsers for the
same fact gave three answers (79, 80 and 60 chords), each approximating the guards instead of resolving them, and
because three separate things needed the fact: the doc-mirror comparison, witness.py's STOLEN rule and arms.py's
silent-arm list. What it cannot say: whether an arm CONSUMES its chord - an arm may return false and fall through -
and pane handlers outside dispatchKeyEvent are out of scope.

**consumes.py** asks the question armchords.py cannot: an arm can be guarded correctly, run its command and still let
the key through, and then the text field types the character as well. For each arm it reads the return path - the arm's
own return, the return of the block it sits in, or the return of the branch that acts - and reports any arm that acts
on a path that does not return true. On the tree it was written for: 77 arms, 37 return true themselves, 8 return
through an enclosing block, 29 return on the branch that acts, 1 hands the key to the view (the bare modifier keys) and
2 act and deliberately fall through (the two Escape arms that clear a popup and leave the key to the editor). No arm
acts without consuming. Its own limit is the reason the original defect was invisible for so long: it can say the app
stops the key once it arrives, and it cannot say the key arrives - Ctrl+Shift+V never reached this function at all,
because the IME took it first, and no read of this function can see that.

**docmirror.py** is the row the audit was building toward: the doc against the app in both directions, over the
population that is the app rather than the binding table. docrev and docreverse both read the table and the Cmd rows,
and a chord implemented only as an arm of dispatchKeyEvent is in neither, so a correct row for such a chord read as
EXCESS. The population here is the table plus armchords' chords - 110 chords, 92 from the table and 18 from the arms -
and the five chords that are implemented and deliberately have no row are data in the file with the reason each one is
not a row, printed on every run. Its first run corrected one of the six exceptions it was written with: Alt+F opens the
menu bar from the same arm as F10 and the doc named only F10, so the row now says F10 / Alt+F and Alt+F is not exempt.
What it cannot do is read sentences: a row whose ACTION is wrong passes here, which is why the F10/F6 corrections were
found by a human reading two columns side by side.

**args.py** compares the first call and its argument in a keyRan() branch against the same in that command id's
cmdIds lambda. KeymapDispatchTest compares action NAMES only, so a branch calling `openPalette(FILES)` where its
row says `COMMANDS` passes the test; this covers that half. A shared line - `keyRan(if (shift) "a" else "b"); if
(shift) f(x) else g(y)` - produces one false positive per id on that line, and 22 raw mismatches came down to
zero real ones by reading each branch.

**docrev.py** compares docs/KEYMAP.md with the code in both directions and prints two populations: MISSING ROW
(an implemented chord with no row in the doc) and SILENT (one the file never mentions anywhere either). On the
tree before the KEYMAP.md patch it reported 27 and 24; on the patched tree, 0 and 0 - which is how that patch
was shown to close exactly the gap it was written for. It reads chords, not sentences, so a row whose ACTION is
wrong passes it: F10 documented as "pdb next" while the code opens the menu bar was found by reading, not by
this script.

**docreverse.py** is the half docrev cannot see: it takes every row in docs/KEYMAP.md and asks whether its chord is
one the app implements, then sorts what it finds into pane-local (expected, counted by section), range (a cell like
`Alt+1 .. Alt+9`, where the chord grammar matches the endpoints and nothing sees the middle), unreadable (prose in a
Keys cell) and exempt (a chord with no binding and no Cmd, answered by a hand-written arm, listed with the arm). Only
the last category, an app-level row whose chord is implemented nowhere, fails it. It found the
`| Command palette | ... |` row, which had sat in the Navigation table since before the keymap patch. Its first run
reported 130 of 130 rows, because it dropped `norm()` from docrev's pipeline and so matched nothing: a reverse check
that reports everything is broken in the same way as one that reports nothing, and a saturated number means the
pipeline, not the doc. What it cannot see: a pane-local row whose chord is right and whose action is wrong - that is
the F8 class, found by reading the row against the handler.

**witness.py** checks KEYMAP.md's own rule - a key that can be triggered has to be observable from logcat - in both
directions: NO WITNESS names a router chord whose command id appears in no keyRan(...) call (a row cannot tell it
running from it being dead), and STOLEN names an EDITOR_CHORDS chord that does appear in one (the router has taken
the editor's paste, copy, undo or indent). Ids are read with balanced parentheses, so `keyRan(if (s) "a" else "b")`
counts both; a regex for quoted literals reported 33 chords with no witness where the tree had 7. It fails as CANNOT
MEASURE when the implemented set, EDITOR_CHORDS, the router population or the keyRan population is empty, because an
equality between two empty sets passes. Today: 47 router chords witnessed, 7 editor chords silent.

**sim_test.py** is a port of KeymapDispatchTest's `everyDefaultChordReachesItsOwnCommand` and
`everyRouterCommandIsSaidByItsBranch`, so a patch can be checked without a JVM or Gradle. It is a port, not the
test: if the Kotlin test changes, this drifts, and the Kotlin one is the authority.

## Why four of them are not gate rows

Three of the four are heuristics that red on correct code - shared lines, keycode-without-modifier, prose
mentions - and the project's standing rule is that a new check has to remove an existing red. A row built on any
of them would teach the gate's readers to ignore it. They are for the person adding a command, a chord or a doc
row: run the one you need, read what it says, and read the code before believing it.

docreverse.py and witness.py are the exceptions and they are deliberate. It has a verdict rather than a heuristic: it fails only on a row
that names a chord the app implements nowhere, which is a fact about the tree and not a guess about it, and it prints
the pane-local, range, unreadable and exempt rows without failing them. It runs from host_all's registry, which
prepush derives its subjects from, so it is a gate row without a second list to drift. If it ever starts redding on
correct code, the answer is to take it back out of the registry, not to widen its tolerance.
