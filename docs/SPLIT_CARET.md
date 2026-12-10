# The Doc/Content split: one document, one caret per view

Status: design. Branch `kp-split-caret` off the kp-batch111 merge tip. Lands after the 93/94 batch, not inside it.
Owner: R06-CURSOR (red on the kp-batch111 merge basis, run 48550500642, and red on the pre-101 solo 48476017168 before it).

## What is measured today

R06-CURSOR types `left`, splits with Ctrl+\, taps the left pane, types `xx`, moves to the right pane with Ctrl+2, puts
the right caret at the start of the line and types `y`, then returns with Ctrl+1 and types `z`. Two separate carets give
`yleftxx` -> `yleftxxz`: the `z` lands where the left pane left its own caret, at the end. One shared caret gives
`yzleftxx`: the `z` lands on the caret the right pane moved, at column 1. The merge basis measured `yzleftxx`
(`multi-results.md`, row R06-CURSOR, dumps s21/s22z). R06-CURSOR-CTL passes in the same run, so the verdict function can
tell the two apart; the product is what cannot.

The row's own admitted limit: a buffer alone cannot separate "one caret for two views" from "Ctrl+1 never returned
focus". Both produce `yzleftxx`. That is why this design carries a per-pane caret read as well as the buffer evidence.

## Root cause: the caret lives in the text model, and the text model is shared

Three facts, each with its line:

1. `Doc.content = Content(text)` (Doc.kt:18). One `Content` per open document, holding the text, the undo stack and the
   fold-relevant state.
2. `toggleSplit()` sets `otherDoc = docs.getOrNull(active)` (MainActivity.kt:2536-2543), so both panes show the same
   `Doc`, and each pane's editor takes that same object: `ed.setText(doc.content)` (MainActivity.kt:1540). Sora's
   `setText(CharSequence)` calls `setText(text, true, null)` (CodeEditor.java:3942), and with `reuseContentObject`
   true it adopts the instance instead of copying it (CodeEditor.java:3984-3986). Both editors therefore hold the same
   `Content`.
3. `Content` owns exactly one `Cursor`, created lazily: `private Cursor cursor;` (Content.java:71),
   `getCursor()` creating it once (Content.java:1015-1019), and every insert/delete/replace notifying that one object
   (Content.java:396, 510, 520, 1035, 1056, 1084). `CodeEditor.setText` assigns `cursor = this.text.getCursor()`
   (CodeEditor.java:3993), so both editors point at the same `Cursor` instance.

So the split today is "one document, one caret", and the sharing is in the text model, not in a missing app-side sync.
That is also why the app's own caret store cannot fix it: `Doc.caretLine`/`Doc.caretCol` (Doc.kt:50-51) is a single
pair that any pane's `SelectionChangeEvent` overwrites (MainActivity.kt:1483-1485) and that a tag change restores into
whichever editor is being set up (MainActivity.kt:1538-1542). Two views, one cursor, one saved position.

The same cause explains why R06-UNDO sees one undo stack in both panes: that part is correct and stays. A split view of
one document should undo one document. The R06-UNDO red is a row assertion defect (the prefix rule at
tools/qa/run_f01_f22.sh:102) and QA owns it; this design does not touch it.

## The split

| Thing | Owner after this change | Why |
| --- | --- | --- |
| Text, undo stack, content listeners, batch edits | the shared `Content` | one document, one history: two panes must not diverge |
| Caret line, caret column, selection left/right, multi-caret extras | the view (`CodeEditor`/`KpEditor`), one `Cursor` per view | a caret is where the person is looking, and that is a property of the view |
| Caret and selection across a pane rebuild or a tab switch | the `Doc`, one slot per pane, alongside `foldsFor(primary)` | same lifetime problem the folds already solved |
| Which pane is focused, which tab is active | `MainActivity` as today | unchanged |

## Changes, file by file

### Fork (sora-editor, vendored; every edit goes in KEYPORT_CHANGES.md)

- `text/Content.java`: replace the single `Cursor cursor` with a list of attached cursors. Add `newCursor()` (create,
  attach, return) and `releaseCursor(Cursor)` (detach). Every notification site loops over the attached list instead of
  the one field: `beforeInsert`, `beforeDelete`, `afterDelete`, `afterInsert`, `beforeReplace`, and the
  `isCursorCreated`/`getIndexer` reads. Invariant: each attached cursor is notified exactly once per edit, in the same
  order as today, so a single-view document behaves bit-for-bit as it does now.
