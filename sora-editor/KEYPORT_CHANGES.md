# Local changes to sora-editor 0.24.4

Upstream: https://github.com/Rosemoe/sora-editor tag 0.24.4 (LGPL-2.1, see LICENSE).

- Phase 30a: vendored the `editor` module sources unchanged (tests removed), new build.gradle.kts for this repo. No behaviour change.
- Phase 30b: CodeEditor gets `LayoutFactory` + `setLayoutFactory()` and createLayout() uses it for the non-wordwrap case. That was the only edit inside Sora until the popup clamp below. Folding itself lives in app/src/main/kotlin/app/keyport/ide/FoldingLayout.kt (KeyPort-owned, extends LineBreakLayout).
- Completion popup horizontal clamp (2026-12-04, kp-popup-clamp): `EditorAutoCompletion.updateCompletionWindowPosition` clamps the popup with a 4dp inset on both sides instead of 0, so a follow-cursor card no longer ends flush with the screen edge in landscape with its right rounded corner off screen (frame side-right-land.png of run 47250352681, card right edge at x=2398 of 2400). The same method also logs one `popup-pos rawRight=... editorW=... clamped=... x=... w=... right=... margin=... inset=... flipped=...` line whenever the placement changes; the ACCEPT-SIDE-RIGHT QA row asserts the clamp from that line. A vendor bump that drops either change makes that row fail on a missing log line or an unclamped edge instead of passing silently.

- EditorKeyEventHandler.handlePrintingKey: a hardware letter typed over a ONE-character selection committed a NUL and lost the letter, because KeyCharacterMap.getDeadChar returns 0 for a pair that does not combine and the result was used without checking for 0. Now only a non-zero composed character replaces the typed one. Found by the bracket ENCLOSE row (probe run 47320375132: keydown z uni=122 sel=71-72, then commit cps=0).
