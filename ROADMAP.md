# KeyPort roadmap

Goal: a keyboard-first native Android editor that is close to VS Code for daily work on a VPS, driven from a phone with a Bluetooth keyboard.
The whole project is worth 100 points. Every step has a weight and written acceptance criteria. The v0.28.3 QA run (46247751206) separately verified the 28d active-tab scroll path for Ctrl+N; the tree-open tab-scroll path remains unverified pending a corrected QA interaction.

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

## How the weights are computed

Steps are not equal, so weights come from estimated engineering effort, not from a flat split.
For each step three things are estimated (full table in `tools/effort.csv`, the source of truth):
- Implementation days: focused engineer days to write it.
- Integration risk 1 to 3: 1 isolated, 2 touches several areas, 3 touches the editor core, input handling or other features.
- Testing burden 1 to 3: 1 a few checks, 2 many states, 3 many states plus heavy regression (device, network, byte-exact checks).

Effort = days x (1 + 0.2 x (risk - 1)) x (1 + 0.1 x (test - 1)). Weight = effort / total effort x 100, one decimal, summing to 100.
Estimates are judgment, not measurements. If a step turns out harder or easier, edit `tools/effort.csv`, run `python3 tools/weights.py` and the table is rewritten.
Total weighted effort: 281.2 units.

