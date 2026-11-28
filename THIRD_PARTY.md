# Third-party notices

- Sora Editor (LGPL-2.1): https://github.com/Rosemoe/sora-editor, used as a library.
- TextMate grammars for Java, Kotlin, Python, XML, HTML, JavaScript, Markdown and the editor themes (darcula, ayu-dark, solarized_dark, quietlight) come from the Sora Editor sample app assets (https://github.com/Rosemoe/sora-editor/tree/main/app/src/main/assets/textmate), each under its own upstream license (mostly MIT, from VS Code and TextMate bundles).
- Shell, JSON and CSS grammars and language configurations are from VS Code (MIT): https://github.com/microsoft/vscode/tree/main/extensions
- Extra TextMate grammars (C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile) in app/src/main/assets/textmate/languages-extra/ come from VS Code and upstream projects, each with its LICENSE file next to the grammar; sources are listed in languages-extra/index.json. Dockerfile grammar derives from moby (Apache-2.0, see NOTICE there).
- Sora Editor (LGPL-2.1-or-later): linked as an unmodified library from Maven Central. You may replace it with a modified version; the app's own source is MIT and public, so relinking is possible by rebuilding. Source: https://github.com/Rosemoe/sora-editor
- Eclipse tm4e (EPL-2.0), TextMate engine used by Sora's language-textmate module: https://github.com/eclipse-tm4e/tm4e
- Termux terminal-emulator and terminal-view (Apache-2.0, derived from jackpal Android-Terminal-Emulator): https://github.com/termux/termux-app (the rest of termux-app is GPLv3 and is not used).
- mwiede JSch fork (BSD-3-Clause style, plus JZlib BSD): https://github.com/mwiede/jsch
- Chaquopy (MIT), the embedded Python runtime: https://chaquo.com/chaquopy/
- jedi and parso (MIT) for Python completion; pyflakes (MIT) for Python diagnostics.
