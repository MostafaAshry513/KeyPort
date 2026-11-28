# KeyPort roadmap

Goal: a keyboard-first native Android editor that is close to VS Code for daily work on a VPS, driven from a phone with a Bluetooth keyboard.
The whole project is worth 100 points. Every step has a weight and written acceptance criteria.

## What "close to VS Code" means here

VS Code daily use rests on a few areas: editing (multi-cursor, find/replace, snippets, folding), navigation (quick open, palette, outline, go to definition), project (tree, search, tasks), language intelligence (completion, diagnostics, rename), source control, an integrated terminal, remote development, and customization (settings, keybindings). KeyPort covers each area in a form that fits a phone: everything reachable by keyboard, no mouse needed, work happens on the VPS over SSH. Not planned: extensions marketplace, a full debugger UI, Live Share, notebooks, AI chat. Real debugging is reduced to running pdb in the terminal (R14).

## The rule for counting progress

A step counts toward the bar only when it is **Verified**. QA must have tested:
1. the new feature on its own against its acceptance criteria below, and
2. the new feature together with every feature delivered before it (the regression suite), with no regressions, crashes or conflicts.
Built-but-untested steps appear in the "Built" number, never in the progress bar. If a later release breaks a verified step, that step loses its mark until QA re-runs it.
A step is not Verified by code review or by "it compiles". It needs a run on an emulator or a real device, with logcat checked for crashes.

## Regression suite

Run before marking any step Verified. Items map to the steps above.

