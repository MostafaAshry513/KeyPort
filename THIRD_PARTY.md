# Third-party notices

- Sora Editor (LGPL-2.1): https://github.com/Rosemoe/sora-editor, used as a library.
- TextMate grammars for Java, Kotlin, Python, XML, HTML, JavaScript, Markdown and the editor themes (darcula, ayu-dark, solarized_dark, quietlight) come from the Sora Editor sample app assets (https://github.com/Rosemoe/sora-editor/tree/main/app/src/main/assets/textmate), each under its own upstream license (mostly MIT, from VS Code and TextMate bundles).
- Shell, JSON and CSS grammars and language configurations are from VS Code (MIT): https://github.com/microsoft/vscode/tree/main/extensions
- Extra TextMate grammars (C, C++, Go, Rust, TypeScript, TOML, SQL, Dockerfile) in app/src/main/assets/textmate/languages-extra/ come from VS Code and upstream projects, each with its LICENSE file next to the grammar; sources are listed in languages-extra/index.json. Dockerfile grammar derives from moby (Apache-2.0, see NOTICE there).
- The YAML grammar (app/src/main/assets/textmate/languages-extra/yaml/yaml.tmLanguage.json) is KeyPort's own work, written for this project and not derived from any third-party grammar, so it carries no LICENSE file and its entry in languages-extra/index.json records that. The earlier RedCMD/VS Code YAML family was removed because its regular expressions do not compile under joni (variable-length look-behind), which broke every .yaml and .yml file.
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
