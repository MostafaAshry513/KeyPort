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

## Tests that run git for real

`GitStageBlameTest` builds throwaway repositories in the temp dir and runs the real `git` binary, because the code
under test (`GitRemote`) shells out to git: a mock would assert the commands we think we send, not what git does with
them. Keep it that way. The CI runner (ubuntu-latest) has git on `PATH`, so nothing here needs Robolectric.

Two git behaviours behind bugs that shipped as "the feature is silently empty", both now covered by tests:

- `git branch --format` does not expand `%x1f`. `git branch -a --format='%(HEAD)%x1f%(refname:short)'` prints the
  literal four characters `%x1f`, so splitting on 0x1F gives one field and `GitParse.parseBranches` returns zero
  branches, with no error. Use `for-each-ref --format='%(HEAD)%1f%(refname:short)'`, where `%1f` is a real 0x1F.
- A patch handed to `git apply` must end with a newline. `printf '%s' "$patch" | git apply --cached -` drops the
  trailing newline and git answers "patch fragment without header" or "corrupt patch". The patch strings built in
  `GitPatch` and fed by `GitRemote.applyToIndex` carry their own trailing `\n` for that reason.
