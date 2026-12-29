# Third-party notices

- Sora Editor (LGPL-2.1): https://github.com/Rosemoe/sora-editor, used as a library.
- TextMate grammars for Java, Kotlin, Python, XML, HTML, JavaScript, Markdown and the editor themes (darcula, ayu-dark, solarized_dark, quietlight) come from the Sora Editor sample app assets (https://github.com/Rosemoe/sora-editor/tree/main/app/src/main/assets/textmate), each under its own upstream license (mostly MIT, from VS Code and TextMate bundles).
- Shell, JSON and CSS grammars and language configurations are from VS Code (MIT): https://github.com/microsoft/vscode/tree/main/extensions
- Extra TextMate grammars (C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile, Lua, Diff, Dart, LaTeX, PowerShell, C#, Swift) in app/src/main/assets/textmate/languages-extra/ come from VS Code and upstream projects, each with its LICENSE file next to the grammar; sources are listed in languages-extra/index.json. Dockerfile grammar derives from moby (Apache-2.0, see NOTICE there). The Lua grammar is microsoft/vscode extensions/lua/syntaxes/lua.tmLanguage.json, MIT, vendored unmodified. The six bundled on 2026-12-29 - diff, dart, LaTeX, powershell, C# and swift - are microsoft/vscode at commit ad79150669ec7bdb26575cddb46783b9c3595d87, from extensions/{diff,dart,latex,powershell,csharp,swift}/syntaxes/, MIT, copied unmodified; each directory carries vscode's LICENSE and languages-extra/index.json records the path it came from. LaTeX's ten includes of grammars this tree does not ship are in tools/qa/grammar_include_baseline.txt as debt.
- Sora Editor 0.24.4 (LGPL-2.1-or-later): vendored in this repository as the Gradle module sora-editor/ (upstream tag 0.24.4, https://github.com/Rosemoe/sora-editor). The module stays under LGPL-2.1 (see sora-editor/LICENSE); local changes are listed in sora-editor/KEYPORT_CHANGES.md. The rest of the app is MIT and is built against it through its public API; being fully open source, relinking against a modified Sora is possible by rebuilding. KeyPort plans to replace Sora parts with its own code over time (docs/SORA_FORK.md).
- Eclipse tm4e (EPL-2.0), TextMate engine used by Sora's language-textmate module: https://github.com/eclipse-tm4e/tm4e
- Termux terminal-emulator and terminal-view (Apache-2.0, derived from jackpal Android-Terminal-Emulator): https://github.com/termux/termux-app (the rest of termux-app is GPLv3 and is not used).
- mwiede JSch fork (BSD-3-Clause style, plus JZlib BSD): https://github.com/mwiede/jsch
- Chaquopy (MIT), the embedded Python runtime: https://chaquo.com/chaquopy/
- jedi and parso (MIT) for Python completion; pyflakes (MIT) for Python diagnostics.
- JetBrains Mono Regular (SIL Open Font License 1.1): bundled in app/src/main/assets/fonts/ with its OFL.txt, used for the editor and terminal. https://github.com/JetBrains/JetBrainsMono
- BusyBox 1.36.1 (GPL-2.0), Android build from osm0sis/android-busybox-ndk (https://github.com/Magisk-Modules-Repo/busybox-ndk, source: https://busybox.net/), unmodified, shipped as app/src/main/jniLibs/<abi>/libbusybox.so and run as a separate process for the local terminal (ash, ls, clear, vi ...). It is not linked into the app.

BusyBox ABI binaries: all three come from the same release (BusyBox 1.36.1-osm0sis, 2023-05-25), file busybox-<arch> in https://github.com/Magisk-Modules-Repo/busybox-ndk (raw/master).
- arm64-v8a: busybox-arm64, sha256 c629fce4b0dd3ba9775f851d0941e74582115f423258d3a79800f2bd11d30f5c (ELF 64-bit ARM aarch64, static)
- armeabi-v7a: busybox-arm, sha256 66436dc1e97d22886ed2d35bd69a9cb82bb0fdba4e4267c5184cee1d39a2f5f4 (ELF 32-bit ARM EABI5, static), added for 32-bit phones

## Dangling grammar includes, and what the loader does with them

Read on 2026-12-28 against the version this app resolves: **language-textmate 0.24.4**, pinned by
`io.github.rosemoe:editor-bom:0.24.4` in `app/build.gradle.kts`. That artifact is a binary dependency, not vendored, so
the source read is the upstream tag `0.24.4` of https://github.com/Rosemoe/sora-editor (module `language-textmate`,
which embeds tm4e).

**Answer: an external include that resolves to nothing is skipped, never substituted.** Nothing receives the missing
grammar's scope name, so no range of text takes a wrong colour.

The path, with the line ranges as read:

| file | lines | what it decides |
| --- | --- | --- |
| `.../internal/grammar/dependencies/IncludeReference.java` | 36-48 | a bare scope name is `TopLevelReference` (:43), `scope#rule` is `TopLevelRepositoryReference` (:46-48), `#rule` is `RelativeReference` (:44) |
| `.../internal/grammar/Grammar.java` | 224-237 | `getExternalGrammar` asks the repository (:229) and returns null when it has no such grammar (:236). No throw, no placeholder |
| `.../internal/registry/SyncRegistry.java` | 69-79 | `lookup` is a map read plus a qualified-name fallback; null when absent |
| `.../internal/rule/RuleFactory.java` | 145-248 | asks for the external grammar (:181), compiles it when present (:183-198), otherwise logs `CANNOT find grammar for scopeName [...]` (:199-202), leaves the rule id null so the pattern is skipped (:209), and marks the rule `hasMissingPatterns` because fewer patterns compiled than were listed (:247) |
| `.../internal/rule/RuleFactory.java` | 222-241 | a pattern whose rule is an `IncludeOnlyRule`, `BeginEndRule` or `BeginWhileRule` with `hasMissingPatterns` and no patterns left is **dropped from its parent** |

Two consequences, and neither is a wrong colour:

1. the inner highlighting the missing grammar would have added is absent - a fenced ```lua block in markdown is one flat
   code block instead of Lua;
2. when the dangling include was the rule's only pattern, the rule itself disappears, so the region loses the scope name
   that rule carried (a ```lua fence loses `meta.embedded.block.lua` and falls back to the enclosing fenced-code scope).

There is **no size cost**: the missing grammars are not shipped at all. The log line appears once per rule, when that
rule is first reached, and rule ids are cached.

### The census, and its definition

Counting the grammar files the two index files register, resolving the scope part of `scope#rule` against the set of
registered scope names, and walking every `include` entry in each file: **6907 include entries, 275 external, 48
unresolved (grammar, target) pairs** across six grammars - markdown 44 (30 distinct targets), cpp 7, ruby 5, c 4,
scss 1, groovy 1. Forty of those sit in rules whose every pattern dangles, so those rules are dropped; sixteen keep at
least one other pattern and lose only an alternative.

The two the language work introduced are `source.css.scss -> source.sassdoc` and `source.groovy -> text.html.javadoc`;
both are named in `tools/qa/grammar_include_baseline.txt` so they read as debt rather than dissolving into a count.
Neither is fixable by registering anything: the target grammars would have to be added to the tree.

An earlier count of 43 across the same six grammars was made on `a39ba1a0` under a different resolution model and does
not reconcile with its own per-grammar list, which sums to 49. The numbers above replace it.

`tools/qa/grammar_include_check.py` holds this: a new dangling pair reds, a baseline pair that starts resolving reds, and
the scan asserts its own population (6907 entries, 275 external) so a scan that read nothing fails instead of passing.
The unmeasured case is the visible one - a ```lua fence in markdown on a device would show the missing inner colour.
