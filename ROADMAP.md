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

### What a run's own colour does not decide

The bar is counted from rows, not from a job's conclusion. A run contributes when its product build is established and every
asserting id a step declares has a PASS row in that run's ledger. A job that exits non-zero after writing its full population is
a harness guard failure: it is reported as a defect in the harness, never as a product FAIL and never as a measurement either.

The guard that makes this safe is the population check. A run whose ledger is short of the rows its scripts declare cannot
contribute, whatever the rows it did write say, because a short population is how a truncated run hides. Two jobs have taken
this shape: the typedef job that exited 2 on an unmapped key, and run 51754119846's f01 job, whose last row printed at
09:06:10 and whose shell exited 2 seventy-eight milliseconds later, with no timeout and no failing row.

## What the Verified column means today

The 20 marks in that column are claims from runs on 2026-11-29 and 2026-12-04 against a tree that no longer exists, sixteen of them
the same run 46239739273, and none of them has been re-earned since the 2026-12-08 retraction. They stay in the table as
history, not as progress. `python3 tools/progress.py` prints the bar they imply, 54.9 of 100, and that number is a record of what
was believed then rather than a measurement of the tree being built now.

A mark is re-earned only by a run on the current build that meets the rule above, and a step without such a run does not count,
however long its mark has sat in that column. Read the bar as an upper bound until the gate has run the step's own rows on the
build being certified.

### F06c Terminal band in landscape (0.7 points)
Acceptance:
- In landscape the editor and the terminal share the column, and the status line survives the split
- Ctrl+F5 reaches the debugger from the terminal whether the terminal is a band or the full column
- The full-screen toggle gives the column back to the editor without losing the terminal's session

### F17b Settings panel and IME restore (0.8 points)
Acceptance:
- The Settings panel opens from the palette and from the rail
- Closing it returns input to whatever owned it before it opened: the tree, the editor or the terminal
- The IME comes back to the editor and to the terminal after the panel closes

### R20 The QA instrument proves itself (1.3 points)
Acceptance:
- A row that reads the screen proves the screen was drawn, not that a frame was captured
- A row that names a device proves the device is the one it thinks it is
- A row whose preconditions did not hold abstains and says so, rather than passing on the absence of evidence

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
Total weighted effort: 322.2 units.