| ID | Days | Risk | Test | Effort | Weight | Why |
|---|---|---|---|---|---|---|
| F01 | 6 | 3 | 3 | 10.1 | 3.5 | Editor widget integration, SAF persistence, tab lifecycle, undo stacks; everything depends on it |
| F02 | 4 | 2 | 2 | 5.3 | 1.9 | TextMate grammars + theme mapping; visual checking per language |
| F03 | 4 | 2 | 2 | 5.3 | 1.9 | Tree UI, keyboard nav, fuzzy ranker, large folders |
| F04 | 3 | 2 | 2 | 4.0 | 1.4 | Search UI over Sora searcher; regex and undo semantics |
| F05 | 6 | 3 | 3 | 10.1 | 3.5 | Embedded Python runtime (Chaquopy) packaging, jedi, threading, startup cost |
| F06 | 10 | 3 | 3 | 16.8 | 5.9 | Terminal emulator + SSH channel + Keystore key vault + host pinning + IME/key mapping; security-sensitive |
| F07 | 5 | 2 | 2 | 6.6 | 2.3 | SFTP browse/edit/save, conflict detection, error paths |
| F08 | 2 | 1 | 1 | 2.0 | 0.7 | Palette list over existing commands |
| F09 | 3 | 2 | 2 | 4.0 | 1.4 | Folder walk + remote grep, result navigation |
| F10 | 3 | 2 | 2 | 4.0 | 1.4 | Many small edit commands; each must be one undo step |
| F11 | 3 | 2 | 2 | 4.0 | 1.4 | Background linting, squiggles, problem list |
| F12 | 3 | 1 | 2 | 3.3 | 1.2 | Wraps git over exec; output display only |
| F13 | 2 | 1 | 1 | 2.0 | 0.7 | Add grammar files + registration |
| F14 | 10 | 3 | 3 | 16.8 | 5.9 | LSP client over stdio in embedded Python: init, sync, hover, rename, refs, restart |
| F15 | 3 | 2 | 2 | 4.0 | 1.4 | Tab-stop session state machine bound to editor |
| F16 | 3 | 1 | 1 | 3.0 | 1.1 | Markdown renderer view |
| F17 | 2 | 1 | 1 | 2.0 | 0.7 | JSON settings store + live apply |
| F18 | 2 | 1 | 1 | 2.0 | 0.7 | Bracket matcher + regex outlines |
| F19 | 3 | 2 | 3 | 4.3 | 1.5 | Charset/BOM/EOL detection and byte-exact round trips |
| F20 | 2 | 2 | 2 | 2.6 | 0.9 | Lifecycle save/restore of dirty and untitled tabs |
| F21 | 1 | 1 | 1 | 1.0 | 0.4 | ABI + log lines |
| F22 | 4 | 2 | 1 | 4.8 | 1.7 | CI workflow, release flow, docs |
| R01a | 2 | 2 | 2 | 2.6 | 0.9 | Size policy, light mode, 2 MB read-only preview for huge files, remote encoding/CRLF byte-exact |
| R01b | 3 | 2 | 3 | 4.3 | 1.5 | Windowed read-only viewer over a sparse line index: scroll, go to line, find, tail; no whole-file load |
| R02 | 6 | 3 | 3 | 10.1 | 3.5 | Popup UI over Sora, async LSP completion, interplay with snippets and jedi, key capture |
| R03 | 3 | 1 | 2 | 3.3 | 1.2 | Tree create/rename/delete via SAF, recent lists |
| R04 | 4 | 2 | 2 | 5.3 | 1.9 | Second tree backend (SFTP), shared UI, lazy loading |
| R05 | 7 | 3 | 3 | 11.8 | 4.1 | Multiple emulator sessions, selection model, scrollback search, reconnect state machine |
| R06 | 10 | 3 | 3 | 16.8 | 5.9 | Two editor instances, shared documents, focus model, layout and session restore |
| R07 | 14 | 3 | 3 | 23.5 | 8.3 | Sora has no multi-cursor: needs input pipeline, selection model, undo; maybe fork |
| R08 | 6 | 3 | 3 | 10.1 | 3.5 | Re-route every shortcut through one table; any slip regresses existing keys |
| R09 | 3 | 2 | 2 | 4.0 | 1.4 | Preview list, multi-file edit with undo safety, local and remote |
| R10 | 4 | 2 | 2 | 5.3 | 1.9 | Task definitions, terminal integration, error link parsing |
| R11 | 8 | 2 | 3 | 11.5 | 4.1 | Index/staging over exec, diff gutter, blame, branches; many repo states to test |
| R12 | 12 | 3 | 3 | 20.2 | 7.1 | Language servers on server tunneled over SSH, framing, install states, per-language quirks |
| R13 | 6 | 2 | 2 | 7.9 | 2.8 | Folding ranges in Sora, breadcrumb from outline |
| R14 | 4 | 2 | 2 | 5.3 | 1.9 | pdb in terminal, breakpoint toggle, key wiring |
| R15 | 6 | 3 | 3 | 10.1 | 3.5 | RTL/bidi in editor, IME composing, tablet and split-screen layouts |
| R16 | 6 | 2 | 3 | 8.6 | 3.0 | Profiling, startup, memory, ANR fixes across all areas |
| R17 | 4 | 2 | 3 | 5.8 | 2.0 | Real-use walkthrough on his phone, bug fixing, sign-off |

## Weights

Weights come from the effort model above and sum to 100. "Built" is the release that first contained the step. "Verified" is filled by the operator from a QA report (date and run id), never by the developer.

