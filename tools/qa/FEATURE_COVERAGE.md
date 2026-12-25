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
- ACCEPT-ESC: accept_rows.sh:199
- ACCEPT-FILE: accept_rows.sh:293
- ACCEPT-FILE-FOO-DOT: accept_rows.sh:299, accept_rows.sh:301
- ACCEPT-Z: accept_rows.sh:218
- ACCEPT-ZZ: accept_rows.sh:246
- AF-FIRSTOPEN: r03_tab_rows.sh:171
- AF-FIRSTOPEN-EXPLAIN: r03_tab_rows.sh:217
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:227
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:237
- DISCARD-ROUTE: r11a_hunk_rows.sh:424, r11a_hunk_rows.sh:435
- E1: NO DECLARATION
- E2: NO DECLARATION
- E3: NO DECLARATION
- E4: NO DECLARATION
- E5: NO DECLARATION
- E6: NO DECLARATION
- E7: NO DECLARATION
- EF01: qa_features.sh:65
- EF02: qa_features.sh:67
- EF03: qa_features.sh:69
- EF04: qa_features.sh:73
- EF05: qa_features.sh:75
- EF06: qa_features.sh:77
- EF07: qa_features.sh:79
- EF08: qa_features.sh:81
- EF08u: qa_features.sh:83
- EF09: qa_features.sh:177, qa_features.sh:179, qa_features.sh:181
- EF10: qa_features.sh:186
- EF11: qa_features.sh:188
- EF12: qa_features.sh:191
- EF13: qa_features.sh:193
- EF14: qa_features.sh:195
- EF15: qa_features.sh:197
- EF16: qa_features.sh:207
- EF17: qa_features.sh:209
- EF18: qa_features.sh:211
- EF19: qa_features.sh:214
- EF20: qa_features.sh:216
- F03: run_f01_f22.sh:2374
- F06-FOCUS: run_f01_f22.sh:1043
- F06-KEYGEN: run_f01_f22.sh:1055
- F12-REMOTE-TYPE: run_f01_f22.sh:1660
- F13-GIT-LIST: run_f01_f22.sh:1669
- F8: NO DECLARATION
- FOLD0: fold_rows.sh:229
- FOLD1: fold_rows.sh:236
- FOLD10: fold_rows.sh:290
- FOLD11: fold_rows.sh:295
- FOLD12-CARET: fold_rows.sh:330
- FOLD12-DOWN: fold_rows.sh:324
- FOLD12-FOLD: fold_rows.sh:319
- FOLD12-MARKER: fold_rows.sh:326
- FOLD12-UNFOLD: fold_rows.sh:321
- FOLD13: fold_rows.sh:336
- FOLD14: fold_rows.sh:342
- FOLD2: fold_rows.sh:241
- FOLD3-REPLACE: fold_rows.sh:248
- FOLD3-TYPE: fold_rows.sh:246
- FOLD4: fold_rows.sh:253
- FOLD5: fold_rows.sh:260
- FOLD6: fold_rows.sh:265
- FOLD7: fold_rows.sh:270
- FOLD8: fold_rows.sh:276
- FOLD9: fold_rows.sh:281
- GT1: qa_touch.sh:780, qa_touch.sh:782, qa_touch.sh:784, qa_touch.sh:786
- GT3: qa_touch.sh:818
- GT4: qa_touch.sh:823, qa_touch.sh:825
- GT5: pty_rows.sh:292, pty_rows.sh:293, qa_touch.sh:843, maestro/run_maestro.sh:219
- GT6: qa_touch.sh:852, qa_touch.sh:854, qa_touch.sh:856
- GT7: qa_touch.sh:860
- GT8: qa_touch.sh:862, maestro/run_maestro.sh:225
- HF0: qa_touch.sh:866
- HF1: qa_touch.sh:868
- HF2: qa_touch.sh:871
- HF3: qa_touch.sh:873
- IM-OVERLAY: ime_overlay_rows.sh:82, ime_overlay_rows.sh:86, ime_overlay_rows.sh:87, ime_overlay_rows.sh:114, ime_overlay_rows.sh:121, ime_overlay_rows.sh:124, ime_overlay_rows.sh:131
- L3: landscape_rows.sh:361
- L4: landscape_rows.sh:401
- L6: landscape_rows.sh:245, landscape_rows.sh:250, landscape_rows.sh:255, landscape_rows.sh:273
- R01-SAF-12MB: run_f01_f22.sh:1605
- R01-SAF-12MB-TEXT: run_f01_f22.sh:1611, run_f01_f22.sh:1613
- R01-SAF-2MB: run_f01_f22.sh:1583
- R01B-FIND: run_f01_f22.sh:2128, run_f01_f22.sh:2130
- R01B-GOTO: run_f01_f22.sh:2008, run_f01_f22.sh:2010, run_f01_f22.sh:2012
- R01B-MODE: run_f01_f22.sh:2017
- R01B-REFUSED: run_f01_f22.sh:2172, run_f01_f22.sh:2174, run_f01_f22.sh:2176
- R01B-SCROLL: run_f01_f22.sh:2045, run_f01_f22.sh:2047, run_f01_f22.sh:2049, run_f01_f22.sh:2051
- R01B-TAIL: run_f01_f22.sh:2140, run_f01_f22.sh:2142
- R01B-TRUNC: run_f01_f22.sh:2022, run_f01_f22.sh:2024
- R03: NO DECLARATION
- R04: run_f01_f22.sh:1671
- R05-CLOSE: run_f01_f22.sh:1229
- R05-SWITCH: run_f01_f22.sh:1225
- R06-FOCUS: r06_focus_rows.sh:165, r06_focus_rows.sh:168
- R06-SPLIT-MIRROR: caret_rows.sh:908, caret_rows.sh:910, caret_rows.sh:912, caret_rows.sh:914, caret_rows.sh:916, caret_rows.sh:918, caret_rows.sh:920, caret_rows.sh:922
- R06-TERMINAL: caret_rows.sh:1107, caret_rows.sh:1122, caret_rows.sh:1124, caret_rows.sh:1126, caret_rows.sh:1132
- R06-TYPE-LEFT: caret_rows.sh:1267, caret_rows.sh:1269, caret_rows.sh:1271, caret_rows.sh:1273
- R06-TYPE-RIGHT: caret_rows.sh:1257, caret_rows.sh:1259, caret_rows.sh:1261, caret_rows.sh:1263
- R08-KEYBINDINGS: run_f01_f22.sh:2396
- R08-USER-BINDING: run_f01_f22.sh:2403
- R09-REPLACE: run_f01_f22.sh:2383
- R15-LAYOUT-LINE: tablet_rows.sh:165
- R15a-VIEW-FILE: r15a_rows.sh:118
- R15a-VIEW-TEXT: r15a_rows.sh:116
- R16a-COLD-MEDIAN: r16_rows.sh:140
- R16a-QUICKOPEN: r16_rows.sh:212
- R16a-SOAK: r16_rows.sh:365
- R16a-THEME-CYCLE: r16_rows.sh:336, r16_rows.sh:338
- R16a-THEME-SURVIVE: r16_rows.sh:345, r16_rows.sh:347, r16_rows.sh:349, r16_rows.sh:351
- R16a-TREE-5000: r16_rows.sh:184, r16_rows.sh:186
- TABS-NEW-IN-VIEW: run_f01_f22.sh:2490
- TREE: run_f01_f22.sh:2457, run_f01_f22.sh:2487
- TT5: qa_touch.sh:744, qa_touch.sh:746, qa_touch.sh:748
- TV1: qa_touch.sh:434, qa_touch.sh:435, qa_touch.sh:436
- TV2: qa_touch.sh:457, qa_touch.sh:458, qa_touch.sh:459
- TV3: qa_touch.sh:464, qa_touch.sh:465, qa_touch.sh:466
- TV4: qa_touch.sh:482, qa_touch.sh:483
- TV5: qa_touch.sh:449, qa_touch.sh:450, qa_touch.sh:451
<!-- END ROW COORDINATES -->
