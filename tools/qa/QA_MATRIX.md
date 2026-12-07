# KeyPort QA coverage matrix

Feature inventory comes from `ROADMAP.md` (F01-F22 and R01-R17, each with written acceptance
criteria) plus the touch behaviours the user reported on s4. The row IDs are the checks that
actually assert something on a device; MANUAL rows are screenshot judgements and never count
as verified.

Legend: kbd = hardware keys through adb, touch = finger input (Maestro or adb tap/swipe),
sh = shell/ssh side effects, visual = screenshot judgement only.

## Counting rows

Two denominators, and a number is ambiguous until it says which one it uses:

- **per ID** - coverage: how many distinct checks a document names. `ROW_INDEX.md` lists every ID once,
  by design, and `doc_rows_check.py` counts this way.
- **per emission** - how many rows actually ran. A row script can emit one ID more than once, and
  `run_f01_f22.sh` does it heavily: 105 emissions over 33 IDs at cde670a, with F10 nine times under the
  single ID the table below names.

The gate's verdict does not depend on this: `GATE_STRICT` greps `| FAIL |` lines, so a failing emission
reds the leg whatever ID it carries. What a per-ID tally cannot do is tell a passing assertion from a
failing one that shares its ID. The `Checks` column below is per ID and its `xN` multipliers are
hand-kept, not generated, so they are not emission counts either.