| ID | Step | Weight | Built | Verified |
|---|---|---|---|---|
| F01 | Native editor, tabs, open/save via SAF | 3.5 | v0.1 | v0.28.4, QA 2026-11-29 run 46250973478 |
| F02 | Syntax highlighting, 4 themes | 1.9 | v0.2 | - |
| F03 | File tree, quick open (fuzzy) | 1.9 | v0.3 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F04 | Find / replace / go to line | 1.4 | v0.4 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F05 | Python completion (jedi) | 3.5 | v0.5 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F06 | Terminal + SSH key login, pinned host key | 5.9 | v0.6 | - |
| F07 | SFTP browse / edit / save remote files | 2.3 | v0.8 | - |
| F08 | Command palette | 0.7 | v0.7 | - |
| F09 | Find in files (local) and grep on server | 1.4 | v0.10 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F10 | Line commands, Ctrl+D, wrap, zoom | 1.4 | v0.9 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F11 | Diagnostics (pyflakes, JSON, brackets) + Problems list | 1.4 | v0.10 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F12 | Git on the VPS: status, diff, commit, pull, push, log | 1.2 | v0.10 | - |
| F13 | Extra language grammars | 0.7 | v0.10 | - |
| F14 | Python LSP: hover, definition, references, rename, outline, format | 5.9 | v0.14 | - |
| F15 | Snippets with tab stops | 1.4 | v0.11 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F16 | Markdown preview | 1.1 | v0.11 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F17 | settings.json tab with live apply | 0.7 | v0.15 | - |
| F18 | Bracket jump, outline for all languages | 0.7 | v0.15 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F19 | Encoding and CRLF safety | 1.5 | v0.16 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F20 | Hot exit, session restore, autosave | 0.9 | v0.12 | - |
| F21 | Emulator build (x86_64) and logcat hooks | 0.4 | v0.17 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F22 | CI, release flow, license, docs | 1.7 | v0.11 | - |
| R01a | Large file policy, light mode, capped preview, remote encoding | 0.9 | v0.18 | - |
| R01b | Windowed viewer for files over 8 MB | 1.5 | v0.19 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R02 | LSP completion popup and signature help | 3.5 | v0.20 | v0.28.1, QA 2026-11-29 run 46239739273; ACCEPT-ROTATE-POPUP-RETRIGGER verified in run 47233731881 (merged_flip_rows 14 PASS / 3 MANUAL / 0 FAIL; saved-file deltas 'A.' +1 and 'A.mro' +1 in both directions) |
| R03 | Local tree file operations, recent files and folders | 1.2 | v0.21 | - |
| R04 | Remote folder in sidebar tree with create / rename / delete | 1.9 | v0.22 | - |
| R05 | Multiple terminals, selection, search, auto reconnect | 4.1 | v0.23 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R06 | Split editor (side by side) | 5.9 | v0.24 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R07 | Multi-cursor | 8.3 | v0.25 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R08 | Keymap dispatcher and user keybindings.json | 3.5 | v0.26 | v0.28.3, QA 2026-11-29 run 46247751206 |
| R09 | Replace in files, regex search | 1.4 | v0.27 | v0.28.1, QA 2026-11-29 run 46242639519 |
| R10 | Tasks and run configs | 1.9 | v0.28 | - |
| R11 | Git depth: stage/unstage, gutter marks, blame, branches | 4.1 | v0.29.1, gutter marks and git panel (kp-gutter c67b0ad, build 46917344532; GIT-WRAP-CLIP run 46954008721); stage/unstage, blame and branches not built | - |
| R12 | LSP for TypeScript, Go, Kotlin over SSH | 7.1 | v0.28.5 | v0.28.5, QA 2026-12-04 r12_rows run 47231171922 (9/9 PASS, build 47231060456 @ cafe2b0; Kotlin leg unproven) |
| R13 | Code folding and breadcrumbs | 2.8 | v0.29.1, folding (FoldState, FoldingLayout, fold_rows FOLD0-FOLD14, gate 47283176958 20 PASS); breadcrumb (Breadcrumb.kt) has no asserting row | - |
| R14 | Debugging basics | 1.9 | v0.29.1, pdb key routing (DebugKeys) and breakpoint toggle (F9, KpEditor.drawBreakpoints); no device row | - |
| R15 | Arabic text, RTL, IME, tablet and foldable layout | 3.5 | v0.29.1, arabic_ime_rows run 47294583416 (AR-SOFTKEY-HAND manual) and tablet_rows run 47284656267 | - |
| R16 | Performance and stability pass | 3.0 | - | - |
| R17 | Final acceptance | 2.0 | - | - |

`python3 tools/progress.py` recomputes PROGRESS.md from this table.

## Order of the remaining steps