1. Start, no crash, editor renders, hardware keys reach the editor (F01, F21).
2. Open, edit, save a local file in UTF-8 and CRLF; tabs; restore after kill (F01, F19, F20).
3. Folder tree, Ctrl+P, find, replace, go to line (F03, F04).
4. Command palette runs every listed command; settings.json applies (F08, F17).
5. Terminal: `key`, `ssh` to a test server (never the user's VPS), typing, Ctrl+C, resize, hide/show (F06).
6. SFTP browse, open, edit, save, conflict warning; remote grep (F07, F09).
7. Python tab: colours, jedi completion, diagnostics, hover, outline, snippet (F05, F11, F14, F15).
8. Markdown preview, other-language colours, Git panel on a test repo (F12, F13, F16).
9. Rotate, background, return, low memory: no data loss (F20).
10. Steps added later append their own smoke test here.

## Weights

The weights reflect user value and effort: terminal and SSH are the reason the app exists (5), editing safety and remote work are next, and long-tail features weigh 1 to 2. Weights sum to 100. "Built" is the release that first contained the step. "Verified" is filled by the operator from a QA report (date and run id), never by the developer.

| ID | Step | Weight | Built | Verified |
|---|---|---|---|---|
| F01 | Native editor, tabs, open/save via SAF | 4 | v0.1 | - |
| F02 | Syntax highlighting, 4 themes | 3 | v0.2 | - |
| F03 | File tree, quick open (fuzzy) | 4 | v0.3 | - |
| F04 | Find / replace / go to line | 3 | v0.4 | - |
| F05 | Python completion (jedi) | 3 | v0.5 | - |
| F06 | Terminal + SSH key login, pinned host key | 5 | v0.6 | - |
| F07 | SFTP browse / edit / save remote files | 4 | v0.8 | - |
| F08 | Command palette | 3 | v0.7 | - |
| F09 | Find in files (local) and grep on server | 3 | v0.10 | - |
| F10 | Line commands, Ctrl+D, wrap, zoom | 3 | v0.9 | - |
| F11 | Diagnostics (pyflakes, JSON, brackets) + Problems list | 3 | v0.10 | - |
| F12 | Git on the VPS: status, diff, commit, pull, push, log | 3 | v0.10 | - |
| F13 | Extra language grammars | 2 | v0.10 | - |
| F14 | Python LSP: hover, definition, references, rename, outline, format | 4 | v0.14 | - |
| F15 | Snippets with tab stops | 2 | v0.11 | - |
| F16 | Markdown preview | 2 | v0.11 | - |
| F17 | settings.json tab with live apply | 2 | v0.15 | - |
| F18 | Bracket jump, outline for all languages | 2 | v0.15 | - |
| F19 | Encoding and CRLF safety | 3 | v0.16 | - |
| F20 | Hot exit, session restore, autosave | 2 | v0.12 | - |
| F21 | Emulator build (x86_64) and logcat hooks | 1 | v0.17 | - |
| F22 | CI, release flow, license, docs | 4 | v0.11 | - |
| R01 | Large file policy and remote encoding | 2 | - | - |
| R02 | LSP completion popup and signature help | 3 | - | - |
| R03 | Local tree file operations, recent files and folders | 2 | - | - |
| R04 | Remote folder in sidebar tree with create / rename / delete | 2 | - | - |
| R05 | Multiple terminals, selection, search, auto reconnect | 2 | - | - |
| R06 | Split editor (side by side) | 3 | - | - |
| R07 | Multi-cursor | 3 | - | - |
| R08 | Keymap dispatcher and user keybindings.json | 3 | - | - |
| R09 | Replace in files, regex search | 2 | - | - |
| R10 | Tasks and run configs | 2 | - | - |
| R11 | Git depth: stage/unstage, gutter marks, blame, branches | 3 | - | - |
| R12 | LSP for TypeScript, Go, Kotlin over SSH | 2 | - | - |
| R13 | Code folding and breadcrumbs | 1 | - | - |
| R14 | Debugging basics | 1 | - | - |
| R15 | Arabic text, RTL, IME, tablet and foldable layout | 1 | - | - |
| R16 | Performance and stability pass | 1 | - | - |
| R17 | Final acceptance | 2 | - | - |

`python3 tools/progress.py` recomputes PROGRESS.md from this table.

## Order of the remaining steps

R01, R02, R03, R04, R05, R06, R07, R08, R09, R10, R11, R12, R13, R14, R15, R16, R17.
Reasons: R01 closes a data-safety gap. R02 to R05 are the most used daily features still missing. R06 and R07 change the editor core, so they come after the basics are verified. R08 (keymap refactor) comes after most shortcuts exist so it can be regression-tested once. R09 to R14 round out project, git and language support. R15 to R17 harden and hand over.
Each step is small enough to test alone. The loop for every step: build, QA tests it alone, QA runs the regression suite, the operator marks it Verified and refreshes PROGRESS.md, then the next step starts.

## Step specifications

### F01 Native editor, tabs, open/save via SAF (4 points)
Acceptance:
- Open a file with Ctrl+O, edit, Ctrl+S saves to the same file (re-open shows changes)
- Ctrl+N new tab, Ctrl+W closes, dirty tab needs a second Ctrl+W to discard
- Ctrl+Tab / Alt+1..9 switch tabs; closing the last tab leaves an empty tab

### F02 Syntax highlighting, 4 themes (3 points)
Acceptance:
- Python, Kotlin, Java, JS, JSON, XML, HTML, CSS, Markdown, Shell are coloured
- Ctrl+Alt+T cycles 4 themes and the choice survives restart

### F03 File tree, quick open (fuzzy) (4 points)
Acceptance:
- Ctrl+Shift+O picks a folder; Ctrl+B shows tree; arrows/Enter expand and open
- Ctrl+P finds a file by fuzzy name in a 5000-file folder in under 1 s

### F04 Find / replace / go to line (3 points)
Acceptance:
- Ctrl+F highlights matches, Enter/Shift+Enter move; Alt+C case, Alt+R regex
- Ctrl+H replace one and Ctrl+Enter replace all; one Ctrl+Z undoes the replace-all
- Ctrl+G jumps to a line number

### F05 Python completion (jedi) (3 points)
Acceptance:
- Typing `os.pa` in a .py tab offers path completions within 2 s of the runtime being ready
- No crash if the runtime is still starting

### F06 Terminal + SSH key login, pinned host key (5 points)
Acceptance:
- `key` prints and copies a public key; the private key never appears in logs or UI
- `ssh user@host` with the key opens a shell; typing, Ctrl+C, arrows, vim/htop render
- A changed host key refuses to connect until `forget`
- Ctrl+J hides/shows the panel without dropping the session; rotation keeps it

### F07 SFTP browse / edit / save remote files (4 points)
Acceptance:
- Ctrl+Shift+R lists a server folder; Enter opens a file in a tab
- Ctrl+S uploads; if the server copy changed since open, a warning needs a second Ctrl+S
- Files over 2 MB are refused with a message

### F08 Command palette (3 points)
Acceptance:
- Ctrl+Shift+P fuzzy-matches commands and shows their shortcuts; Enter runs; Esc closes
- Every command listed actually runs (smoke-run each once)

### F09 Find in files (local) and grep on server (3 points)
Acceptance:
- Ctrl+Shift+F searches the open folder, Enter on a hit opens at the right line
- Alt+G greps the server folder; hits open the remote file at the line

### F10 Line commands, Ctrl+D, wrap, zoom (3 points)
Acceptance:
- Ctrl+/ comment toggle, Alt+Up/Down move, Shift+Alt+Up/Down duplicate, Ctrl+Shift+K delete, Ctrl+]/[ indent
- Ctrl+D select next occurrence, Ctrl+L select line, Alt+Z wrap, Ctrl+=/- zoom (kept after restart)
- Each edit is one undo step

### F11 Diagnostics (pyflakes, JSON, brackets) + Problems list (3 points)
Acceptance:
- A syntax error in .py shows a red squiggle within 2 s and in the status bar count
- Ctrl+Shift+M lists problems; Enter jumps to the line
- Fixing the error clears the squiggle

### F12 Git on the VPS: status, diff, commit, pull, push, log (3 points)
Acceptance:
- Ctrl+Shift+G shows branch and changed files for the browsed server folder; Enter shows the diff
- Commit, pull, push, log commands show their output in a tab

### F13 Extra language grammars (2 points)
Acceptance:
- C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile files are coloured (visual check per language)

### F14 Python LSP: hover, definition, references, rename, outline, format (4 points)
Acceptance:
- Alt+H hover shows docs; F12 jumps to a definition in the same file; Shift+F12 lists references
- F2 renames a local symbol; Alt+O lists symbols; Alt+Shift+F formats (black)
- First request after app start works (server warm-up) and a dead server restarts

### F15 Snippets with tab stops (2 points)
Acceptance:
- `def`+Tab expands; Tab/Shift+Tab move between stops; Esc ends the session
- Switching tab or closing cancels the session

### F16 Markdown preview (2 points)
Acceptance:
- Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns

### F17 settings.json tab with live apply (2 points)
Acceptance:
- Ctrl+, opens it; editing fontSize/tabSize/theme/wordWrap/autosave and Ctrl+S applies at once and survives restart
- Invalid values are clamped with a message, never a crash

### F18 Bracket jump, outline for all languages (2 points)
Acceptance:
- Ctrl+Shift+\ jumps to the matching bracket and ignores brackets in strings and comments
- Alt+O works in Kotlin, Java, JS, TS, Go, Rust, C, shell, SQL, Markdown, YAML, TOML, Dockerfile

### F19 Encoding and CRLF safety (3 points)
Acceptance:
- A CRLF file keeps CRLF after edit and save (byte compare)
- A UTF-8 BOM, UTF-16 and windows-1252 file round-trips; a binary file is refused
- Status bar shows encoding and line ending; Reopen with Encoding works

### F20 Hot exit, session restore, autosave (2 points)
Acceptance:
- Kill the app with unsaved untitled and edited tabs; they return on next start
- Autosave toggle saves local files when the app goes to background

### F21 Emulator build (x86_64) and logcat hooks (1 points)
Acceptance:
- APK installs on an x86_64 emulator; logcat tag KeyPort shows python/lsp/ssh/sftp lines

### F22 CI, release flow, license, docs (4 points)
Acceptance:
- Every push builds in CI; a release has a working direct APK URL
- LICENSE (MIT), THIRD_PARTY.md, README, KEYMAP, ARCHITECTURE match the code

### R01 Large file policy and remote encoding (2 points)
Acceptance:
- Files over 1 MB open without highlight/LSP (light mode), over 8 MB in a read-only viewer; no ANR
- Remote files keep CRLF and encoding on save (byte compare)

### R02 LSP completion popup and signature help (3 points)
Acceptance:
- Ctrl+Space and auto-trigger show a popup from pylsp; Up/Down/Enter/Tab accept, Esc closes
- Signature help shows while typing arguments
- Popup never steals keys when closed; works together with snippets and jedi (no duplicate popups)

### R03 Local tree file operations, recent files and folders (2 points)
Acceptance:
- In the tree: new file, new folder, rename, delete (with confirm), copy path, all by keyboard
- A recent files/folders list (palette) reopens the last 20; deleted files disappear from the tree and open tabs warn

### R04 Remote folder in sidebar tree with create / rename / delete (2 points)
Acceptance:
- The sidebar can switch between local folder and server folder; expand, open, new, rename, delete work
- Ctrl+P quick open works inside the server folder tree

### R05 Multiple terminals, selection, search, auto reconnect (2 points)
Acceptance:
- Ctrl+Shift+` opens a second terminal; switching keeps both alive
- Keyboard text selection and copy in the terminal; Ctrl+F searches scrollback
- A dropped SSH connection offers one-key reconnect

### R06 Split editor (side by side) (3 points)
Acceptance:
- Ctrl+\ splits; the same or another file shows in each pane; focus moves with Ctrl+1/2
- Editing the same file in both panes stays in sync; closing a pane works; session restore keeps the split

### R07 Multi-cursor (3 points)
Acceptance:
- Ctrl+Alt+Down/Up adds a cursor on the next/previous line; Ctrl+D adds the next occurrence as a real cursor
- Typing, deleting, paste, undo act on all cursors; Esc returns to one

### R08 Keymap dispatcher and user keybindings.json (3 points)
Acceptance:
- All shortcuts route through one keymap table with ids; keybindings.json overrides and removes bindings
- A conflict list is shown; a cheat-sheet command lists every binding; existing shortcuts behave exactly as before (full regression)

### R09 Replace in files, regex search (2 points)
Acceptance:
- Find in files accepts regex and case options; replace across files with a preview list and one-step confirm
- Works for local and server folders; skips binary and huge files

### R10 Tasks and run configs (2 points)
Acceptance:
- A tasks file (or palette) runs a command in the terminal in the project folder; `Run current file` for .py/.js/.sh
- Output errors of the form file:line link back to the file

### R11 Git depth: stage/unstage, gutter marks, blame, branches (3 points)
Acceptance:
- Stage and unstage files, commit staged; switch and create branches
- Gutter marks for added/changed/deleted lines in the open server file; blame for the current line

### R12 LSP for TypeScript, Go, Kotlin over SSH (2 points)
Acceptance:
- A language server running on the VPS is reached over an SSH channel; hover, definition, diagnostics work for at least TypeScript and Go
- Missing server shows a clear message with the install command

### R13 Code folding and breadcrumbs (1 points)
Acceptance:
- Fold/unfold blocks by keyboard (Ctrl+Shift+[ and ]); breadcrumbs show the current symbol path

### R14 Debugging basics (1 points)
Acceptance:
- Run a Python file under pdb in the terminal with breakpoint toggle (F9) and step keys wired to the terminal

### R15 Arabic text, RTL, IME, tablet and foldable layout (1 points)
Acceptance:
- Arabic text in comments and strings renders and edits correctly; soft keyboard and hardware keyboard both type
- Layout is usable on a tablet width and in split-screen

### R16 Performance and stability pass (1 points)
Acceptance:
- Cold start under 3 s on a mid phone; a 5000-file folder does not freeze; 30 minutes of mixed use with no crash or ANR; memory stays stable

### R17 Final acceptance (2 points)
Acceptance:
- The user's daily-use checklist (edit, search, terminal, git, remote edit for one real project) is done on his phone by him and signed off