| Feature | What it covers | kbd | touch | sh | Checks |
| --- | --- | --- | --- | --- | --- |
| F01 editor, tabs, SAF open/save | start, type, Ctrl+N/W, tab strip, open via picker | y | y | - | F01-CLEAN-START, F01-TYPING, F01-NEWTAB, F01-CLOSETAB, F01-NEWTAB-STATUS, TABS-NINTH, TABS-NEW-IN-VIEW, EF19, EF20, TV1-TV3, GT3, MA01, MA03, MA06 |
| F02 syntax colours, 4 themes | Ctrl+Alt+T cycle | y | - | - | F17-SETTINGS, F17-THEME, F17-WRAP-ZOOM theme row (MANUAL, visual) |
| F03 file tree, quick open | folder via picker, Ctrl+P fuzzy, row tap | y | y | - | F03, TREE, MA08 |
| F04 find / replace / go to line | Ctrl+F, Ctrl+H, Ctrl+Enter, Ctrl+G | y | - | - | F04-GOTO, F04-REPLACE-ALL, F04-FIND, EF05 |
| F05 Python completion (jedi) | Ctrl+Space after os.getc | y | - | - | F05 |
| F06 terminal + SSH, no host-key row yet | key, ssh, focus, scroll, real shell, multi terminal | y | y | y | F06-FOCUS, F06-KEYGEN, F06-SSH, TT0-TT6, TXT0-TXT5 (terminal text off the pane's accessibility node), TXT-OPEN, TXT-ROUTE (the two route rows a build without the node must keep green), GT5-GT8, HF4, R05-SECOND, R05-SWITCH, R05-COPYMODE, R05-CLOSE, R05-CTRLC, MA02, MA03, MA04 |
| F07 SFTP browse / edit / save | palette open, edit, save, CRLF kept | y | - | y | F11-UNDEFINED, F11-JSON, F11-BRACKET, F12-REMOTE-END, F12-REMOTE-TYPE, F12-REMOTE-CRLF |
| F08 command palette | open, filter, run a command | y | y | - | F08-PALETTE, F08-RUN, EF12, EF13, MA07 |
| F09 find in files / server grep | Ctrl+Shift+F, Alt+G | y | - | - | F09-SERVER-GREP, F09-GREP-ROW, F09-FIND-FILES, F11-UNDEFINED, F11-JSON, F11-BRACKET (Alt+E) |
| F10 line commands, wrap, zoom | move/duplicate/delete/indent, Ctrl+D, wrap, zoom | y | - | - | F10-SAF-PICKER, F10-MOVE-DOWN, F10-MOVE-UNDO, F10-DUPLICATE, F10-DELETE-LINE, F10-WRAP, F10-FONT, F10-INDENT, F10-OUTDENT, EF01-EF03, EF06, EF07, EF09, EF10 |
| F11 diagnostics + Problems | pyflakes squiggle, Ctrl+Shift+M | y | - | - | F11-UNDEFINED, F11-JSON, F11-BRACKET, EF14 |
| F12 git on the server | status list, diff, commit output | y | - | y | F13-GIT-LIST, F13-NOGRAMMAR (git status row) |
| F13 extra grammars | colours per language, and a missing grammar file named rather than silently dropped | y | - | - | F13ABSENT-MISSING and F13ABSENT-CONTROL (with the two mutation controls: grammars-absent.patch and grammars-missing-grammar.patch delete the index and one grammar file it points at; the intact branch is their control) |
| F14 Python LSP | hover, definition, rename, format | y | - | - | F14-HOVER, F14-DEFINITION, F14-RENAME, F14-FORMAT |
| F15 snippets with tab stops | for<Tab>, stops, Esc | y | - | - | F15-PREVIEW, F15-SNIPPET, F15-SNIPPET-B |
| F16 markdown preview | Ctrl+Shift+V renders | y | - | - | F15-PREVIEW, F15-SNIPPET, F15-SNIPPET-B (md preview row) |
| F17 settings.json live apply | Ctrl+,, autosave, keys | y | - | - | F17-SETTINGS, F17-THEME, F17-WRAP-ZOOM, EF17, EF18 |
| F18 bracket jump, outline | Ctrl+Shift+\ | y | - | - | F18-BRACKET, F18-OUTLINE, BRACKET-JUMP-CHANNEL (PRECONDITION: channel=ready counted from logcat before the four cases, resn so MANUAL with NO-SIGNAL and never a pass - a stale or release build says it measured nothing instead of reporting bracket findings), BRACKET-JUMP-SAME (a '[' jumps to its partner), BRACKET-JUMP-STRING and BRACKET-JUMP-COMMENT (a bracket inside a string or a comment must not jump), BRACKET-JUMP-NONE (the 's' of s$U(p[q]r) must not jump) - all four in one pass, so case 1 is the positive control for cases 2-4 and no mutation build is needed |
| F19 encoding and CRLF | byte-exact save, windows-1252, Change-line-ending both directions (LF->CRLF, CRLF->LF) | y | - | y | F19-LF, F19-CRLF, F12-REMOTE-END, F12-REMOTE-TYPE, F12-REMOTE-CRLF |
| F20 hot exit, restore, rotate | kill and restore, background, rotate | y | y | - | F20-SETTINGS-RESTORE, F20-ROTATE-RESUME, F20-HOTEXIT, HF2, HF3, MA09 |
| F21 emulator build, logcat | install, KeyPort tag lines | y | - | - | F21-LOGTAG, F21-ABI |
| F22 CI and release | every push builds, gate runs | - | - | - | build.yml, qa-gate.yml |
| R01a large file policy | 2 MB light mode, 12 MB read-only | y | - | - | R01-SAF-2MB, R01-SAF-12MB |
| R01b windowed viewer | Ctrl+G in a 12 MB file | y | - | - | R01B-GOTO, R01B-MODE, R01B-TRUNC, R01B-SCROLL, R01B-FIND, R01B-TAIL, R01B-REFUSED |
| R02 completion popup, signature | signature bar for len( | y | - | - | F16 (signature row) |
| R03 tree file operations | n / Shift+N / F2 / Delete / c / r, recents | y | - | y | TREE (tap); T03 x10 (kbd ops asserted on disk + dump; toasts judged in frames) |
| R04 remote tree in sidebar | Alt+E, remote open/create/rename/delete, focus | y | - | y | F11-UNDEFINED, F11-JSON, F11-BRACKET (Alt+E); T04 x11 (open asserts server content; ops asserted on the server; TREEFOCUS keeps the tree focused) |
| R05 multiple terminals, copy mode | second terminal, switch, copy, search, close | y | - | - | R05-SECOND, R05-SWITCH, R05-COPYMODE, R05-CLOSE, R05-CTRLC |
| R06 split editor | Ctrl+\\, Ctrl+1/2, shared doc, rotate | y | - | - | R06-SPLIT-MIRROR, R06-CURSOR, R06-UNDO, R06-CLOSE-PANE, R06-ROTATE, R06-TOGGLE-RAPID, R06-TERMINAL, R06-TYPE-AFTER-TOGGLE, R06-CARET, R06-TYPE-RIGHT, R06-TYPE-LEFT, R06-TYPE-AFTER-CLOSE |
| R07 multi-cursor | Ctrl+Alt+Down, Ctrl+D, undo, Esc | y | - | - | R07-MULTI-TYPE, R07-MULTI-UNDO, R07-BACKSPACE, R07-ESC, R07-CTRL-D, R07-CTRL-D-UNDO, RT-MC (status line says (N selected) [K carets], and the drawn selection is counted in pixels against a one-caret control), RT-MC-LTR (the same model check on LTR lines) |
| R08 keymap, keybindings.json | user bindings, removal, regression | y | - | - | R08-CTRLK-SHELL, R08-KEYBINDINGS, R08-KEYBINDINGS-PRE, R08-USER-BINDING, R08-REMOVE-DEFAULT, R08-RESTORED |
| R09 replace in files | plan, apply, undo byte-exact | y | - | - | R09-REPLACE, R09-UNDO |
| R10 tasks and run configs | run a command in the terminal | - | - | - | none |
| R11 git depth | stage, gutter, blame, branches | - | - | - | not built |
| R12 LSP over SSH | TS and Go servers on the runner: diagnostics, definition across server files, member completion, outline, rename, format (TS); diagnostics and definition (Go) | y | - | y | R12PRE R12INSTALL R12-DIAG R12-DEF R12-COMP R12-OUTLINE R12-RENAME R12-FORMAT R12-GO-DIAG R12-GO-DEF R12-HOVER (panel text from the dump, Esc closes) |
| R13 folding, breadcrumbs | Ctrl+Shift+[ ] | y | - | - | L5 (landscape fold chip), FOLD rows |
| R14 debugging | pdb, F9 | - | - | - | not built |
| R15 Arabic, IME, tablet, foldable | Arabic typing, rotate, landscape, fold | y | y | - | HF2, HF3, L1-L9, R15a-VIEW-TEXT, R15a-VIEW-FILE, R15a-COLD, R15a-WARM, R15a-REOPEN, R15a-PYSTATUS, R15a-BACK, R15a-ARABIC-WRAP, R15a-ARABIC-CARET, R15a-WIDTH, R15a-SPLIT, FOLD0, FOLD1, FOLD2, FOLD3-TYPE, FOLD3-REPLACE, FOLD4, FOLD5, FOLD6, FOLD7, FOLD8, FOLD9, FOLD10, FOLD11, FOLD12-FOLD, FOLD12-UNFOLD, FOLD12-DOWN, FOLD12-MARKER, FOLD12-CARET, FOLD13, FOLD14, MA09, MA10 |
| R16 performance and stability | cold start, 5000 files, 30 min, memory | y | - | - | R16a-COLD-MEDIAN, R16a-COLD-STATUSBAR, R16a-TREE-5000, R16a-QUICKOPEN, R16a-QUICKOPEN-100, R16a-TREE-SCROLL, R16a-THEME-CYCLE, R16a-THEME-SURVIVE, R16a-SOAK |
| R17 final acceptance | the user's own daily checklist | - | - | - | his sign-off, not automatable |
| UX1 chrome (link, welcome, binary, settings, menu) | link screen Close, Welcome once + never-show, binary-file prompt, settings apply live, menu dropdowns fit and scroll | y | - | - | UX1-LINK, UX1-WELCOME, UX1-WELCOME2, UX1-BINARY, UX1-SETTINGS, UX1-MENU-BAR (eleven groups and the overflow state from the menu-row log line), MB1 (the same eleven groups counted off the bar itself across its own scroll), UX1-MENU (MANUAL, visual: the dropdown above the nav bar has no signal) |
| UX2 bars and menu bar | palette/find/go-to Close returns to the editor, menu bar follows the open group, chrome budget, settings panel, chevron | y | - | - | UX2-EXITS (Close node present before the tap, gone after, caret moves a line), UX2-MENUSCROLL (the open group's own item nodes after each Right), UX2-MENUSCROLL-PRE (the precondition: F10-SAF-PICKER, F10-MOVE-DOWN, F10-MOVE-UNDO, F10-DUPLICATE, F10-DELETE-LINE, F10-WRAP, F10-FONT, F10-INDENT, F10-OUTDENT opened a menu at all), UX2-SETTINGS (MANUAL, visual), UX2-CHROME, UX2-KBSHIFT, UX2-CLIPARROW (MANUAL, visual) |
| GAP scroll behaviour (`gap_rows.sh`) | a fast fling moves the view, comes to rest and stays put; a touch during the glide and a slow drag after it do not snap the view back to the caret line | y | - | - | GAP-FLING (frame series: glide, rest frame, and no change after it; setup and no-movement branches write NO-SIGNAL), GAP-FLING-TWICE, GAP-FLING-MIDGLIDE, GAP-FLING-DRAG (positional, each with a setup control) |

## Known gaps

- APPLYING A PATCH THAT ADDS FILES: `git apply -3` prints one line per file and then rolls the WHOLE patch back when a hunk
  targets a file that does not exist in the index, so the output reads like success and nothing changes. Use `git apply --reject`
  for anything that creates files, and read `git status --short` afterwards, not the per-file lines.
- COUNTING TESTS vs CLASSES: `grep -rho '@Test' app/src/test | wc -l` is the population EXPECTED_TESTS counts (verified: main's
  file-level total equalled the constant). It is NOT the class count - 56 files carry @Test against 69 classes - so a new test
  class is counted from the files added, not from a file total.

- F02 and F13 are visual only: nothing asserts a colour, so a broken theme or grammar would
  pass the automated gate.
- The UX1/UX2 rows above are documented here after the fact. They existed in `ux1_rows.sh` and
  `ux2_rows.sh` and were dispatched, but no line in this matrix named them, so nothing counted
  them and nothing noticed when one of them was a manual row that could have been measured.
- R03 keyboard file operations (n, Shift+N, F2, Delete, c, r) are covered by T03 x10; R04 remote ops by T04 x11.
- R10 tasks and R11/R14 are not built.
- R12's Kotlin leg is unproven (kotlin-language-server release zip, JDK, multi-minute index), backlogged.
- R02 covers the signature bar; the completion popup itself is only covered through F05/F14.
- The touch rows prove a tap lands and has an effect; they cannot judge whether the result
  looks right (font, spacing, contrast). Those stay MANUAL screenshots.
- TXT0-TXT5 read the terminal's visible text off the pane's own accessibility node, so they
  prove which characters are on screen and in what order. They cannot judge how those
  characters look: monospace, spacing and legibility stay a MANUAL screenshot judgement.