- `text/Cursor.java`: unchanged in behaviour. Its constructor already takes the `Content` (Cursor.java:52); it only
  needs to be constructible by the editor rather than by the content.
- `widget/CodeEditor.java`: `setText` takes a cursor from the content for *this* editor
  (`cursor = this.text.newCursorFor(this)`), and the previous content is told to release this editor's cursor before
  the switch, including in `onDetachedFromWindow` and in the app's `onRelease`. `getCursor()` keeps its contract.
- `text/UndoManager.java`: `beforeModification` memorizes `content.getCursor().getRange()`
  (UndoManager.java:365-372). Undo is invoked by a view, so the acting view's cursor has to be threaded in; otherwise an
  undo pressed in the left pane would restore the right pane's caret. `CodeEditor.undo()`/`redo()` pass their own.

### App

- `Doc.kt`: `caretLine`/`caretCol` become a two-slot store keyed by pane, the same shape as
  `foldsPrimary`/`foldsSecondary` (`caretFor(primary)` / `setCaret(primary, line, col, sel)`). The single pair stays as a
  derived read of the focused pane so the status line and `LspOutcome` call sites keep working.
- `MainActivity.kt`:
  - `SelectionChangeEvent` writes the *view's* slot: `doc.setCaret(ed.primaryPane, ...)` (replaces 1483-1485).
  - The tag-change restore reads that pane's slot (replaces 1538-1542), so a rebuilt pane comes back to its own caret
    instead of the other pane's.
  - `focusPane()` stops being a caret event. Today it swaps `active`/`otherDoc`; after this change it only moves focus
    and the status read, because each view already holds its own caret.
  - `syncCaretStatus()` (3069-3073) writes the focused view's slot only.
- `KpEditor.kt`: multi-caret `extras` are already per view (`extras` is an instance field, KpEditor.kt:20) and
  `primary()` already reads `ed.cursor` (KpEditor.kt:137-143). No change beyond making sure the per-view cursor is the
  one `all()` uses.

## The per-pane caret read

One line from the app's own numbers, logged when a split is active and the caret settles (selection change, focus
change, and 400 ms after the last edit, reusing the existing settle path):

```
KeyPort: caret pane=L ln=1 col=7 sel=7-7 | pane=R ln=1 col=1 sel=1-1
```

and the same two numbers on the status line in split mode, keyboard-first and no new chrome:

```
L 1:7 | R 1:1
```

The read exists so a row can go red on the defect this design fixes rather than on a proxy: with a shared caret the
line shows both panes at one column, and with a Ctrl+1 that never returned focus the left pane's numbers do not change
while the right pane's do. The buffer evidence stays the acceptance test; this line is what separates the row's two
admitted readings.

## Acceptance

- R06-CURSOR: `yleftxx` -> `yleftxxz`, from the buffer, with R06-CURSOR-CTL unchanged and still passing.
- A new control for the caret read: fed a shared-caret pair it must say shared; fed two separate carets it must say
  separate; fed a single-pane log line it must say no signal. A read that cannot go red is not evidence.
- R06-SPLIT-MIRROR stays green: typing in one pane still shows in both, because the content is still shared.
- R06-UNDO unchanged in product terms: one undo stack, two views.
- The whole gate stays at 129 PASS or better, no row deleted, no assertion relaxed, no probe registered as known red.

## What this does not do

- It does not fix R06-UNDO. That row asserts a prefix relation the product never promised; QA's fix, not product work.
- It does not add per-pane scroll (each editor already scrolls itself) or per-pane folds (already per pane).
- It does not make the two panes show two documents. Split is one document in two views by design; two documents is a
  different feature and not this one.

## Risks and rollback

- The fork change is one commit against a vendored tree with its own change log; a bad edit shows up as the whole gate
  red on typing, not as a subtle split bug, because every edit path in the app goes through these notifications.
- Rollback is reverting that commit plus the app-side commit; the branch is off the merge tip and touches no harness file.
- Cost is bounded: 9 notification sites in `Content.java`, 1 cursor assignment in `CodeEditor.java`, 1 range read in
  `UndoManager.java`, and the caret slot work in `Doc.kt`/`MainActivity.kt`.
