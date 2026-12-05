# Architecture

KeyPort is a single-module native Android app written in Kotlin with Jetpack Compose for the shell UI. The editing surface is Sora Editor, a native `View`. There is no WebView and no Termux dependency at runtime.

This document describes the code on `main`.

## Overview

```
 hardware keyboard
        |
 MainActivity.dispatchKeyEvent   (global shortcuts, focus routing)
        |
        +--> Compose shell: tabs, file tree, palette, find bar, status
        |
        +--> Sora CodeEditor  <--  Syntax (TextMate grammars + themes)
        |          |            <--  PythonLanguage --> PythonRuntime --> completer.py (jedi, via Chaquopy)
        |          +--> EditOps (line commands)
        |
        +--> Workspace (project folder via Storage Access Framework)
        |
        +--> TerminalPane (terminal-view + own line editor) --> jsch SSH session
        |
        +--> RemoteFs (jsch SFTP) <-- SshVault (key + pinned host keys)
```

## Components

### MainActivity (`MainActivity.kt`)
Owns the app state: open documents, active tab, focus mode (editor, tree, palette, find bar, go-to-line, terminal), and the command list. It overrides `dispatchKeyEvent`, so shortcuts are resolved before any view handles the key, and the current focus mode decides where unhandled keys go. Open local files are restored on the next launch (remote tabs are not).

### Documents (`Doc.kt`)
A small model for an open buffer: name, URI or remote path, language scope, unsaved-changes flag, and the Sora `Content` object that keeps its own undo history while the tab is in the background.

### Sora Editor
[Sora Editor](https://github.com/Rosemoe/sora-editor) (`io.github.rosemoe:editor`, LGPL-2.1-or-later) provides the text widget: rendering, selection, undo, scrolling, word wrap and sticky scroll. KeyPort uses it as an unmodified library. `EditOps.kt` adds VS Code style line commands on top (comment toggle, move, duplicate, delete, indent, select next occurrence), each wrapped in a batch edit so it is one undo step.

### Syntax highlighting (`Syntax.kt`, `assets/textmate/`)
Highlighting uses `language-textmate` with TextMate grammars bundled as assets: Python, Kotlin, Java, JavaScript, JSON, XML, HTML, CSS, Markdown, shell, C, C++, Go, Rust, TypeScript, YAML, TOML, SQL and Dockerfile. Four themes are registered (darcula, ayu-dark, solarized_dark, quietlight). File extension maps to a grammar scope in `Syntax.kt`.

### Python completion (`PythonCompletion.kt`, `python/completer.py`)
[Chaquopy](https://chaquo.com/chaquopy/) embeds CPython 3.12 in the app and installs [jedi](https://github.com/davidhalter/jedi) at build time. `PythonRuntime` starts the interpreter on a background thread and warms jedi up. `PythonLanguage` wraps the TextMate language: on a completion request it calls `completer.complete(source, line, column, path)` and turns the result into Sora completion items. Until jedi is ready, or if it throws, completion falls back to Sora's plain word completion. Only `arm64-v8a` is built.

### Project tree (`Workspace.kt`)
A folder is opened with the Storage Access Framework (`Ctrl+Shift+O`), and `Workspace` lists documents through `DocumentsContract`, keeps a flattened tree, scans files off the main thread and uses `FuzzySearch` for quick open. Because the terminal and the path-based file operations work on real filesystem paths, KeyPort also declares `MANAGE_EXTERNAL_STORAGE` and asks once for All files access when a picked folder resolves to a path on shared storage. `AllFilesAccess.kt` decides when to ask and when to show the banner, `Environment.isExternalStorageManager()` reads the grant, and the settings screen opens through `ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION` for the package, falling back to `ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION`. Granted, KeyPort reads and writes across shared storage, not only inside the picked folder, while other apps' `Android/data` directories stay closed and Android blocks writes inside `/sdcard/Android`. Without the grant the picked folder is the only local scope, and the app's own settings and session files stay in its private storage.

### Terminal (`TerminalPane.kt`)
The display is Termux's `terminal-view` and terminal emulator library (Apache-2.0). KeyPort starts a local shell on a PTY: Termux's bash when this app may execute it, otherwise the bundled BusyBox `ash` shipped as `libbusybox.so` in the native library directory (applets symlinked into a private folder), otherwise the device `/system/bin/sh`, so no Termux app is required. `TerminalPane` provides a line editor and built-in commands (`ssh`, `key`, `forget`, `help`) and bridges the keyboard to a JSch shell channel. Ctrl+backtick moves focus between editor and terminal; Ctrl+J shows or hides the panel.

### SSH identity (`SshVault.kt`)
Login is key-only. The RSA 3072 private key is encrypted with AES-GCM using a non-exportable key in the Android Keystore, and stored in app-private preferences. The same class stores the last target and pinned host fingerprints per `host:port`. `HostPin` validates keys during the handshake, trusting on first use and refusing changed keys until `forget`.

### SFTP and remote editing (`RemoteFs.kt`)
`RemoteFs` opens an SFTP channel with JSch using the same key and pinned host key as the terminal. It supports list, read, write, create, rename, delete, mtime checks and path canonicalisation. `GitRemote` runs Git commands over the same SSH session. Reads over 2 MB are refused. All calls block and run off the main thread. Remote files open as normal tabs and save back over SFTP.

## Language tools and current gaps

`LspClient` implements JSON-RPC framing, initialization, document synchronization, hover, completion parsing and diagnostics notifications. The app starts an embedded pylsp server and exposes Python hover, definition, references, rename, document symbols, signature help and formatting requests. General LSP completion popup integration and cross-language/workspace-wide edits remain in progress. `Diagnostics` runs pyflakes for Python, checks JSON syntax and simple bracket balance. Snippets and Markdown preview are implemented with `SnippetEngine` and `MarkdownRenderer`/`MdPreview`/`MdPreviewView`. Hot exit restores unsaved local and untitled tabs; remote buffers are not persisted. Settings are edited in a `settings.json` tab and applied when saved; non-Python outlines use lightweight language heuristics, while Python uses pylsp. File I/O detects and preserves BOM, UTF-16 and Windows-1252 encodings, normalizes line endings in the editor and restores them on save, and refuses likely binary files.

## Build

Gradle with the Android Gradle plugin, Kotlin, Compose and Chaquopy. CI builds a debug APK on every push using JDK 17 and Python 3.12 (Chaquopy needs a matching Python on the build machine). See the README for local build steps.
