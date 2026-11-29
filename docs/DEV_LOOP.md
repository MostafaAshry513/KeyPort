# Local dev loop (no emulator)

Logic tests and JVM screenshots run in one Gradle command. Robolectric renders the real Sora editor
(`KpEditor` with `FoldingLayout`, gutter, fold chips, breakpoint dots) with native graphics.

```
gradle :app:testDebugUnitTest
```

Add `-x :app:installDebugPythonRequirements` on a machine without Python 3.12 (the Chaquopy pip step).
Add `--tests "*EditorScreenshotTest*"` to run only the screenshots (about a minute cold, faster after).

- Unit tests: `app/src/test/kotlin/app/keyport/ide/` (`FoldStateTest`, `PureLogicTest`). Pure logic goes in
  Android-free classes (`FoldState`, `FindField`, `Pdb`, `ScrollMath`) so it can be tested on the JVM.
- Screenshots: `EditorScreenshotTest` writes PNGs to `app/build/screenshots/`. Qualifiers in `@Config` set the size
  (default `w802dp-h360dp-land-xhdpi`, a 1604x720 landscape phone). Open the PNGs and look at them.
- Not covered: the Compose chrome (tab bar, find bar, palette, status line) lives inside `MainActivity`, so it is
  checked by the CI emulator QA until it moves into standalone composables.
