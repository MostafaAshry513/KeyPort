# Local changes to sora-editor 0.24.4

Upstream: https://github.com/Rosemoe/sora-editor tag 0.24.4 (LGPL-2.1, see LICENSE).

- Phase 30a: vendored the `editor` module sources unchanged (tests removed), new build.gradle.kts for this repo. No behaviour change.
- Phase 30b: CodeEditor gets `LayoutFactory` + `setLayoutFactory()` and createLayout() uses it for the non-wordwrap case. That was the only edit inside Sora until the popup clamp below. Folding itself lives in app/src/main/kotlin/app/keyport/ide/FoldingLayout.kt (KeyPort-owned, extends LineBreakLayout).
- Completion popup horizontal clamp (2026-12-04, kp-popup-clamp): `EditorAutoCompletion.updateCompletionWindowPosition` clamps the popup with a 4dp inset on both sides instead of 0, so a follow-cursor card no longer ends flush with the screen edge in landscape with its right rounded corner off screen (frame side-right-land.png of run 47250352681, card right edge at x=2398 of 2400). The same method also logs one `popup-pos rawRight=... editorW=... clamped=... x=... w=... right=... margin=... inset=... flipped=...` line whenever the placement changes; the ACCEPT-SIDE-RIGHT QA row asserts the clamp from that line. A vendor bump that drops either change makes that row fail on a missing log line or an unclamped edge instead of passing silently.

- EditorKeyEventHandler.handlePrintingKey: a hardware letter typed over a ONE-character selection committed a NUL and lost the letter, because KeyCharacterMap.getDeadChar returns 0 for a pair that does not combine and the result was used without checking for 0. Now only a non-zero composed character replaces the typed one. Found by the bracket ENCLOSE row (probe run 47320375132: keydown z uni=122 sel=71-72, then commit cps=0).
- Fling rebound fix (2026-12-04, kp-gaps): `EditorAutoCompletion.onEditorScroll` re-anchors the completion window on a drag only while the window is showing, and `updateCompletionWindowPosition(false)` no longer scrolls the editor in its "caret row above the viewport" branch: it closes the window instead (the scrolling variant stays for `updateCompletionWindowPosition(true)`). Before, every drag step with the caret row above the viewport ran `getScroller().startScroll(...)` back to the caret row even with no window open, so a swipe or fling away from the caret line snapped to the caret row (Ln 6 = scroll offset 240). QA rows: GAP-FLING-MIDGLIDE (red on main, green on the fix build); a vendor bump that drops this makes the row fail.
- First-measure edit guard (2026-12-07, kp-insert-before-measure): `LineBreakLayout.afterInsert` and `afterDelete`
  index the per-line width records that the constructor and `reuse()` fill from an ASYNCHRONOUS measure, so an edit
  arriving before that measure had written a single record set index 0 of an empty `BlockIntList` and threw
  `ArrayIndexOutOfBoundsException: index = 0, length = 0`. Both hooks now remeasure from the current text when the
  record list is empty (`remeasureWhenNoRecords`, which bumps `reuseCount` so the in-flight measure aborts) instead of
  indexing records that do not exist. Pinned by
  `RtlScreenshotTest.aFreshDocumentTakesATypedCharacterAndAnEnterBeforeItsFirstMeasure` (red on the unguarded tree,
  build 47799808344's census named the duplicate() path through the same records) and by
  `RtlScreenshotTest.arabicTextSurvivesEditOps`. A vendor bump that drops this makes both red again.
- Per-view cursors (2026-12-10, kp-split-caret): `Content` owned exactly one `Cursor`, created lazily in
  `getCursor()` and handed to every editor that adopted the content, so a split editor showing one document in two
  views had one caret for both. R06-CURSOR measured it: after Ctrl+1 the character typed in the left pane landed on
  the caret the right pane had moved (`yleftxx` -> `yzleftxx` instead of `yleftxxz`), while the dumps show the left
  editor genuinely focused (s22l, focused="true" on the top pane). `Content` now holds a list of cursors: `newCursor()`
  attaches one, `releaseCursor()` detaches it, `getCursor()` still returns the first attached one for every existing
  caller, and each edit notifies every attached cursor once. `CodeEditor.setText` takes its own cursor and releases
  the old content's, `release()` detaches it, and `undo()`/`redo()` pass their own cursor so `UndoManager`
  memorizes the acting view's caret instead of the first cursor's. A single-view document behaves as before.
  Unproven until the split-caret branch runs a gate: a vendor bump that drops this makes R06-CURSOR red again.
