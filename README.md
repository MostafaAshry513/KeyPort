# KeyPort

A native Android IDE for people who code with a hardware keyboard.

KeyPort is under active development. It is usable for editing, but expect rough edges and missing features. No stable release yet; the builds on the Releases page are debug builds.

## What it is

- **Native.** A real Android app on top of [Sora Editor](https://github.com/Rosemoe/sora-editor). No WebView, no browser-based editor.
- **Keyboard-first.** Everything you do often has a shortcut, and shortcuts work from any focus. Quick open, command palette, find, tree navigation and the terminal can all be driven without touching the screen.
- **Terminal, SSH and SFTP.** A built-in terminal connects to your server with key-based SSH. A remote file browser opens and saves files over SFTP. The SSH private key is encrypted with a key held in the Android Keystore.
- **Python completion.** Context-aware completion for Python using [jedi](https://github.com/davidhalter/jedi), embedded with [Chaquopy](https://chaquo.com/chaquopy/).
- **TextMate highlighting.** Python, Kotlin, Java, JavaScript, JSON, XML, HTML, CSS, Markdown and shell, with four themes (darcula, ayu-dark, solarized_dark, quietlight).

## Screenshots

Screenshots are not added yet. Planned:

1. `docs/img/editor.png`: the editor with tabs, file tree and Python completion popup open.
2. `docs/img/palette.png`: the command palette (`Ctrl+Shift+P`) with a filtered list.
3. `docs/img/terminal.png`: the terminal connected to a server over SSH.
4. `docs/img/sftp.png`: the remote file browser (`Ctrl+Shift+R`).

## Install

Requirements: an Android 8.0 (API 26) or newer device with an arm64 processor (arm64-v8a only for now), and a hardware keyboard for the best experience.

1. Open the [Releases page](https://github.com/MostafaAshry513/KeyPort/releases) on your phone.
2. Download `KeyPort-debug.apk` from the latest release.
3. Open the file. Android will ask you to allow installs from your browser or file manager. Allow it for this install.
4. Launch KeyPort.

These are debug-signed builds, not Play Store builds. Updates are installed manually over the previous version.

## Build from source

Requirements: JDK 17, Python 3.12 on your `PATH` (Chaquopy needs it at build time), the Android SDK (platform 35), and Gradle 8.9 (the CI uses this version).

```sh
git clone https://github.com/MostafaAshry513/KeyPort.git
cd KeyPort
gradle :app:assembleDebug
```

The APK is written to `app/build/outputs/apk/debug/`. Install it with `adb install -r app/build/outputs/apk/debug/*.apk`.

The first build downloads dependencies, including jedi through pip, so it needs network access.

## Using the terminal and SFTP

1. Press Ctrl and the backtick key to open the terminal.
2. Run `key`. KeyPort generates an SSH key on first use, copies the public key and prints it.
3. Add that public key to `~/.ssh/authorized_keys` on your server.
4. Run `ssh user@host` (or `ssh user@host:port`). The server's host key is pinned on first connection. If it changes later, KeyPort refuses to connect until you run `forget`.
5. Press `Ctrl+Shift+R` to browse and open files on the server over SFTP.

Only key-based login is supported. Password login is not.

## Keyboard shortcuts

The full list, including find/replace, tree and terminal keys, is in [docs/KEYMAP.md](docs/KEYMAP.md). The most used:

| Keys | Action |
| --- | --- |
| Ctrl+P | Quick open file |
| Ctrl+Shift+P | Command palette |
| Ctrl+O / Ctrl+Shift+O | Open file / open folder |
| Ctrl+N | New file |
| Ctrl+S / Ctrl+Shift+S | Save / save as |
| Ctrl+W | Close tab (press twice to discard unsaved changes) |
| Ctrl+Tab / Ctrl+Shift+Tab | Next / previous tab |
| Alt+1 .. Alt+9 | Jump to tab |
| Ctrl+B | Show / hide file tree |
| Ctrl+Shift+E | Focus file tree |
| Ctrl+F / Ctrl+H | Find / replace |
| Ctrl+Shift+F | Find in files |
| Ctrl+G | Go to line |
| Ctrl+/ | Toggle line comment |
| Ctrl+D | Select next occurrence |
| Ctrl+L | Select line |
| Ctrl+Shift+K | Delete line |
| Alt+Up / Alt+Down | Move line up / down |
| Shift+Alt+Up / Shift+Alt+Down | Duplicate line |
| Ctrl+] / Ctrl+[ | Indent / outdent |
| Ctrl+= / Ctrl+- | Zoom in / out |
| Alt+Z | Toggle word wrap |
| Ctrl+Alt+T | Cycle theme |
| Ctrl+` | Show / hide terminal |
| Ctrl+Shift+R | Browse server files (SFTP) |

## Roadmap

Done:

- Tabs, file tree, quick open, find and replace, go to line
- TextMate highlighting and themes
- Python completion (jedi)
- Terminal with SSH, key-based login and host key pinning
- Remote files over SFTP
- Command palette, find in files, line editing commands, word wrap and zoom

In progress or planned, in no firm order:

- Language Server Protocol client, for completion and diagnostics beyond Python
- Inline Python and JSON diagnostics, plus structural bracket checks
- Remote Git status, diff, commit, pull, push and log commands over SSH
- Remote quick-open and grep
- Optional autosave for local files on app focus loss
- Markdown and snippet support
- More languages and fuzzy matching improvements
- Release-signed builds
- Automated tests

## Architecture

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Contributing

Issues and pull requests are welcome. Because the project changes quickly, open an issue before starting a large change.

## Third-party software

See [THIRD_PARTY.md](THIRD_PARTY.md).

## License

KeyPort source is licensed under the MIT License in [LICENSE](LICENSE). Third-party components remain under their own licenses; see [THIRD_PARTY.md](THIRD_PARTY.md).