R01a, R01b, R02, R03, R04, R05, R06, R07, R08, R09, R10, R11, R12, R13, R14, R15, R16, R17.
Reasons: R01a and R01b close a data-safety gap. R02 to R05 are the most used daily features still missing. R06 and R07 change the editor core, so they come after the basics are verified. R08 (keymap refactor) comes after most shortcuts exist so it can be regression-tested once. R09 to R14 round out project, git and language support. R15 to R17 harden and hand over.
Each step is small enough to test alone. The loop for every step: build, QA tests it alone, QA runs the regression suite, the operator marks it Verified and refreshes PROGRESS.md, then the next step starts.

## Step specifications

### F01 Native editor, tabs, open/save via SAF (3.5 points)
Acceptance:
- Open a file with Ctrl+O, edit, Ctrl+S saves to the same file (re-open shows changes)
- Ctrl+N new tab, Ctrl+W closes, dirty tab needs a second Ctrl+W to discard
- Ctrl+Tab / Alt+1..9 switch tabs; closing the last tab leaves an empty tab

### F02 Syntax highlighting, 4 themes (1.9 points)
Acceptance:
- Python, Kotlin, Java, JS, JSON, XML, HTML, CSS, Markdown, Shell are coloured
- Ctrl+Alt+T cycles 4 themes and the choice survives restart

### F03 File tree, quick open (fuzzy) (1.9 points)
Acceptance:
- Ctrl+Shift+O picks a folder; Ctrl+B shows tree; arrows/Enter expand and open
- Ctrl+P finds a file by fuzzy name in a 5000-file folder in under 1 s

### F04 Find / replace / go to line (1.4 points)
Acceptance:
- Ctrl+F highlights matches, Enter/Shift+Enter move; Alt+C case, Alt+R regex
- Ctrl+H replace one and Ctrl+Enter replace all; one Ctrl+Z undoes the replace-all
- Ctrl+G jumps to a line number

### F05 Python completion (jedi) (3.5 points)
Acceptance:
- Typing `os.pa` in a .py tab offers path completions within 2 s of the runtime being ready
- No crash if the runtime is still starting

### F06 Terminal + SSH key login, pinned host key (5.9 points)
Acceptance:
- `key` prints and copies a public key; the private key never appears in logs or UI
- `ssh user@host` with the key opens a shell; typing, Ctrl+C, arrows, vim/htop render
- A changed host key refuses to connect until `forget`
- Ctrl+J hides/shows the panel without dropping the session; rotation keeps it

### F07 SFTP browse / edit / save remote files (2.3 points)
Acceptance:
- Ctrl+Shift+R lists a server folder; Enter opens a file in a tab
- Ctrl+S uploads; if the server copy changed since open, a warning needs a second Ctrl+S
- Files over 2 MB are refused with a message

### F08 Command palette (0.7 points)
Acceptance:
- Ctrl+Shift+P fuzzy-matches commands and shows their shortcuts; Enter runs; Esc closes
- Every command listed actually runs (smoke-run each once)

### F09 Find in files (local) and grep on server (1.4 points)
Acceptance:
- Ctrl+Shift+F searches the open folder, Enter on a hit opens at the right line
- Alt+G greps the server folder; hits open the remote file at the line

