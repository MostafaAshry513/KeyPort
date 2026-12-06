# Mutation controls for the theme list check

Each patch breaks exactly one agreement and must turn exactly one assertion in `ThemeListTest` red. Apply it
to the branch head, run `./gradlew testDebugUnitTest --tests '*ThemeListTest*'`, expect a failure naming the
theme and the place, then `git checkout -- .`.

| Patch | Breaks | Must go red with |
|---|---|---|
| `theme-pal-missing.patch` | drops quietlight from `Pal.table` | "theme 'quietlight' has no row in Pal.table, so the chrome would silently render darcula" |
| `theme-no-asset.patch` | renames `assets/textmate/quietlight.json` | "theme 'quietlight' has no assets/textmate/quietlight.json" |
| `theme-dark-outside.patch` | adds monokai to `Syntax.darkThemes` | "darkThemes has 'monokai', which is not a theme" |
| `theme-dead-file.patch` | adds an `assets/textmate/monokai.json` | "assets/textmate/monokai.json exists but no list names 'monokai', so it is dead" |

A build that keeps the four lists in step passes the test and passes under every one of these, which is the
point: the control is what shows the test was reading the lists and not just running.
