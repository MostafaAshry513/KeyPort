# Grammar load probe (for QA)

Tests what the app's syntax highlighting actually does when the textmate index is wrong, using the
real loader: `language-textmate` 0.24.4 (the version the app's BOM pins), real tm4e, real joni.

## Why not a Gradle/JUnit test

The interesting cases need a *broken* assets tree, and the shipped tree must stay valid. So this is a
standalone tool: it copies `app/src/main/assets`, breaks the copy in one of two ways, and runs the
loader against each copy. Nothing under `app/` is touched.

## Requirements

- JDK 17 or newer. The language-textmate classes are Java 17 bytecode; JDK 11 dies with
  `UnsupportedClassVersionError: class file major version 61`.
- kotlinc 1.9+ (`KOTLINC=/path/to/kotlinc` if not on PATH).
- `curl`, `unzip`, `python3`. No Gradle, no Android SDK, no emulator.
- Network on first run: `run.sh` fetches four artifacts from Maven Central into `./work`
  (language-textmate AAR 270 KB, gson, joni, jcodings).

## Run

    ./run.sh /path/to/KeyPort

It prints four sections and ends each with `scopes lost: N of M`.

1. shipped tree, `textmate/languages.json` (markdown + the built-in languages)
2. shipped tree, `textmate/languages-extra.json` (the 14 extra grammars)
3. broken tree A: an index entry whose grammar file was deleted
4. broken tree B: an index entry whose declared `scopeName` disagrees with the grammar file

Read `scopes lost` as the headline, but read the per-scope lines too: a scope can be **registered and
still broken**. That is the failure mode that shipped in the old YAML family, where the grammar loaded
fine and threw `ClassCastException: String cannot be cast to IRawRule` on the first real tokenize.
A registration-only check passes that bug.

## Results on the dev-E four-patch tree (what "correct" looks like today)

    clean, languages.json        scopes lost: 0 of 10
    clean, languages-extra.json  scopes lost: 0 of 9
    broken tree A (missing file) scopes lost: 9 of 9   <- every extra grammar dies
    broken tree B (scope name)   scopes lost: 3 of 9   <- yaml survives, toml/sql/dockerfile die

The two broken cases are the reason for the index-hardening work: `GrammarRegistry.loadGrammars(List)`
is one stream (`GrammarRegistry.java:172-174`), so the first entry that throws ends the stream and
everything after it never loads. A missing file throws inside `LanguageDefinitionReader` while parsing
the index, so nothing loads at all.

## Files

- `GrammarLoadProbe.kt` - the probe. Usage: `GrammarLoadProbeKt <assetsRoot> <indexPath> <scope>...`.
  It installs its own `FileProviderRegistry` file provider rooted at `<assetsRoot>`, so it reads the
  tree you point it at instead of the JVM working directory.
- `LoggerStub.kt` - `io.github.rosemoe.sora.util.Logger` without `android.util.Log`.
- `AndroidStub.kt` - `android.os.Build.VERSION.SDK_INT`.
- `run.sh` - downloads, compiles, runs the four sections.
- `make-broken-trees.sh` - builds the two broken copies from a repo root.

## Notes

- markdown is in `languages.json`, not `languages-extra.json`. Probing markdown against the extra index
  reports it MISSING, which is correct and not a bug.
- The AAR's `classes.jar` carries `META-INF/*.kotlin_module` entries that kotlinc 1.9 refuses; `run.sh`
  strips `META-INF` before compiling against it. Keep that step if you rebuild the jar by hand.
- If the app's `editor-bom` moves past 0.24.4, change the version in `run.sh` to match, or the probe
  will be testing a different loader than the app ships.