### F06 and F06b, and why main's single column was not adopted
The merge of 2026-12-19 offered two columns for the terminal step: this branch's F06 9.5 days + F06b 0.5, and main's
single F06 at 10 days. Both encode the same ten implementation days, so there is nothing between them but where the
one judgement lives. GT8 (the frame's font and size are readable) is MANUAL, and a step carrying a manual clause
beside machine rows is a mixed declaration, which `tools/progress.py` earns nothing for - its compute() gives a mixed
step zero into both the instrument and the attested column. Kept: the split, so F06's 5.5 points stay earnable and
only F06b's 0.2 cannot be earned. Not adopted: main's column, which would move GT8 inside F06 and take 5.8 points out
of the bar to house one look. The estimates themselves are not in dispute; if 9.5 days is wrong that is a re-estimate
and it belongs in `tools/effort.csv` with a reason, not in a merge. The total above is the split's: 43 steps summing
to 287.9 effort units, which is what `tools/weights.py` computes from `tools/effort.csv` on this tree. 288.24 was
that file's figure before the split, with F06 as one 10-day step, and it is not this tree's number.

| ID | Days | Risk | Test | Effort | Weight | Why |
|---|---|---|---|---|---|---|
| F01 | 6 | 3 | 3 | 10.1 | 3.1 | Editor widget integration, SAF persistence, tab lifecycle, undo stacks; everything depends on it |
| F02 | 4 | 2 | 2 | 5.3 | 1.6 | TextMate grammars + theme mapping; visual checking per language |
| F03 | 4 | 2 | 2 | 5.3 | 1.6 | Tree UI, keyboard nav, fuzzy ranker, large folders |
| F04 | 3 | 2 | 2 | 4.0 | 1.2 | Search UI over Sora searcher; regex and undo semantics |
| F05 | 6 | 3 | 3 | 10.1 | 3.1 | Embedded Python runtime (Chaquopy) packaging, jedi, threading, startup cost |
| F06 | 9.5 | 3 | 3 | 16.0 | 5.0 | Terminal emulator + SSH channel + Keystore key vault + host pinning + IME/key mapping; security-sensitive |
| F06b | 0.5 | 1 | 1 | 0.5 | 0.2 | The frame judgements on F06's terminal rows - today only GT8 (font and size readable). Split off so a required judgement cannot make the measurable part of F06 uncountable: a step carrying one manual clause is mixed, and a mixed step earns nothing under the rule that the bar counts only what a row asserted. |
| F06c | 1.5 | 2 | 3 | 2.2 | 0.7 | The landscape band: the editor and the terminal share the column, the status line survives, ctrl+f5 reaches the debugger from the terminal whether it is a band or the full column, and the full-screen toggle gives the column back. The composition was met on device on 22 December; this step is the rows that hold it there. |
| F07 | 5 | 2 | 2 | 6.6 | 2.0 | SFTP browse/edit/save, conflict detection, error paths |
| F08 | 2 | 1 | 1 | 2.0 | 0.6 | Palette list over existing commands |
| F09 | 3 | 2 | 2 | 4.0 | 1.2 | Folder walk + remote grep, result navigation |
| F10 | 3 | 2 | 2 | 4.0 | 1.2 | Many small edit commands; each must be one undo step |
| F11 | 3 | 2 | 2 | 4.0 | 1.2 | Background linting, squiggles, problem list |
| F12 | 3 | 1 | 2 | 3.3 | 1.0 | Wraps git over exec; output display only |
| F13 | 2 | 1 | 1 | 2.0 | 0.6 | Add grammar files + registration |
| F14 | 10 | 3 | 3 | 16.8 | 5.2 | LSP client over stdio in embedded Python: init, sync, hover, rename, refs, restart |
| F15 | 3 | 2 | 2 | 4.0 | 1.2 | Tab-stop session state machine bound to editor |
| F16 | 3 | 1 | 1 | 3.0 | 0.9 | Markdown renderer view |
| F17 | 2 | 1 | 1 | 2.0 | 0.6 | JSON settings store + live apply |
| F17b | 2 | 2 | 2 | 2.6 | 0.8 | The Settings panel and the keyboard handover: opening it from the palette or the rail, closing it and getting input back to whatever owned it before - tree, editor or terminal - and the IME restore every row above depends on. |
| F18 | 2 | 1 | 1 | 2.0 | 0.6 | Bracket matcher + regex outlines |
| F19 | 3 | 2 | 3 | 4.3 | 1.3 | Charset/BOM/EOL detection and byte-exact round trips |
| F20 | 2 | 2 | 2 | 2.6 | 0.8 | Lifecycle save/restore of dirty and untitled tabs |
| F21 | 1 | 1 | 1 | 1.0 | 0.3 | ABI + log lines |
| F22 | 4 | 2 | 1 | 4.8 | 1.5 | CI workflow, release flow, docs |
| R01a | 2 | 2 | 2 | 2.6 | 0.8 | Size policy, light mode, 2 MB read-only preview for huge files, remote encoding/CRLF byte-exact |
| R01b | 3 | 2 | 3 | 4.3 | 1.3 | Windowed read-only viewer over a sparse line index: scroll, go to line, find, tail; no whole-file load |
| R02 | 6 | 3 | 3 | 10.1 | 3.1 | Popup UI over Sora, async LSP completion, interplay with snippets and jedi, key capture |
| R03 | 3 | 1 | 2 | 3.3 | 1.0 | Tree create/rename/delete via SAF, recent lists |
| R04 | 4 | 2 | 2 | 5.3 | 1.6 | Second tree backend (SFTP), shared UI, lazy loading |
| R05 | 7 | 3 | 3 | 11.8 | 3.6 | Multiple emulator sessions, selection model, scrollback search, reconnect state machine |
| R06 | 10 | 3 | 3 | 16.8 | 5.2 | Two editor instances, shared documents, focus model, layout and session restore |
| R07 | 14 | 3 | 3 | 23.5 | 8.0 | Sora has no multi-cursor: needs input pipeline, selection model, undo; maybe fork |
| R08 | 6 | 3 | 3 | 10.1 | 3.1 | Re-route every shortcut through one table; any slip regresses existing keys |
| R09 | 3 | 2 | 2 | 4.0 | 1.2 | Preview list, multi-file edit with undo safety, local and remote |
| R10 | 4 | 2 | 2 | 5.3 | 1.6 | Task definitions, terminal integration, error link parsing |
| R11 | 8 | 2 | 3 | 11.5 | 3.6 | Index/staging over exec, diff gutter, blame, branches; many repo states to test |
| R12 | 12 | 3 | 3 | 20.2 | 6.3 | Language servers on server tunneled over SSH, framing, install states, per-language quirks |
| R13 | 6 | 2 | 2 | 7.9 | 2.5 | Folding ranges in Sora, breadcrumb from outline |
| R14 | 4 | 2 | 2 | 5.3 | 1.6 | pdb in terminal, breakpoint toggle, key wiring |
| R15 | 6 | 3 | 3 | 10.1 | 3.1 | RTL/bidi in editor, IME composing, tablet and split-screen layouts |
| R16 | 6 | 2 | 3 | 8.6 | 2.7 | Profiling, startup, memory, ANR fixes across all areas |
| R17 | 4 | 2 | 3 | 5.8 | 1.8 | Real-use walkthrough on his phone, bug fixing, sign-off |
| R18 | 2 | 2 | 3 | 2.9 | 0.9 | Keyboard-first landscape workflow on one build: a palette command, switchRoot, a tree reload, a dirty guard, the notice and a persisted root - the picker and SAF already exist |
| R19 | 1 | 1 | 3 | 1.2 | 0.4 | First authorization by finger and a physical keyboard: the SAF folder grant done by a finger on his phone, and every row of R18 repeated on a Bluetooth keyboard - the emulator can measure neither |
| R20 | 3 | 2 | 3 | 4.3 | 1.3 | The harness proving itself, not the app: the screen is drawn, the device is the one the row thinks it is, the preconditions held. A row that cannot tell two states apart is not a measurement, so the instrument's own rows carry weight. |
| UX1 | 4.5 | 2 | 3 | 6.5 | 2.0 | App chrome: the open-link screen, the welcome tab and its untitled successor, the binary-file guard, the settings panel, and the menu bar with its eleven groups and overflow state |
| UX2 | 2.5 | 2 | 3 | 3.6 | 1.1 | Status bar and menu bar: the on-screen Close, menu group scrolling, the keyboard-shift indicator, the fold arrow in the menu bar band, and chrome height with and without the keyboard |
| F23 | 3 | 3 | 3 | 5.0 | 1.6 | All-files access: the prompt, the denial banner, the grant and its revoke, the manifest permission, and the portrait and landscape layouts around them |
| F24 | 6 | 3 | 3 | 10.1 | 3.1 | Link, room and guest pairing: the code flow, mode selection, the protected transport with its attempt limit, USB mode, and project mode streaming a window to a guest with touch and key frames |

## Weights

Weights come from the effort model above and sum to 100. "Built" is the release that first contained the step. "Verified" is filled by the operator from a QA report (date and run id), never by the developer.

| ID | Step | Weight | Built | Verified |
|---|---|---|---|---|
| F01 | Native editor, tabs, open/save via SAF | 3.1 | v0.1 | v0.28.4, QA 2026-11-29 run 46250973478 |
| F02 | Syntax highlighting, 4 themes | 1.6 | v0.2 | - |
| F03 | File tree, quick open (fuzzy) | 1.6 | v0.3 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F04 | Find / replace / go to line | 1.2 | v0.4 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F05 | Python completion (jedi) | 3.1 | v0.5 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F06 | Terminal + SSH key login, pinned host key | 5.0 | v0.6 | - |
| F06b | Terminal frame judgement (font and size readable) | 0.2 | v0.6 | - |
| F06c | Terminal band in landscape | 0.7 | in tree, no release marked | - |
| F07 | SFTP browse / edit / save remote files | 2.0 | v0.8 | - |
| F08 | Command palette | 0.6 | v0.7 | - |
| F09 | Find in files (local) and grep on server | 1.2 | v0.10 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F10 | Line commands, Ctrl+D, wrap, zoom | 1.2 | v0.9 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F11 | Diagnostics (pyflakes, JSON, brackets) + Problems list | 1.2 | v0.10 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F12 | Git on the VPS: status, diff, commit, pull, push, log | 1.0 | v0.10 | - |
| F13 | Extra language grammars | 0.6 | v0.10 | - |
| F14 | Python LSP: hover, definition, references, rename, outline, format | 5.2 | v0.14 | - |
| F15 | Snippets with tab stops | 1.2 | v0.11 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F16 | Markdown preview | 0.9 | v0.11 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F17 | settings.json tab with live apply | 0.6 | v0.15 | - |
| F17b | Settings panel and IME restore | 0.8 | in tree, no release marked | - |
| F18 | Bracket jump, outline for all languages | 0.6 | v0.15 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F19 | Encoding and CRLF safety | 1.3 | v0.16 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F20 | Hot exit, session restore, autosave | 0.8 | v0.12 | - |
| F21 | Emulator build (x86_64) and logcat hooks | 0.3 | v0.17 | v0.28.1, QA 2026-11-29 run 46239739273 |
| F22 | CI, release flow, license, docs | 1.5 | v0.11 | - |
| R01a | Large file policy, light mode, capped preview, remote encoding | 0.8 | v0.18 | - |
| R01b | Windowed viewer for files over 8 MB | 1.3 | v0.19 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R02 | LSP completion popup and signature help | 3.1 | v0.20 | v0.28.1, QA 2026-11-29 run 46239739273; ACCEPT-ROTATE-POPUP-RETRIGGER verified in run 47233731881 (merged_flip_rows 14 PASS / 3 MANUAL / 0 FAIL; saved-file deltas 'A.' +1 and 'A.mro' +1 in both directions) |
| R03 | Local tree file operations, recent files and folders | 1.0 | v0.21 | - |
| R04 | Remote folder in sidebar tree with create / rename / delete | 1.6 | v0.22 | - |
| R05 | Multiple terminals, selection, search, auto reconnect | 3.6 | v0.23 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R06 | Split editor (side by side) | 5.2 | v0.24 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R07 | Multi-cursor | 8.0 | v0.25 | v0.28.1, QA 2026-11-29 run 46239739273 |
| R08 | Keymap dispatcher and user keybindings.json | 3.1 | v0.26 | v0.28.3, QA 2026-11-29 run 46247751206 |
| R09 | Replace in files, regex search | 1.2 | v0.27 | v0.28.1, QA 2026-11-29 run 46242639519 |
| R10 | Tasks and run configs | 1.6 | v0.28 | - |
| R11 | Git depth: stage/unstage, gutter marks, blame, branches | 3.6 | v0.29.1, gutter marks and git panel (kp-gutter c67b0ad, build 46917344532; GIT-WRAP-CLIP run 46954008721); stage/unstage, blame and branches not built | - |
| R12 | LSP for TypeScript, Go, Kotlin over SSH | 6.3 | v0.28.5 | v0.28.5, QA 2026-12-04 r12_rows run 47231171922 (9/9 PASS, build 47231060456 @ cafe2b0; Kotlin leg unproven) |
| R13 | Code folding and breadcrumbs | 2.5 | v0.29.1, folding (FoldState, FoldingLayout, fold_rows FOLD0-FOLD14, gate 47283176958 20 PASS); breadcrumb (Breadcrumb.kt) has no asserting row | - |
| R14 | Debugging basics | 1.6 | v0.29.1, pdb key routing (DebugKeys) and breakpoint toggle (F9, KpEditor.drawBreakpoints); no device row | - |
| R15 | Arabic text, RTL, IME, tablet and foldable layout | 3.1 | v0.29.1, arabic_ime_rows run 47294583416 (AR-SOFTKEY-HAND manual) and tablet_rows run 47284656267 | - |
| R16 | Performance and stability pass | 2.7 | - | - |
| R17 | Final acceptance | 1.8 | - | - |
| R18 | Keyboard-first landscape workflow on one build | 0.9 | feat/open-subfolder (unmerged) | - |
| R19 | First authorization by finger, and a physical keyboard | 0.4 | - | - |
| R20 | The QA instrument proves itself | 1.3 | in tree, no release marked | - |
| UX1 | App chrome: link, welcome, binary, settings, menu | 2.0 | in the tree, release not recorded | - |
| UX2 | Status bar and menu bar | 1.1 | in the tree, release not recorded | - |
| F23 | All-files access permission flow | 1.6 | - | - |
| F24 | Link, room and guest pairing | 3.1 | in the tree, release not recorded | - |

**The 20 steps marked verified in the table above are 2026-11-29 and 2026-12-04 claims, not re-earned since the Dec 8
retraction.** They cite runs on a tree that no longer exists, and a step counts only when a certifying run on the
current build has a row asserting every criterion the step declares - so those 20 marks are listed, not counted. On
this tree one step is certified: R18, at `tools/qa/CERTIFICATE.md` entry for run 49155431960.

`python3 tools/progress.py` recomputes PROGRESS.md from this table.

## Order of the remaining steps

R01a, R01b, R02, R03, R04, R05, R06, R07, R08, R09, R10, R11, R12, R13, R14, R15, R16, R17.
Reasons: R01a and R01b close a data-safety gap. R02 to R05 are the most used daily features still missing. R06 and R07 change the editor core, so they come after the basics are verified. R08 (keymap refactor) comes after most shortcuts exist so it can be regression-tested once. R09 to R14 round out project, git and language support. R15 to R17 harden and hand over.
Each step is small enough to test alone. The loop for every step: build, QA tests it alone, QA runs the regression suite, the operator marks it Verified and refreshes PROGRESS.md, then the next step starts.

## Step specifications

### F01 Native editor, tabs, open/save via SAF (3.1 points)
Acceptance:
- Open a file with Ctrl+O, edit, Ctrl+S saves to the same file (re-open shows changes)
- Ctrl+N new tab, Ctrl+W closes, dirty tab needs a second Ctrl+W to discard
- Ctrl+Tab / Alt+1..9 switch tabs; closing the last tab leaves an empty tab

### F02 Syntax highlighting, 4 themes (1.6 points)
Acceptance:
- Python, Kotlin, Java, JS, JSON, XML, HTML, CSS, Markdown, Shell are coloured
- Ctrl+Alt+T cycles 4 themes and the choice survives restart

### F03 File tree, quick open (fuzzy) (1.6 points)
Acceptance:
- Ctrl+Shift+O picks a folder; Ctrl+B shows and hides the tree; Ctrl+Shift+E puts the keyboard in the tree, then arrows move the selection and expand/collapse a folder, and Enter opens the selected file
- Ctrl+P finds a file by fuzzy name in a 5000-file folder in under 1 s

### F04 Find / replace / go to line (1.2 points)
Acceptance:
- Ctrl+F highlights matches, Enter/Shift+Enter move; Alt+C case, Alt+R regex
- Ctrl+H replace one and Ctrl+Enter replace all; one Ctrl+Z undoes the replace-all
- Ctrl+G jumps to a line number

### F05 Python completion (jedi) (3.1 points)
Acceptance:
- Typing `os.pa` in a .py tab offers path completions within 2 s of the runtime being ready
- No crash if the runtime is still starting

### F06b Terminal frame judgement (0.2 points)
Acceptance:
- The terminal's font and size are readable on the frame the run captures: monospace, the editor's scale, no clipped glyphs (GT8, a required judgement)

Why it is its own step: a step that carries one manual clause is a mixed declaration, and a mixed declaration is counted in neither subtotal - so one judgement row would hold all of F06's measurable clauses at zero. The judgement is a real acceptance criterion and keeps its own weight. It is not, and never becomes, part of the instrument total.

### F06 Terminal + SSH key login, pinned host key (5.0 points)
Acceptance:
- `key` prints and copies a public key; the private key never appears in logs or UI
- `ssh user@host` with the key opens a shell; typing, Ctrl+C, arrows, vim/htop render
- A changed host key refuses to connect until `forget`
- Ctrl+J hides/shows the panel without dropping the session; rotation keeps it

### F07 SFTP browse / edit / save remote files (2.0 points)
Acceptance:
- Ctrl+Shift+R lists a server folder; Enter opens a file in a tab
- Ctrl+S uploads; if the server copy changed since open, a warning needs a second Ctrl+S
- Files over 2 MB are refused with a message

### F08 Command palette (0.6 points)
Acceptance:
- Ctrl+Shift+P fuzzy-matches commands and shows their shortcuts; Enter runs; Esc closes
- Every command listed actually runs (smoke-run each once)

### F09 Find in files (local) and grep on server (1.2 points)
Acceptance:
- Ctrl+Shift+F searches the open folder, Enter on a hit opens at the right line
- Alt+G greps the server folder; hits open the remote file at the line

### F10 Line commands, Ctrl+D, wrap, zoom (1.2 points)
Acceptance:
- Ctrl+/ comment toggle, Alt+Up/Down move, Shift+Alt+Up/Down duplicate, Ctrl+Shift+K delete, Ctrl+]/[ indent
- Ctrl+D select next occurrence, Ctrl+L select line, Alt+Z wrap, Ctrl+=/- zoom (kept after restart)
- Each edit is one undo step

### F11 Diagnostics (pyflakes, JSON, brackets) + Problems list (1.2 points)
Acceptance:
- A syntax error in .py shows a red squiggle within 2 s and in the status bar count
- Ctrl+Shift+M lists problems; Enter jumps to the line
- Fixing the error clears the squiggle

### F12 Git on the VPS: status, diff, commit, pull, push, log (1.0 points)
Acceptance:
- Ctrl+Shift+G shows branch and changed files for the browsed server folder; Enter shows the diff
- Commit, pull, push, log commands show their output in a tab

### F13 Extra language grammars (0.6 points)
Acceptance:
- C, C++, Go, Rust, TypeScript, YAML, TOML, SQL, Dockerfile files are coloured (visual check per language)

### F14 Python LSP: hover, definition, references, rename, outline, format (5.2 points)
Acceptance:
- Alt+H hover shows docs; F12 jumps to a definition in the same file; Shift+F12 lists references
- F2 renames a local symbol; Alt+O lists symbols; Alt+Shift+F formats (black)
- First request after app start works (server warm-up) and a dead server restarts

### F15 Snippets with tab stops (1.2 points)
Acceptance:
- `def`+Tab expands; Tab/Shift+Tab move between stops; Esc ends the session
- Switching tab or closing cancels the session

### F16 Markdown preview (0.9 points)
Acceptance:
- Ctrl+Shift+V renders headings, lists, code blocks, tables, links; Esc returns

### F17 settings.json tab with live apply (0.6 points)
Acceptance:
- Ctrl+, opens it; editing fontSize/tabSize/theme/wordWrap/autosave and Ctrl+S applies at once and survives restart
- Note (audit, 2026-11-29): `insertSpaces` and `autosaveDelayMs` are parsed and stored but have no effect yet. `autosave` is on/off only and saves when the app goes to background.
- Invalid values are clamped with a message, never a crash

### F18 Bracket jump, outline for all languages (0.6 points)
Acceptance:
- Ctrl+Shift+\ jumps to the matching bracket and ignores brackets in strings and comments
- Alt+O works in Kotlin, Java, JS, TS, Go, Rust, C, shell, SQL, Markdown, YAML, TOML, Dockerfile

### F19 Encoding and CRLF safety (1.3 points)
Acceptance:
- A CRLF file keeps CRLF after edit and save (byte compare)
- A UTF-8 BOM, UTF-16 and windows-1252 file round-trips; a binary file is refused
- Status bar shows encoding and line ending; Reopen with Encoding works

### F20 Hot exit, session restore, autosave (0.8 points)
Acceptance:
- Kill the app with unsaved untitled and edited tabs; they return on next start
- Autosave toggle saves local files when the app goes to background

### F21 Emulator build (x86_64) and logcat hooks (0.3 points)
Acceptance:
- APK installs on an x86_64 emulator; logcat tag KeyPort shows python/lsp/ssh/sftp lines

### F22 CI, release flow, license, docs (1.5 points)
Acceptance:
- Every push builds in CI; a release has a working direct APK URL
- LICENSE (MIT), THIRD_PARTY.md, README, KEYMAP, ARCHITECTURE match the code

### R01a Large file policy, light mode, capped preview, remote encoding (0.8 points)
Acceptance:
- Files over 1 MB open in light mode (no highlight, LSP, diagnostics, outline); status bar shows "light mode"
- Files over 8 MB never load whole into the editor
- Remote files keep CRLF and encoding on save (byte compare)

### R01b Windowed viewer for files over 8 MB (1.3 points)
Acceptance:
- A 100 MB log opens in the read-only viewer within 10 s of copy time, with no ANR and no memory growth beyond the sparse index
- Up/Down, PgUp/PgDn, Home/End scroll; Ctrl+G jumps to a line; "/" finds case-insensitively and "n" goes to the next match; Esc closes
- Line numbers are correct on a file with CRLF and with a last line without a newline; lines over 400 chars are cut with an ellipsis
- Works for local files (SAF) and server files (downloaded to cache); opening a second big file replaces the cache copy

### R02 LSP completion popup and signature help (3.1 points)
Note: the editor already shows a jedi-backed completion popup (F05) with Up/Down/Enter handled by the editor widget. R02 completes it.
Acceptance:
- Ctrl+Space opens the completion popup on demand in any language (word completion) and in Python (jedi); Up/Down/Enter accept, Esc closes
- Inside call parentheses in a Python file a signature bar shows the function signature and the current argument within 1 s of a pause; it clears when the call closes, on Esc, or in a non-Python tab
- Popup and signature bar never block typing, never fire in strings or comments incorrectly enough to crash, and coexist with snippets (Tab) and the hover bar
- No key is swallowed when the popup is closed

### R03 Local tree file operations, recent files and folders (1.0 points)
Acceptance:
- In the tree (Ctrl+Shift+E to focus): n new file, Shift+N new folder, F2 rename, Delete delete (type y to confirm), c copy relative path, r refresh; all by keyboard, tree refreshes keeping expanded folders
- Renaming a file that is open updates its tab; deleting an open file keeps the tab text and says so
- Ctrl+E lists the last 20 files, "Go: Recent Folders" in the palette lists the last 20 folders; picking one opens it
- Unsaved-tab hot copy is written to a temp file and renamed (no window where the copy is missing)

### R04 Remote folder in sidebar tree with create / rename / delete (1.6 points)
Acceptance:
- Alt+E (or palette) shows the server folder (last browsed with Ctrl+Shift+R, else the home folder) in the sidebar; Alt+E again returns to the local tree
- Up/Down, Right expand, Left collapse or go to parent, Enter opens a file in a tab or toggles a folder
- n new file, Shift+N new folder, F2 rename (open tab follows), Delete delete (type y; folders must be empty), c copy path, r refresh keeping expanded folders
- Failed operations show a message and leave the tree usable; Alt+P quick open still works
- Renaming or deleting a local file also fixes the recent-files list

### R05 Multiple terminals, selection, search, auto reconnect (3.6 points)
Acceptance:
- Ctrl+Shift+` opens a second (third, ...) terminal; Ctrl+PgUp/PgDn switch; Ctrl+Shift+W closes; each keeps its own SSH session and scrollback; a header shows "n/total" and the connected target
- Ctrl+Shift+Space enters copy mode: arrows/hjkl move, Space or v starts a selection, Enter or y copies to the clipboard, Esc exits; the selection is highlighted
- Ctrl+Shift+F (or "/" in copy mode) searches the scrollback case-insensitively; n and N go to next and previous match; no match shows a message
- After an SSH connection drops, the terminal says so and Enter reconnects to the same target; typing 'ssh' still works
- Normal typing, Ctrl+C, Shift+PgUp/PgDn scroll, Ctrl+Shift+V paste still work in every terminal

### R06 Split editor (side by side) (5.2 points)
Acceptance:
- Ctrl+\ splits the editor: the current file shows in a second pane (side by side on wide screens, stacked on narrow ones); Ctrl+\ again closes the second pane
- Ctrl+1 and Ctrl+2 move focus between panes; the focused pane has a blue border; tab switching, opening files, Ctrl+S and every edit command act on the focused pane
- The same file open in both panes stays in sync (one shared text and undo history); different files in each pane work independently
- Closing the tab shown in the other pane closes the split; no crash on rotate or on toggling the split repeatedly
- Not in this step: restoring the split after the app is killed (the open tabs are restored, the split is not)

### R07 Multi-cursor (8.0 points)
Acceptance:
- Ctrl+Alt+Down/Up adds a cursor on the next/previous line; Ctrl+D adds the next occurrence as a real cursor
- Typing, deleting, paste, undo act on all cursors; Esc returns to one

### R08 Keymap dispatcher and user keybindings.json (3.1 points)
Acceptance:
- All shortcuts route through one keymap table with ids; keybindings.json overrides and removes bindings
- A conflict list is shown; a cheat-sheet command lists every binding; existing shortcuts behave exactly as before (full regression)

### R09 Replace in files, regex search (1.2 points)
Acceptance:
- Find in files accepts regex and case options; replace across files with a preview list and one-step confirm
- Works for local and server folders; skips binary and huge files

### R10 Tasks and run configs (1.6 points)
Acceptance:
- A tasks file (or palette) runs a command in the terminal in the project folder; `Run current file` for .py/.js/.sh
- Output errors of the form file:line link back to the file

### R11 Git depth: stage/unstage, gutter marks, blame, branches (3.6 points)
Acceptance:
- Stage and unstage files, commit staged; switch and create branches
- Gutter marks for added/changed/deleted lines in the open server file; blame for the current line

### R12 LSP for TypeScript, Go, Kotlin over SSH (6.3 points)
Acceptance:
- A language server running on the VPS is reached over an SSH channel; hover, definition, diagnostics work for at least TypeScript and Go
- Missing server shows a clear message with the install command

### R13 Code folding and breadcrumbs (2.5 points)
Acceptance:
- Fold/unfold blocks by keyboard (Ctrl+Shift+[ and ]); breadcrumbs show the current symbol path

### R14 Debugging basics (1.6 points)
Acceptance:
- Run a Python file under pdb in the terminal with breakpoint toggle (F9) and step keys wired to the terminal

### R15 Arabic text, RTL, IME, tablet and foldable layout (3.1 points)
Acceptance:
- Arabic text in comments and strings renders and edits correctly; soft keyboard and hardware keyboard both type
- Layout is usable on a tablet width and in split-screen

### R16 Performance and stability pass (2.7 points)
Acceptance:
- Cold start under 3 s on a mid phone; a 5000-file folder does not freeze; 30 minutes of mixed use with no crash or ANR; memory stays stable

### R17 Final acceptance (1.8 points)

### R18 Keyboard-first landscape workflow on one build (0.9 points)
Acceptance:
- The project folder is open and the tree shows it, with the picker driven by keys
- File: Open Subfolder moves the project root into the child folder
- The granted root is a keyboard destination in the picker, and choosing it moves the project back without a new grant and without the system picker
- The chosen root is restored with the folder after the app is killed and started again
- A switch is refused while a tab has unsaved edits, and the root does not move
- A switch with a terminal already open says on screen that terminals keep the folder they started in, and names the chord
- A command already running in the local shell is still running after the switch
- A terminal opened after the switch starts in the child folder

### R19 First authorization by finger, and a physical keyboard (0.4 points)
Acceptance:
- The SAF folder grant made with a finger on the system picker, on his phone
- Every R18 leg repeated on a physical Bluetooth keyboard
- The emulator can measure neither, so this step is attested rather than instrumented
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

### R18 Keyboard-first landscape workflow on one build (0.9 points)

The first step of the plan he approved. Until this row existed the table had no line for it, so the first step of the plan could
never earn a point however well it was measured.

Acceptance criteria, each one asserted by a row that fails on a broken build, all nine on ONE build:
- the project folder is open and the tree shows it, with the picker driven by keys (SUB-OPEN)
- File: Open Subfolder moves the project root into the child folder (SUB-SWITCH); the granted root is a keyboard destination in
  the picker and choosing it moves the project back without a new grant and without the system picker (SUB-BACK); the chosen root
  is restored with the folder after the app is killed and started again (RD-SWITCH, RD-RESTART)
- a switch is refused while a tab has unsaved edits and the root does not move (RD-DIRTY, witness the app's own folder.dirty event)
- a switch with a terminal already open says on screen that terminals keep the folder they started in and names the chord that
  opens one in the new root, without naming a path for the running shell (TERM-EXPLICIT)
- a command already running in the local shell is still running after the switch (TERM-CONTINUES), and a terminal opened after
  the switch starts in the child folder (TERM-NEWROOT)

WHAT IS NOT IN THIS STEP, and is not thereby dropped: the criteria above are exactly what those nine rows assert. The folder grant
made with a finger and the workflow repeated on a physical keyboard are NOT among them, because no row here measures either - the
emulator has no finger and no Bluetooth keyboard. They are R19, unverified, with their own weight, so that this step cannot certify
more than the feature does.

### R19 First authorization by finger, and a physical keyboard (0.4 points)

Unverified, and it cannot be verified by the emulator: the emulator cannot tap a system picker with a finger and has no Bluetooth
keyboard. It is written down so that the difference between what R18 proves and what he actually needs is a line in this table
rather than a silence.

Acceptance criteria, to be measured on his phone:
- the granted folder is opened for the first time by finger through the system picker, with no adb appops pre-grant and no run-as
- every R18 leg is repeated on a physical keyboard over Bluetooth: open, switch root, back to root, restart, the dirty refusal, the
  terminal notice, the running command, the new terminal's root
- the R18 rows and these agree: a leg that passes in the emulator and fails on the phone is a defect in this step, not in R18

### UX1 App chrome: link, welcome, binary, settings, menu (2.0 points)

A step of its own because these five surfaces were built, shipped and never written down as a step, so nothing in this
plan owned them and no row that measured them could name an owner. The row is in QA_MATRIX.md as `UX1 chrome`.

Acceptance:
- the link screen's Close button exits and its Remote server radio does not select (UX1-LINK, frame judged)
- first launch shows a Welcome tab; Ctrl+W leaves no Welcome that respawns, and the untitled tab it leaves stays
  (UX1-WELCOME, UX1-WELCOME-UNTITLED)
- landscape Welcome shows the never-show link unscrolled, and tapping it then restarting shows no Welcome (UX1-WELCOME2)
- small and big binary files ask first, and the viewer's on-screen close works (UX1-BINARY)
- tapping quietlight re-colors the editor behind the panel at once (UX1-SETTINGS)
- the menu bar reports all eleven groups and a defined overflow state in landscape and portrait, read from the
  menu-row log line (UX1-MENU-BAR), and the bar itself agrees when counted across its own scroll (MB1)
- every menu group fits above the nav bar in both orientations (UX1-MENU, frame judged)

### UX2 Status bar and menu bar (1.1 points)

The bars around the editor, in the same position: built and never owned. The row is in QA_MATRIX.md as `UX2 bars and
menu bar`.

Acceptance:
- palette, find and go-to-line each show an on-screen Close that returns to the editor: the node is present before the
  tap, gone after it, and the caret moved (UX2-EXITS)
- F10 opens a menu group at all, then Right x4 opens View and Right x8 opens Terminal with its bar label on screen
  (UX2-MENUSCROLL-PRE, UX2-MENUSCROLL)
- the editor's top edge does not move when the soft keyboard opens (UX2-KBSHIFT)
- chrome above the editor is measured in dp with and without the keyboard, with the editor's height beside it
  (UX2-CHROME)
- no fold arrow is drawn in the menu bar's own band when the editor is scrolled (UX2-CLIPARROW, frame judged)
- the Settings panel's last row is not clipped by the nav bar (UX2-SETTINGS, frame judged)

### F23 All-files access permission flow (1.6 points)

Its own step because the fifteen `GAP-FS` rows in QA_MATRIX.md measure it and nothing owned them: the manifest permission,
the prompt and its once-only behaviour, the denied banner, the grant and the revoke, and the portrait and landscape
layouts that hold them. Until this step existed those rows were emitted, run and unowned, so a regression in the flow
moved no weight.

Acceptance:
- the APK declares MANAGE_EXTERNAL_STORAGE, read from the APK's own manifest; a run whose aapt2 was not found says so
  rather than passing (GAP-FS-MANIFEST)
- with no grant and a folder picked, the "Allow all files access?" dialog shows and its message names read and write
  (GAP-FS-PROMPT); Not now leaves no dialog behind and picking the folder again shows no second one (GAP-FS-PROMPT-ONCE);
  rotated into portrait it is the same prompt at the portrait display size (GAP-FS-PROMPT-PORT)
- with no grant the terminal still opens, the banner says "read and write shared storage" and its link opens the system
  screen (GAP-FS-DENIED), in portrait too (GAP-FS-DENIED-PORT); with the grant the banner's own state changes
  (GAP-FS-BANNER-GRANTED)
- after the grant, `ls` lists the file in the project folder and `cat` reads its content (GAP-FS-READ); the revoke is
  measured or named as not measured when the terminal showed no prompt, because a run that typed nothing is not a
  verdict (GAP-FS-REVOKE)
- the palette command carries the new wording, read and write /sdcard for the terminal and for files (GAP-FS-PALETTE)
- portrait at font scale 1.3 with the drawer open keeps every node and puts the tree below the header (GAP-FS-PORT-F13);
  with no terminal showing the tree's top sits above where the terminal header would be (GAP-FS-PORT-NOTERM); with the
  drawer open the header and the banner do not overlap the tree (GAP-FS-PORT-OVERLAP); the banner sentence wraps to two
  lines against the landscape one (GAP-FS-PORT-BANNER-WRAP)
- landscape shows the explorer and the terminal side by side rather than as a drawer, with both bounds read
  (GAP-FS-LAND-PANES)

### F24 Link, room and guest pairing (3.1 points)

Its own step because twelve rows measure this surface and no step owned them: the
pairing code and the mode a joining device gets, the protected transport and its
attempt limit, USB mode, the guest's join path, and project mode streaming a host
window to a guest with its input frames. The app has all of it; the plan had no row
for it, so a regression in pairing moved no weight. The row is in QA_MATRIX.md as
`F24 link, room and guest pairing`.

Sizing: 6 days, risk 3, test 3. Risk is 3 because the transport is authenticated and
attempt-limited, which is security-sensitive work rather than UI, and test is 3
because most of these rows need two devices or a loopback self-test and several are
frame judgements.

Acceptance:
- pairing asks which mode a joining device gets, terminal or project, and the room
  opens with its six-digit code on screen (LINK0, LINK0b); the client side shows its
  pairing screen with a code field and a link button (LINK0c)
- the pairing self-test rejects a wrong code, links on the right one and streams a
  screen frame (LINK1); the transport rejects a wrong proof after pairing, so no
  plain-TCP session exists (LINK5); five wrong codes lock new joins for a minute
  even with the right code (LINK7)
- a room takes a second device: a terminal-only guest is refused project files and
  reads them once promoted, with access enforced on the host (LINK3)
- client pairing offers three connection types, with the remote one marked as coming
  with the server (LINK8), and USB mode waits for the cable and explains tethering
  rather than failing silently (LINK9)
- project mode tells a promoted guest its level, sends a JPEG of the host window,
  accepts its touch and key frames, and re-routes it to the terminal screen on
  demotion (LINK10)
- the guest path is reachable: the Remote menu carries Join as Guest and tapping it
  opens the guest pairing screen (GUEST1), and the manifest declares exactly one
  launcher activity (GUEST0)