### F10 Line commands, Ctrl+D, wrap, zoom (1.4 points)
Acceptance:
- Ctrl+/ comment toggle, Alt+Up/Down move, Shift+Alt+Up/Down duplicate, Ctrl+Shift+K delete, Ctrl+]/[ indent
- Ctrl+D select next occurrence, Ctrl+L select line, Alt+Z wrap, Ctrl+=/- zoom (kept after restart)
- Each edit is one undo step

### F11 Diagnostics (pyflakes, JSON, brackets) + Problems list (1.4 points)
Acceptance:
- A syntax error in .py shows a red squiggle within 2 s and in the status bar count
- Ctrl+Shift+M lists problems; Enter jumps to the line
- Fixing the error clears the squiggle

Row: `DiagnosticSpansTest` asserts the squiggle as a range in the editor's text: the identifier under the
diagnostic's column, one character when that column is not on an identifier, the right line for a diagnostic
below the first, order and severity, and a stale line past the end. The editor draws the underline from exactly
those regions, so the red squiggle is not judged from a picture. The status bar count and the Problems list are
separate lines and are not covered by that test.

### F12 Git on the VPS: status, diff, commit, pull, push, log (1.2 points)
Acceptance:
- Ctrl+Shift+G shows branch and changed files for the browsed server folder; Enter shows the diff
- Commit, pull, push, log commands show their output in a tab

### F13 Extra language grammars (0.7 points)
Acceptance:
- C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile files are coloured (visual check per language)

Row: `tools/qa/f13_grammar_rows.sh` (F13-GO, F13-TS, F13-YAML, F13-TOML, F13-SQL, F13-C, F13-CPP, F13-RS,
F13-DOCKER) opens one file of each extension and reads the app's own answer instead of looking at the colouring:
`Syntax.language()` logs `tm: <scope> -> resolved` only after `TextMateLanguage.create()` returned, and that call
throws when the scope has no registered grammar, in which case the app logs `tm: <scope> -> not found` and then
raises the same exception as before, so there is no silent fallback to plain text. Control:
`tools/qa/mutations/grammars-off.patch` removes the nine extra grammars from the assets, and with
`GRAMMAR_OFF=1` every row must fail.

Defect fixed with that row: `Syntax.init` wrapped `loadGrammars("textmate/languages-extra.json")` in `runCatching`, so a
malformed file took all nine extra grammars with it and said nothing, the only symptom being a crash the first time one of
those files was opened. `loadExtraGrammars()` now catches only the read and parse, logs
`tm: textmate/languages-extra.json -> unreadable: <exception>: <message>; its grammars are not registered`, and carries on
with the grammars that did load; a failure while loading a definition that did parse is deliberately not caught. The
success path is unchanged and logs `-> <n> grammars`. Control: `tools/qa/mutations/grammars-broken.patch` truncates the
file mid-string (real Gson on the patched file: `JsonSyntaxException: MalformedJsonException: Unterminated string at line
16 column 12`), and with `GRAMMARS_BROKEN=1` the F13BROKEN row requires the app to name the file, stay running, and still
resolve `source.python`; on an intact build the same row requires that line to be absent.

### F14 Python LSP: hover, definition, references, rename, outline, format (5.9 points)
Acceptance:
- Alt+H hover shows docs; F12 jumps to a definition in the same file; Shift+F12 lists references
- F2 renames a local symbol; Alt+O lists symbols; Alt+Shift+F formats (black)
- First request after app start works (server warm-up) and a dead server restarts

Rows: `tools/qa/python_lsp_rows.sh` (PY0-PY7) asserts the first two lines and the warm-up from durable effects:
the hover text node in the dump, the caret line after a definition, references or outline jump, and the saved
file after a rename or a format. Control: `tools/qa/mutations/python-lsp-off.patch` disables the Python
language client, and with `LSP_OFF=1` every row must fail. NOT covered: "a dead server restarts". Killing the
embedded pylsp and proving the client restarts it needs a way to kill the Chaquopy interpreter from outside the
app, which the app does not expose, so that acceptance line is unproven and this row does not count it.
Also: this line names black, and the app ships autopep8 instead (app/build.gradle.kts installs autopep8 and no
black), so PY6 proves that Alt+Shift+F formats and saves the file, not that the formatter is black.

### F15 Snippets with tab stops (1.4 points)
Acceptance:
- `def`+Tab expands; Tab/Shift+Tab move between stops; Esc ends the session
- Switching tab or closing cancels the session

### F16 Markdown preview (1.1 points)
Acceptance:
- Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns

Row: `MarkdownPreviewModelTest` asserts the model the pane draws: a heading stays a Heading item with its own
text and level, the raw source line never reaches the pane, a hash line inside a fenced block stays code, and
inline bold resolves to plain text with its style kept. The pane is a canvas view with no accessibility text, so
a device row could only capture a picture of it; the model is where the rendering is computed. Esc returns is
not covered by that test.

### F17 settings.json tab with live apply (0.7 points)
Acceptance:
- Ctrl+, opens it; editing fontSize/tabSize/theme/wordWrap/autosave and Ctrl+S applies at once and survives restart
- Note (audit, 2026-11-29): `insertSpaces` and `autosaveDelayMs` are parsed and stored but have no effect yet. `autosave` is on/off only and saves when the app goes to background.
- Invalid values are clamped with a message, never a crash

### F18 Bracket jump, outline for all languages (0.7 points)
Acceptance:
- Ctrl+Shift+\ jumps to the matching bracket and ignores brackets in strings and comments
- Alt+O works in Kotlin, Java, JS, TS, Go, Rust, C, shell, SQL, Markdown, YAML, TOML, Dockerfile

### F19 Encoding and CRLF safety (1.5 points)
Acceptance:
- A CRLF file keeps CRLF after edit and save (byte compare)
- A UTF-8 BOM, UTF-16 and windows-1252 file round-trips; a binary file is refused
- Status bar shows encoding and line ending; Reopen with Encoding works

### F20 Hot exit, session restore, autosave (0.9 points)
Acceptance:
- Kill the app with unsaved untitled and edited tabs; they return on next start
- Autosave toggle saves local files when the app goes to background

### F21 Emulator build (x86_64) and logcat hooks (0.4 points)
Acceptance:
- APK installs on an x86_64 emulator; logcat tag KeyPort shows python/lsp/ssh/sftp lines

### F22 CI, release flow, license, docs (1.7 points)
Acceptance:
- Every push builds in CI; a release has a working direct APK URL
- LICENSE (MIT), THIRD_PARTY.md, README, KEYMAP, ARCHITECTURE match the code

### R01a Large file policy, light mode, capped preview, remote encoding (0.9 points)
Acceptance:
- Files over 1 MB open in light mode (no highlight, LSP, diagnostics, outline); status bar shows "light mode"
- Files over 8 MB never load whole into the editor
- Remote files keep CRLF and encoding on save (byte compare)

### R01b Windowed viewer for files over 8 MB (1.5 points)
Acceptance:
- A 100 MB log opens in the read-only viewer within 10 s of copy time, with no ANR and no memory growth beyond the sparse index
- Up/Down, PgUp/PgDn, Home/End scroll; Ctrl+G jumps to a line; "/" finds case-insensitively and "n" goes to the next match; Esc closes
- Line numbers are correct on a file with CRLF and with a last line without a newline; lines over 400 chars are cut with an ellipsis
- Works for local files (SAF) and server files (downloaded to cache); opening a second big file replaces the cache copy

### R02 LSP completion popup and signature help (3.5 points)
Note: the editor already shows a jedi-backed completion popup (F05) with Up/Down/Enter handled by the editor widget. R02 completes it.
Acceptance:
- Ctrl+Space opens the completion popup on demand in any language (word completion) and in Python (jedi); Up/Down/Enter accept, Esc closes
- Inside call parentheses in a Python file a signature bar shows the function signature and the current argument within 1 s of a pause; it clears when the call closes, on Esc, or in a non-Python tab
- Popup and signature bar never block typing, never fire in strings or comments incorrectly enough to crash, and coexist with snippets (Tab) and the hover bar
- No key is swallowed when the popup is closed

### R03 Local tree file operations, recent files and folders (1.2 points)
Acceptance:
- In the tree (Ctrl+Shift+E to focus): n new file, Shift+N new folder, F2 rename, Delete delete (type y to confirm), c copy relative path, r refresh; all by keyboard, tree refreshes keeping expanded folders
- Renaming a file that is open updates its tab; deleting an open file keeps the tab text and says so
- Ctrl+E lists the last 20 files, "Go: Recent Folders" in the palette lists the last 20 folders; picking one opens it
- Unsaved-tab hot copy is written to a temp file and renamed (no window where the copy is missing)

### R04 Remote folder in sidebar tree with create / rename / delete (1.9 points)
Acceptance:
- Alt+E (or palette) shows the server folder (last browsed with Ctrl+Shift+R, else the home folder) in the sidebar; Alt+E again returns to the local tree
- Up/Down, Right expand, Left collapse or go to parent, Enter opens a file in a tab or toggles a folder
- n new file, Shift+N new folder, F2 rename (open tab follows), Delete delete (type y; folders must be empty), c copy path, r refresh keeping expanded folders
- Failed operations show a message and leave the tree usable; Alt+P quick open still works
- Renaming or deleting a local file also fixes the recent-files list

### R05 Multiple terminals, selection, search, auto reconnect (4.1 points)
Acceptance:
- Ctrl+Shift+` opens a second (third, ...) terminal; Ctrl+PgUp/PgDn switch; Ctrl+Shift+W closes; each keeps its own SSH session and scrollback; a header shows "n/total" and the connected target
- Ctrl+Shift+Space enters copy mode: arrows/hjkl move, Space or v starts a selection, Enter or y copies to the clipboard, Esc exits; the selection is highlighted
- Ctrl+Shift+F (or "/" in copy mode) searches the scrollback case-insensitively; n and N go to next and previous match; no match shows a message

Row for the copy-mode clause: `tools/qa/r05_copy_rows.sh` asserts the selection as the clipboard content. The
selected line is pasted into an editor tab and read back from the editor's own text node, and the row also
requires that the whole transcript did NOT get copied (that is what Ctrl+Shift+C does, and it is the near miss).
The highlight itself stays a picture and is not claimed. Control: `tools/qa/mutations/term-copy-off.patch` with
`COPY_OFF=1`, where the row must fail.
- After an SSH connection drops, the terminal says so and Enter reconnects to the same target; typing 'ssh' still works
- Normal typing, Ctrl+C, Shift+PgUp/PgDn scroll, Ctrl+Shift+V paste still work in every terminal

### R06 Split editor (side by side) (5.9 points)
Acceptance:
- Ctrl+\ splits the editor: the current file shows in a second pane (side by side on wide screens, stacked on narrow ones); Ctrl+\ again closes the second pane
- Ctrl+1 and Ctrl+2 move focus between panes; the focused pane has a blue border; tab switching, opening files, Ctrl+S and every edit command act on the focused pane
- The same file open in both panes stays in sync (one shared text and undo history); different files in each pane work independently
- Closing the tab shown in the other pane closes the split; no crash on rotate or on toggling the split repeatedly
- Not in this step: restoring the split after the app is killed (the open tabs are restored, the split is not)

Row for the focus clause: `tools/qa/r06_focus_rows.sh` asserts focus as the pane that receives the typing and
the save. Two files in the two panes, Ctrl+2, type, Ctrl+S, then both files read back from the device: the edit
must be in the file the right pane shows and in no other file. The blue border itself stays a picture and is not
claimed. Control: `tools/qa/mutations/split-focus-off.patch` with `FOCUS_OFF=1`, where the row must fail.

### R07 Multi-cursor (8.3 points)
Acceptance:
- Ctrl+Alt+Down/Up adds a cursor on the next/previous line; Ctrl+D adds the next occurrence as a real cursor
- Typing, deleting, paste, undo act on all cursors; Esc returns to one

### R08 Keymap dispatcher and user keybindings.json (3.5 points)
Acceptance:
- All shortcuts route through one keymap table with ids; keybindings.json overrides and removes bindings
- A conflict list is shown; a cheat-sheet command lists every binding; existing shortcuts behave exactly as before (full regression)

### R09 Replace in files, regex search (1.4 points)
Acceptance:
- Find in files accepts regex and case options; replace across files with a preview list and one-step confirm
- Works for local and server folders; skips binary and huge files

### R10 Tasks and run configs (1.9 points)
Acceptance:
- A tasks file (or palette) runs a command in the terminal in the project folder; `Run current file` for .py/.js/.sh
- Output errors of the form file:line link back to the file

### R11 Git depth: stage/unstage, gutter marks, blame, branches (4.1 points)
Acceptance:
- Stage and unstage files, commit staged; switch and create branches
- Gutter marks for added/changed/deleted lines in the open server file; blame for the current line

### R12 LSP for TypeScript, Go, Kotlin over SSH (7.1 points)
Acceptance:
- A language server running on the VPS is reached over an SSH channel; hover, definition, diagnostics work for at least TypeScript and Go
- Missing server shows a clear message with the install command

### R13 Code folding and breadcrumbs (2.8 points)
Acceptance:
- Fold/unfold blocks by keyboard (Ctrl+Shift+[ and ]); breadcrumbs show the current symbol path

### R14 Debugging basics (1.9 points)
Acceptance:
- Run a Python file under pdb in the terminal with breakpoint toggle (F9) and step keys wired to the terminal

### R15 Arabic text, RTL, IME, tablet and foldable layout (3.5 points)
Acceptance:
- Arabic text in comments and strings renders and edits correctly; soft keyboard and hardware keyboard both type
- Layout is usable on a tablet width and in split-screen

### R16 Performance and stability pass (3.0 points)
Acceptance:
- Cold start under 3 s on a mid phone; a 5000-file folder does not freeze; 30 minutes of mixed use with no crash or ANR; memory stays stable

### R17 Final acceptance (2.0 points)
Acceptance:
- The user's daily-use checklist (edit, search, terminal, git, remote edit for one real project) is done on his phone by him and signed off

## Known gaps (independent audit, 2026-11-29)
These are facts about the code as of this commit. They do not change any Verified mark.
- LSP: only hover, definition, references, rename, format and signature help use the LSP client. Completion is jedi (PythonCompletion) and diagnostics are pyflakes (lint.py). LspClient completion, diagnostics callback and incremental didChange are not called from anywhere.
- Brackets: only the jump (Ctrl+Shift+\) is wired. BracketTools auto-close, surround, enter-between and enclosing are not reachable from the editor.
- Settings: `insertSpaces` and `autosaveDelayMs` have no effect.
- Hot exit does not cover remote (SFTP) tabs. Breakpoints and fold state are not persisted.
- Keymap: default bindings with no handler were removed (saveAll, find.next/prev, zenMode, zoomReset, lsp.complete, lsp.quickFix). A test now fails if a default binding has no handler.
- Input: palette, find bar and go-to bar are hand-drawn; soft-keyboard text goes through an invisible ImeBridge view (unit-tested, not yet device-verified). No text selection or paste inside them.
- Touch: tabs and palette rows are not tappable.
- VIEW intent: the manifest filter covers content:// with text/* and octet-stream only.
- Tests: the screenshot tests generate images and do not compare them.
- Terminal: the local tab starts a real PTY shell (Termux terminal-emulator JNI, /system/bin/sh or Termux bash when this app may run it). If the PTY cannot start it falls back to the old toy prompt. Not verified on a device yet (the JVM has no libtermux). SSH to the server: palette > "Terminal: SSH connect" (or the toy prompt when the shell is not available).
- Local shell (s7): Termux bash when this app can run it (normally blocked), else the bundled BusyBox ash (libbusybox.so from the native lib dir, applet symlinks in filesDir/bin), else /system/bin/sh. It is ash, not bash. A real bash for Android is not bundled. Applets and shell work were run on a Linux host with the x86_64 binary, not yet on a phone.
- Terminal copy mode: Ctrl+Shift+M (Ctrl+Shift+Space can be taken by the keyboard's input-method switch) or palette "Terminal: Copy mode"; a toast confirms the copy. Long-press select is still not implemented.
- Split editor opens the same document in both panes (shared text), so typing shows in both on purpose.
- Find bar (s8): the first search from the caret now selects the first match at or after it (reads 1/n); short windows use a compact find bar, hide the tab strip while find/go-to is open with the keyboard up, and show a compact status line. Touch-typing into the terminal right after tapping it is handed over by the editor's keyboard connection while the keyboard re-attaches. All unit-tested only; not verified on a device.
