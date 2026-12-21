# KeyPort feature inventory and QA coverage (from the 98 palette commands, manifest, Settings.kt, key handling at d5eb0ed)
Legend: PASS-run = a script row asserts it and it has passed on an emulator run; ROW = row written, not yet run; MANUAL = screenshot judgement only; NONE = no test. "touch" = finger input, "kbd" = hardware keys via adb. Nothing here is Verified until QA runs it alone and with earlier steps on a device.

| Area | Features | kbd | touch | Script / rows | Status |
| --- | --- | --- | --- | --- | --- |
| Launch | clean start, welcome panel, session restore, hot exit | y | - | run_f01_f22 F01-*, F20-*; qa_touch HF0 | PASS-run (F01-*, F20-*), ROW (HF0) |
| All-files access | first run with no grant: Ctrl+Shift+O opens the picker, and a folder picked without the grant gets the app's own explanation - what the grant covers, what stays closed, what declining leaves working - with both buttons, and no Settings jump the app did not put a sentence in front of | y | - | r03_tab_rows.sh AF-FIRSTOPEN, AF-FIRSTOPEN-EXPLAIN | PASS-run (AF-FIRSTOPEN, run 47871215653), ROW (AF-FIRSTOPEN-EXPLAIN) |
| Editing | type, Backspace, Enter, select all, undo/redo | y | tap caret | type and selection-replace: EF06 (Ctrl+L, typing replaces the line, Ln/Col checked) and HF1 (typing on first launch reaches the editor); select all: EF07 (Ctrl+A, typing replaces everything); undo/redo: EF08u (Ctrl+Z restores the text, Ctrl+Y redoes it); Backspace deleting one character on the hardware-key path: AR-BACKSPACE-LAND (landscape, land=1 required, IME dismissed: one Backspace drops the caret column by exactly one and the saved line loses exactly one letter, a second the next, two undos restore); the soft-keyboard path is claimed by no machine row - the only row that says it is AR-SOFTKEY-HAND, a manual hand test, because the runner's Gboard has no Arabic subtype and adb cannot inject non-ASCII; plain Enter as a newline: ACCEPT-ESC (Enter with the completion popup closed gives Ln+1 Col 1, read from the status line - that row reads no text) and ACCEPT-FILE-FOO-DOT for the text of the line above (it greps the saved buffer for `^foo\.$` and requires exactly one; in a shard where ESC did not run it reports NO-SIGNAL by name rather than passing on a count nobody took), also ACCEPT-Z and ACCEPT-ZZ (status line; ACCEPT-FILE greps `^z$` and `^foo\.zz$` for those two). Not cited: EF08 is a manual row that defers to e2e_flows and asserts nothing, GT1 measures touch caret placement rather than an edit. The e2e names E1-E7 are declared nowhere in this repo and the doc's only per-id statement about them is that E2 covers find/replace, so they stay marked <!-- gap: E1-E7 --> | PASS-run, ROW |
| Editing | duplicate, delete, move line, indent, comment, select next/line | y | - | run_f01_f22 F10-* (move), R07-*; qa_features EF01-EF03, EF06 | partial; comment NONE (needs file content read) |
| Multi-cursor | add cursor above/below, Ctrl+D, Esc | y | - | R07-* | PASS-run |
| Find / replace | Ctrl+F, Ctrl+H, replace all, flags | y | - | e2e E2; qa_features EF05 | ROW |
| Go to line / bracket / outline / block range | Ctrl+G, Ctrl+Shift+\, Alt+O | y | - | qa_features EF04; jump-bracket, outline, block range NONE | partial |
| Tabs | new, close, switch, overflow, restore | y | tap switch | F01-*, TABS-NEW-IN-VIEW, qa_touch GT3, qa_features EF19-EF20 | PASS-run (kbd), MANUAL (touch) |
| Files | open file (SAF), save, save as, open folder, tree, recent files/folders, Quick Open | y | tree tap | F10-*, F03, TREE; EF12, EF15 | PASS-run; Save As, Recent folders NONE |
| VIEW intent | open with KeyPort, cold/warm, session race, unreadable uri | - | - | r15a_rows (R15a-VIEW-TEXT, R15a-VIEW-FILE), qa_touch TV1-TV5 | FAIL/unknown (see the R15a-* rows), ROW |
| Large files | 2 MB light mode, 12 MB read-only viewer, goto in viewer, first lines drawn (MANUAL) | y | - | R01-SAF-2MB, R01-SAF-12MB, R01-SAF-12MB-TEXT, R01B-FIND, R01B-GOTO, R01B-MODE, R01B-REFUSED, R01B-SCROLL, R01B-TAIL, R01B-TRUNC | PASS-run |
| Encoding / line endings | CRLF keep, windows-1252, reopen with encoding, LF/CRLF commands | y | - | F19-*; commands NONE | partial |
| Settings | settings.json, keybindings.json, theme, font size, tab size, insertSpaces, wordWrap, autosave | y | - | F17-*, F20-*, R08-KEYBINDINGS, R08-USER-BINDING; qa_features EF16-EF18; fontSize/tabSize effects NONE | partial |
| Themes | cycle (Ctrl+Alt+T), lazy themes | y | - | F17-*, R16a-THEME-CYCLE, R16a-THEME-SURVIVE | PASS-run (cycle) |
| Fold | fold/unfold, all, wrap interaction, panes | y | gutter tap | fold_rows FOLD0-FOLD2, FOLD4-FOLD11, FOLD13, FOLD14, FOLD3-TYPE, FOLD3-REPLACE, FOLD12-CARET, FOLD12-DOWN, FOLD12-FOLD, FOLD12-MARKER, FOLD12-UNFOLD | PASS-run (30e); needs rerun on later builds |
| Split view | split, focus panes, shared doc | y | tap pane | R06-SPLIT-MIRROR, R06-FOCUS, R06-TERMINAL, R06-TYPE-LEFT, R06-TYPE-RIGHT; landscape L4 | PASS-run (kbd) |
| View | zoom, word wrap, sidebar, markdown preview | y | - | F15-*; qa_features EF09-EF11 | partial |
| Terminal | local prompt, focus, new/close/switch, ssh, paste, copy mode, search scrollback, scroll | y | tap, drag | F06-FOCUS, F06-KEYGEN, R05-SWITCH, R05-CLOSE; qa_touch TT*, GT5-GT8; IM-OVERLAY (instrumented OverlayImeTest: an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does - the guard is only reachable through the pane's InputConnection, so no device row can test it) | local shell is not bash (product); touch scroll absent (product) |
| SSH/SFTP | connect, browse, quick open, grep, remote edit/save, remote tree, replace | y | - | F11-*, F12-REMOTE-TYPE, R04, R09-REPLACE; no R03 SSH-browse row was ever written (uncovered) <!-- gap: R03 --> | partial; needs the QA server, not the user's VPS |
| Git (remote) | status, diff, log, blame, stage, commit, pull, push, stash, branch | y | - | status: F13-GIT-LIST (run_f01_f22.sh); log list and the commit it opens: GITCMD-* (gitcmd_rows.sh); stage one hunk, commit row, discard: PANEL-*, PALETTE-*, DISCARD-ROUTE (r11a_hunk_rows.sh); diff pane: GIT-WRAP-* (split_rows.sh). The F13-* citation this row used to carry was wrong: those are the TextMate grammar rows (f13_grammar_rows.sh), so git's coverage was one status row and nothing else | ROW (GITCMD-*), PASS-run (F13-GIT-LIST, PANEL-*/PALETTE-* in r11a_hunk_rows.sh); diff view, blame, branches, pull, push, stash still NONE |
| Python | completion, diagnostics, hover, definition, references, rename, format, outline, run, pdb debug | y | - | F11-* diag, F14-* (def, rename, format), hover; the run key and pdb need the server | partial |
| Tasks | tasks.json, run task, rerun, error jump | y | - | uncovered: the task-runner row (F8) was never written, so nothing tests this <!-- gap: F8 --> | NONE |
| Palette | open, filter, run command, scroll, selection | y | tap row | landscape L3, qa_features EF13 | PASS-run (L3 harness fixed in v3) |
| Soft keyboard | opens on tap, layout above keyboard, landscape | - | y | qa_touch GT4, TT5; landscape L6 | ROW, needs hw.keyboard=no |
| Rotation / small screens | landscape, 480dp, split-screen, fold chip | y | - | landscape v3, qa_touch HF2-HF3, R15-LAYOUT-LINE | partial |
| Performance | cold start, 5000-file tree, theme loop, soak | - | - | r16_rows (R16a-COLD-MEDIAN, R16a-SOAK, R16a-TREE-5000, R16a-QUICKOPEN, R16a-THEME-CYCLE) | not run |
| Crash/leak | logcat crash gate on every row | - | - | all scripts | PASS-run |

Not testable on the emulator: real Gboard composing/commit, multi-touch, text-selection handles, hardware back gesture, other file managers' chooser UI. Those need the user's phone.
New in this pass: qa_features.sh (EF01-EF20, keyboard sweep), qa_touch.sh (TV, TT, GT, HF), exit-1-on-FAIL in every script, MANUAL for non-assertions.

<!-- BEGIN ROW COORDINATES: generated by tools/qa/doc_citations.py, do not edit by hand -->
- ACCEPT-ESC: accept_rows.sh:185
- ACCEPT-FILE: accept_rows.sh:279
- ACCEPT-FILE-FOO-DOT: accept_rows.sh:285, accept_rows.sh:287
- ACCEPT-Z: accept_rows.sh:204
- ACCEPT-ZZ: accept_rows.sh:232
- AF-FIRSTOPEN: r03_tab_rows.sh:156
- AF-FIRSTOPEN-EXPLAIN: r03_tab_rows.sh:202
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:162
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:172
- DISCARD-ROUTE: r11a_hunk_rows.sh:362, r11a_hunk_rows.sh:374
- E1: NO DECLARATION
- E2: NO DECLARATION
- E3: NO DECLARATION
- E4: NO DECLARATION
- E5: NO DECLARATION
- E6: NO DECLARATION
- E7: NO DECLARATION
- EF01: qa_features.sh:80
- EF02: qa_features.sh:82
- EF03: qa_features.sh:84
- EF04: qa_features.sh:88
- EF05: qa_features.sh:90
- EF06: qa_features.sh:92
- EF07: qa_features.sh:94
- EF08: qa_features.sh:96
- EF08u: qa_features.sh:98
- EF09: qa_features.sh:192, qa_features.sh:194, qa_features.sh:196
- EF10: qa_features.sh:201
- EF11: qa_features.sh:203
- EF12: qa_features.sh:206
- EF13: qa_features.sh:208
- EF14: qa_features.sh:210
- EF15: qa_features.sh:212
- EF16: qa_features.sh:214
- EF17: qa_features.sh:216
- EF18: qa_features.sh:218
- EF19: qa_features.sh:221
- EF20: qa_features.sh:223
- F03: run_f01_f22.sh:2303
- F06-FOCUS: run_f01_f22.sh:1030
- F06-KEYGEN: run_f01_f22.sh:1042
- F12-REMOTE-TYPE: run_f01_f22.sh:1630
- F13-GIT-LIST: run_f01_f22.sh:1639
- F8: NO DECLARATION
- FOLD0: fold_rows.sh:247
- FOLD1: fold_rows.sh:254
- FOLD10: fold_rows.sh:308
- FOLD11: fold_rows.sh:313
- FOLD12-CARET: fold_rows.sh:348
- FOLD12-DOWN: fold_rows.sh:342
- FOLD12-FOLD: fold_rows.sh:337
- FOLD12-MARKER: fold_rows.sh:344
- FOLD12-UNFOLD: fold_rows.sh:339
- FOLD13: fold_rows.sh:354
- FOLD14: fold_rows.sh:360
- FOLD2: fold_rows.sh:259
- FOLD3-REPLACE: fold_rows.sh:266
- FOLD3-TYPE: fold_rows.sh:264
- FOLD4: fold_rows.sh:271
- FOLD5: fold_rows.sh:278
- FOLD6: fold_rows.sh:283
- FOLD7: fold_rows.sh:288
- FOLD8: fold_rows.sh:294
- FOLD9: fold_rows.sh:299
- GT1: qa_touch.sh:669
- GT3: qa_touch.sh:700
- GT4: qa_touch.sh:704
- GT5: pty_rows.sh:260, pty_rows.sh:261, qa_touch.sh:716, maestro/run_maestro.sh:199
- GT6: qa_touch.sh:725, qa_touch.sh:727, qa_touch.sh:729
- GT7: qa_touch.sh:733
- GT8: qa_touch.sh:735, maestro/run_maestro.sh:205
- HF0: qa_touch.sh:739
- HF1: qa_touch.sh:741
- HF2: qa_touch.sh:744
- HF3: qa_touch.sh:746
- IM-OVERLAY: ime_overlay_rows.sh:77, ime_overlay_rows.sh:81, ime_overlay_rows.sh:82, ime_overlay_rows.sh:109, ime_overlay_rows.sh:116, ime_overlay_rows.sh:119, ime_overlay_rows.sh:126
- L3: landscape_rows.sh:378
- L4: landscape_rows.sh:418
- L6: landscape_rows.sh:262, landscape_rows.sh:267, landscape_rows.sh:272, landscape_rows.sh:290
- R01-SAF-12MB: run_f01_f22.sh:1579
- R01-SAF-12MB-TEXT: run_f01_f22.sh:1585, run_f01_f22.sh:1587
- R01-SAF-2MB: run_f01_f22.sh:1557
- R01B-FIND: run_f01_f22.sh:2083, run_f01_f22.sh:2085
- R01B-GOTO: run_f01_f22.sh:1978, run_f01_f22.sh:1980, run_f01_f22.sh:1982
- R01B-MODE: run_f01_f22.sh:1987
- R01B-REFUSED: run_f01_f22.sh:2127, run_f01_f22.sh:2129, run_f01_f22.sh:2131
- R01B-SCROLL: run_f01_f22.sh:2015, run_f01_f22.sh:2017, run_f01_f22.sh:2019, run_f01_f22.sh:2021
- R01B-TAIL: run_f01_f22.sh:2095, run_f01_f22.sh:2097
- R01B-TRUNC: run_f01_f22.sh:1992, run_f01_f22.sh:1994
- R03: NO DECLARATION
- R04: run_f01_f22.sh:1641
- R05-CLOSE: run_f01_f22.sh:1216
- R05-SWITCH: run_f01_f22.sh:1212
- R06-FOCUS: r06_focus_rows.sh:163, r06_focus_rows.sh:166
- R06-SPLIT-MIRROR: caret_rows.sh:854, caret_rows.sh:856, caret_rows.sh:858, caret_rows.sh:860, caret_rows.sh:862, caret_rows.sh:864, caret_rows.sh:866, caret_rows.sh:868
- R06-TERMINAL: caret_rows.sh:1053, caret_rows.sh:1068, caret_rows.sh:1070, caret_rows.sh:1072, caret_rows.sh:1078
- R06-TYPE-LEFT: caret_rows.sh:1213, caret_rows.sh:1215, caret_rows.sh:1217, caret_rows.sh:1219
- R06-TYPE-RIGHT: caret_rows.sh:1203, caret_rows.sh:1205, caret_rows.sh:1207, caret_rows.sh:1209
- R08-KEYBINDINGS: run_f01_f22.sh:2325
- R08-USER-BINDING: run_f01_f22.sh:2332
- R09-REPLACE: run_f01_f22.sh:2312
- R15-LAYOUT-LINE: tablet_rows.sh:141
- R15a-VIEW-FILE: r15a_rows.sh:104
- R15a-VIEW-TEXT: r15a_rows.sh:102
- R16a-COLD-MEDIAN: r16_rows.sh:120
- R16a-QUICKOPEN: r16_rows.sh:192
- R16a-SOAK: r16_rows.sh:345
- R16a-THEME-CYCLE: r16_rows.sh:316, r16_rows.sh:318
- R16a-THEME-SURVIVE: r16_rows.sh:325, r16_rows.sh:327, r16_rows.sh:329, r16_rows.sh:331
- R16a-TREE-5000: r16_rows.sh:164, r16_rows.sh:166
- TABS-NEW-IN-VIEW: run_f01_f22.sh:2407
- TREE: run_f01_f22.sh:2374, run_f01_f22.sh:2404
- TT5: qa_touch.sh:653, qa_touch.sh:655
- TV1: qa_touch.sh:423, qa_touch.sh:424, qa_touch.sh:425
- TV2: qa_touch.sh:446, qa_touch.sh:447, qa_touch.sh:448
- TV3: qa_touch.sh:453, qa_touch.sh:454, qa_touch.sh:455
- TV4: qa_touch.sh:471, qa_touch.sh:472
- TV5: qa_touch.sh:438, qa_touch.sh:439, qa_touch.sh:440
<!-- END ROW COORDINATES -->
