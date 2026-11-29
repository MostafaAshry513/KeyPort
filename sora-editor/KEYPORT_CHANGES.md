# Local changes to sora-editor 0.24.4

Upstream: https://github.com/Rosemoe/sora-editor tag 0.24.4 (LGPL-2.1, see LICENSE).

- Phase 30a: vendored the `editor` module sources unchanged (tests removed), new build.gradle.kts for this repo. No behaviour change.
- Phase 30b: CodeEditor gets `LayoutFactory` + `setLayoutFactory()` and createLayout() uses it for the non-wordwrap case. That is the only edit inside Sora. Folding itself lives in app/src/main/kotlin/app/keyport/ide/FoldingLayout.kt (KeyPort-owned, extends LineBreakLayout).
