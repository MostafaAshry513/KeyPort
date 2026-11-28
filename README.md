# KeyPort

KeyPort: a keyboard-first native Android IDE. Work in progress.

Step 1 (this commit): a native editor (Sora Editor) inside a Jetpack Compose app. `Ctrl+O` opens a file, `Ctrl+S` saves it (`Ctrl+Shift+S` save as). The APK is built by GitHub Actions (Actions tab, latest run, artifact `KeyPort-debug-apk`).

No Termux, no WebView. Built on [Sora Editor](https://github.com/Rosemoe/sora-editor) (LGPL-2.1).
