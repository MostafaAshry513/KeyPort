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
| Git (remote) | status, diff, log, blame, stage, commit, pull, push, stash, branch | y | - | F13-* (status only) | mostly NONE |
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
- ACCEPT-ESC: accept_rows.sh:163
- ACCEPT-FILE: accept_rows.sh:257
- ACCEPT-FILE-FOO-DOT: accept_rows.sh:263, accept_rows.sh:265
- ACCEPT-Z: accept_rows.sh:182
- ACCEPT-ZZ: accept_rows.sh:210
- AF-FIRSTOPEN: r03_tab_rows.sh:149
- AF-FIRSTOPEN-EXPLAIN: r03_tab_rows.sh:195
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:175
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:185
- E1: NO DECLARATION
- E2: NO DECLARATION
- E3: NO DECLARATION
- E4: NO DECLARATION
- E5: NO DECLARATION
- E6: NO DECLARATION
- E7: NO DECLARATION
- EF01: qa_features.sh:75
- EF02: qa_features.sh:77
- EF03: qa_features.sh:79
- EF04: qa_features.sh:83
- EF05: qa_features.sh:85
- EF06: qa_features.sh:87
- EF07: qa_features.sh:89
- EF08: qa_features.sh:91
- EF08u: qa_features.sh:93
- EF09: qa_features.sh:155
- EF10: qa_features.sh:157
- EF11: qa_features.sh:159
- EF12: qa_features.sh:162
- EF13: qa_features.sh:164
- EF14: qa_features.sh:166
- EF15: qa_features.sh:168
- EF16: qa_features.sh:170
- EF17: qa_features.sh:172
- EF18: qa_features.sh:174
- EF19: qa_features.sh:177
- EF20: qa_features.sh:179
- F03: run_f01_f22.sh:1456
- F06-FOCUS: run_f01_f22.sh:426
- F06-KEYGEN: run_f01_f22.sh:432
- F12-REMOTE-TYPE: run_f01_f22.sh:850
- F8: NO DECLARATION
- FOLD0: fold_rows.sh:230
- FOLD1: fold_rows.sh:237
- FOLD10: fold_rows.sh:291
- FOLD11: fold_rows.sh:296
- FOLD12-CARET: fold_rows.sh:331
- FOLD12-DOWN: fold_rows.sh:325
- FOLD12-FOLD: fold_rows.sh:320
- FOLD12-MARKER: fold_rows.sh:327
- FOLD12-UNFOLD: fold_rows.sh:322
- FOLD13: fold_rows.sh:337
- FOLD14: fold_rows.sh:343
- FOLD2: fold_rows.sh:242
- FOLD3-REPLACE: fold_rows.sh:249
- FOLD3-TYPE: fold_rows.sh:247
- FOLD4: fold_rows.sh:254
- FOLD5: fold_rows.sh:261
- FOLD6: fold_rows.sh:266
- FOLD7: fold_rows.sh:271
- FOLD8: fold_rows.sh:277
- FOLD9: fold_rows.sh:282
- GT1: qa_touch.sh:412
- GT3: qa_touch.sh:421
- GT4: qa_touch.sh:425
- GT5: pty_rows.sh:135, qa_touch.sh:435, maestro/run_maestro.sh:179
- GT6: qa_touch.sh:441
- GT7: qa_touch.sh:444
- GT8: qa_touch.sh:446, maestro/run_maestro.sh:185
- HF0: qa_touch.sh:450
- HF1: qa_touch.sh:452
- HF2: qa_touch.sh:455
- HF3: qa_touch.sh:457
- IM-OVERLAY: ime_overlay_rows.sh:38, ime_overlay_rows.sh:42, ime_overlay_rows.sh:43, ime_overlay_rows.sh:70, ime_overlay_rows.sh:77, ime_overlay_rows.sh:80, ime_overlay_rows.sh:87
- L3: landscape_rows.sh:172
- L4: landscape_rows.sh:181
- L6: landscape_rows.sh:196
- R01-SAF-12MB: run_f01_f22.sh:800
- R01-SAF-12MB-TEXT: run_f01_f22.sh:806, run_f01_f22.sh:808
- R01-SAF-2MB: run_f01_f22.sh:780
- R01B-FIND: run_f01_f22.sh:1236, run_f01_f22.sh:1238
- R01B-GOTO: run_f01_f22.sh:1147, run_f01_f22.sh:1149
- R01B-MODE: run_f01_f22.sh:1154
- R01B-REFUSED: run_f01_f22.sh:1280, run_f01_f22.sh:1282, run_f01_f22.sh:1284
- R01B-SCROLL: run_f01_f22.sh:1172, run_f01_f22.sh:1178
- R01B-TAIL: run_f01_f22.sh:1248, run_f01_f22.sh:1250
- R01B-TRUNC: run_f01_f22.sh:1159, run_f01_f22.sh:1161
- R03: NO DECLARATION
- R04: run_f01_f22.sh:861
- R05-CLOSE: run_f01_f22.sh:498
- R05-SWITCH: run_f01_f22.sh:494
- R06-FOCUS: r06_focus_rows.sh:140, r06_focus_rows.sh:143
- R06-SPLIT-MIRROR: run_f01_f22.sh:475, run_f01_f22.sh:477
- R06-TERMINAL: run_f01_f22.sh:487
- R06-TYPE-LEFT: run_f01_f22.sh:907
- R06-TYPE-RIGHT: run_f01_f22.sh:906
- R08-KEYBINDINGS: run_f01_f22.sh:1478
- R08-USER-BINDING: run_f01_f22.sh:1485
- R09-REPLACE: run_f01_f22.sh:1465
- R15-LAYOUT-LINE: tablet_rows.sh:154
- R15a-VIEW-FILE: r15a_rows.sh:99
- R15a-VIEW-TEXT: r15a_rows.sh:97
- R16a-COLD-MEDIAN: r16_rows.sh:93
- R16a-QUICKOPEN: r16_rows.sh:111
- R16a-SOAK: r16_rows.sh:138
- R16a-THEME-CYCLE: r16_rows.sh:125
- R16a-THEME-SURVIVE: r16_rows.sh:127
- R16a-TREE-5000: r16_rows.sh:106
- DF-SSH: diff_frames.sh:124
- R11A-SSH: r11a_hunk_rows.sh:151
- TABS-NEW-IN-VIEW: run_f01_f22.sh:1549
- TREE: run_f01_f22.sh:1527, run_f01_f22.sh:1546
- TT5: qa_touch.sh:400
- TV1: qa_touch.sh:259, qa_touch.sh:260, qa_touch.sh:261
- TV2: qa_touch.sh:282
- TV3: qa_touch.sh:286
- TV4: qa_touch.sh:289
- TV5: qa_touch.sh:274, qa_touch.sh:275, qa_touch.sh:276
<!-- END ROW COORDINATES -->
