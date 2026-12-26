# KeyPort feature inventory and QA coverage (from the 98 palette commands, manifest, Settings.kt, key handling at d5eb0ed)
Legend: PASS-run = a script row asserts it and it has passed on an emulator run; ROW = row written, not yet run; MANUAL = screenshot judgement only; NONE = no test. "touch" = finger input, "kbd" = hardware keys via adb. Nothing here is Verified until QA runs it alone and with earlier steps on a device.

| Area | Features | kbd | touch | Script / rows | Status |
| --- | --- | --- | --- | --- | --- |
| Launch | clean start, welcome panel, session restore, hot exit | y | - | run_f01_f22 F01-*, F20-*; qa_touch HF0 | PASS-run (F01-*, F20-*), ROW (HF0) |
| All-files access | first run with no grant: Ctrl+Shift+O opens the picker, and a folder picked without the grant gets the app's own explanation - what the grant covers, what stays closed, what declining leaves working - with both buttons, and no Settings jump the app did not put a sentence in front of | y | - | r03_tab_rows.sh AF-FIRSTOPEN, AF-FIRSTOPEN-EXPLAIN | PASS-run (AF-FIRSTOPEN, run 47871215653), ROW (AF-FIRSTOPEN-EXPLAIN) |
| Editing | type, Backspace, Enter, select all, undo/redo | y | tap caret | type and selection-replace: EF06 (Ctrl+L, typing replaces the line, Ln/Col checked) and HF1 (typing on first launch reaches the editor); select all: EF07 (Ctrl+A, typing replaces everything); undo/redo: EF08u (Ctrl+Z restores the text, Ctrl+Y redoes it); Backspace deleting one character on the hardware-key path: AR-BACKSPACE-LAND (landscape, land=1 required, IME dismissed: one Backspace drops the caret column by exactly one and the saved line loses exactly one letter, a second the next, two undos restore); the soft-keyboard path is claimed by no machine row - the only row that says it is AR-SOFTKEY-HAND, a manual hand test, because the runner's Gboard has no Arabic subtype and adb cannot inject non-ASCII; plain Enter as a newline: ACCEPT-ESC (Enter with the completion popup closed gives Ln+1 Col 1, read from the status line - that row reads no text) and ACCEPT-FILE-FOO-DOT for the text of the line above (it greps the saved buffer for `^foo\.$` and requires exactly one; in a shard where ESC did not run it reports NO-SIGNAL by name rather than passing on a count nobody took), also ACCEPT-Z and ACCEPT-ZZ (status line; ACCEPT-FILE greps `^z$` and `^foo\.zz$` for those two). Not cited: EF08 is a manual row that defers to e2e_flows and asserts nothing, GT1 measures touch caret placement rather than an edit. The e2e names E1-E7 are declared nowhere in this repo and the doc's only per-id statement about them is that E2 covers find/replace, so they stay marked <!-- gap: E1-E7 --> | PASS-run, ROW |
| Editing | duplicate, delete, move line, indent, comment, select next/line | y | - | run_f01_f22 F10-* (move), R07-*; qa_features EF01-EF03, EF06 | partial; comment NONE (needs file content read) |
| Multi-cursor | add cursor above/below, Ctrl+D, Esc | y | - | R07-* | PASS-run |
| Multi-caret | backspace removes the same grapheme cluster with two carets as with one (landed 2026-12-26, 584e5f39f) | y | - | arabic_ime_rows.sh MULTI-BACKSPACE-CLUSTER | ROW (written, not yet run) |
| Multi-caret | the continuation bar sits on the side the line ends on (RTL vs LTR), read from the app's rtl-cont line (landed 2026-12-26, 584e5f39f) | y | - | arabic_ime_rows.sh MULTI-RTL-CONTINUATION | ROW (written, not yet run) |
| Find / replace | Ctrl+F, Ctrl+H, replace all, flags | y | - | e2e E2; qa_features EF05 | ROW |
| Go to line / bracket / outline / block range | Ctrl+G, Ctrl+Shift+\, Alt+O | y | - | qa_features EF04; jump-bracket, outline, block range NONE | partial |
| Tabs | new, close, switch, overflow, restore | y | tap switch | F01-*, TABS-NEW-IN-VIEW, qa_touch GT3, qa_features EF19-EF20 | PASS-run (kbd), MANUAL (touch) |
| Files | open file (SAF), save, save as, open folder, tree, recent files/folders, Quick Open | y | tree tap | F10-*, F03, TREE; EF12, EF15 | PASS-run; Save As, Recent folders NONE |
| VIEW intent | open with KeyPort, cold/warm, session race, unreadable uri | - | - | r15a_rows (R15a-VIEW-TEXT, R15a-VIEW-FILE), qa_touch TV1-TV5 | FAIL/unknown (see the R15a-* rows), ROW |
| Large files | 2 MB light mode, 12 MB read-only viewer, goto in viewer, first lines drawn (MANUAL) | y | - | R01-SAF-2MB, R01-SAF-12MB, R01-SAF-12MB-TEXT, R01B-FIND, R01B-GOTO, R01B-MODE, R01B-REFUSED, R01B-SCROLL, R01B-TAIL, R01B-TRUNC | PASS-run |
| Encoding / line endings | CRLF keep, windows-1252, reopen with encoding, LF/CRLF commands | y | - | F19-*; commands NONE | partial |
| Settings | settings.json, keybindings.json, theme, font size, tab size, insertSpaces, wordWrap, autosave | y | - | F17-*, F20-*, R08-KEYBINDINGS, R08-USER-BINDING; qa_features EF16-EF18; fontSize/tabSize effects NONE | partial |
| Settings | autosave after a delay (local file written without Ctrl+S) and autosave on the server armed with its delay (landed 2026-12-26, 02008e7aa) | y | - | qa_features.sh AUTOSAVE-AFTER-DELAY, AUTOSAVE-REMOTE-ARMED | ROW (written, not yet run) |
| Themes | cycle (Ctrl+Alt+T), lazy themes | y | - | F17-*, R16a-THEME-CYCLE, R16a-THEME-SURVIVE | PASS-run (cycle) |
| Fold | fold/unfold, all, wrap interaction, panes | y | gutter tap | fold_rows FOLD0-FOLD2, FOLD4-FOLD11, FOLD13, FOLD14, FOLD3-TYPE, FOLD3-REPLACE, FOLD12-CARET, FOLD12-DOWN, FOLD12-FOLD, FOLD12-MARKER, FOLD12-UNFOLD | PASS-run (30e); needs rerun on later builds |
| Split view | split, focus panes, shared doc | y | tap pane | R06-SPLIT-MIRROR, R06-FOCUS, R06-TERMINAL, R06-TYPE-LEFT, R06-TYPE-RIGHT; landscape L4 | PASS-run (kbd) |
| View | zoom, word wrap, sidebar, markdown preview | y | - | F15-*; qa_features EF09-EF11 | partial |
| Markdown feature commands | Copy HTML, Export HTML (beside + ask), Insert Table of Contents, Rename Heading, Check Links (landed 2026-12-26, 584e5f39f) | y | - | md_link_rows.sh MD-COPY-HTML, MD-EXPORT-HTML, MD-EXPORT-HTML-ASK, MD-INSERT-TOC, MD-RENAME-HEADING, MD-LINK-CHECK | ROW (written, not yet run) |
| Snippets | yaml, toml and json packs expand in the editor (landed 2026-12-26, 584e5f39f) | y | - | md_snippet_rows.sh SNIPPET-YAML-TOML-JSON | ROW (written, not yet run) |
| Terminal | local prompt, focus, new/close/switch, ssh, paste, copy mode, search scrollback, scroll | y | tap, drag | F06-FOCUS, F06-KEYGEN, R05-SWITCH, R05-CLOSE; qa_touch TT*, GT5-GT8; IM-OVERLAY (instrumented OverlayImeTest: an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does - the guard is only reachable through the pane's InputConnection, so no device row can test it) | local shell is not bash (product); touch scroll absent (product) |
| SSH/SFTP | connect, browse, quick open, grep, remote edit/save, remote tree, replace | y | - | F11-*, F12-REMOTE-TYPE, R04, R09-REPLACE; no R03 SSH-browse row was ever written (uncovered) <!-- gap: R03 --> | partial; needs the QA server, not the user's VPS |
| Git (remote) | status, diff, log, blame, stage, commit, pull, push, stash, branch | y | - | status: F13-GIT-LIST (run_f01_f22.sh); log list and the commit it opens: GITCMD-* (gitcmd_rows.sh); stage one hunk, commit row, discard: PANEL-*, PALETTE-*, DISCARD-ROUTE (r11a_hunk_rows.sh); diff pane: GIT-WRAP-* (split_rows.sh). The F13-* citation this row used to carry was wrong: those are the TextMate grammar rows (f13_grammar_rows.sh), so git's coverage was one status row and nothing else | ROW (GITCMD-*), PASS-run (F13-GIT-LIST, PANEL-*/PALETTE-* in r11a_hunk_rows.sh); diff view, blame, branches, pull, push, stash still NONE |
| Python | completion, diagnostics, hover, definition, references, rename, format, outline, run, pdb debug | y | - | F11-* diag, F14-* (def, rename, format), hover; the run key and pdb need the server | partial |
| Python | Organize Imports, Insert Docstring, Run Nearest Test, Format on Save (landed 2026-12-26, 584e5f39f) | y | - | python_lsp_rows.sh PY-ORGANIZE-IMPORTS, PY-INSERT-DOCSTRING, PY-RUN-NEAREST-TEST, PY-FORMAT-ON-SAVE | ROW (written, not yet run) |
| Tasks | tasks.json, run task, rerun, error jump | y | - | uncovered: the task-runner row (F8) was never written, so nothing tests this <!-- gap: F8 --> | NONE |
| Palette | open, filter, run command, scroll, selection | y | tap row | landscape L3, qa_features EF13 | PASS-run (L3 harness fixed in v3) |
| Soft keyboard | opens on tap, layout above keyboard, landscape | - | y | qa_touch GT4, TT5; landscape L6 | ROW, needs hw.keyboard=no |
| Rotation / small screens | landscape, 480dp, split-screen, fold chip | y | - | landscape v3, qa_touch HF2-HF3, R15-LAYOUT-LINE | partial |
| Performance | cold start, 5000-file tree, theme loop, soak | - | - | r16_rows (R16a-COLD-MEDIAN, R16a-SOAK, R16a-TREE-5000, R16a-QUICKOPEN, R16a-THEME-CYCLE) | not run |
| Crash/leak | logcat crash gate on every row | - | - | all scripts | PASS-run |

Not testable on the emulator: real Gboard composing/commit, multi-touch, text-selection handles, hardware back gesture, other file managers' chooser UI. Those need the user's phone.
New in this pass: qa_features.sh (EF01-EF20, keyboard sweep), qa_touch.sh (TV, TT, GT, HF), exit-1-on-FAIL in every script, MANUAL for non-assertions.

<!-- BEGIN ROW COORDINATES: generated by tools/qa/doc_citations.py, do not edit by hand -->
- ACCEPT-ESC: accept_rows.sh:209
- ACCEPT-FILE: accept_rows.sh:303
- ACCEPT-FILE-FOO-DOT: accept_rows.sh:309, accept_rows.sh:311
- ACCEPT-Z: accept_rows.sh:228
- ACCEPT-ZZ: accept_rows.sh:256
- AF-FIRSTOPEN: r03_tab_rows.sh:172
- AF-FIRSTOPEN-EXPLAIN: r03_tab_rows.sh:218
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:313, arabic_ime_rows.sh:315
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:451
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:314, arabic_ime_rows.sh:316
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:439
- AUTOSAVE-AFTER-DELAY: qa_features.sh:244, qa_features.sh:247
- AUTOSAVE-REMOTE-ARMED: qa_features.sh:252
- DISCARD-ROUTE: r11a_hunk_rows.sh:433, r11a_hunk_rows.sh:444
- E1: NO DECLARATION
- E2: NO DECLARATION
- E3: NO DECLARATION
- E4: NO DECLARATION
- E5: NO DECLARATION
- E6: NO DECLARATION
- E7: NO DECLARATION
- EF01: qa_features.sh:69
- EF02: qa_features.sh:71
- EF03: qa_features.sh:73
- EF04: qa_features.sh:77
- EF05: qa_features.sh:79
- EF06: qa_features.sh:81
- EF07: qa_features.sh:83
- EF08: qa_features.sh:85
- EF08u: qa_features.sh:87
- EF09: qa_features.sh:181, qa_features.sh:183, qa_features.sh:185
- EF10: qa_features.sh:190
- EF11: qa_features.sh:192
- EF12: qa_features.sh:195
- EF13: qa_features.sh:197
- EF14: qa_features.sh:199
- EF15: qa_features.sh:201
- EF16: qa_features.sh:211
- EF17: qa_features.sh:213
- EF18: qa_features.sh:215
- EF19: qa_features.sh:218
- EF20: qa_features.sh:220
- F03: run_f01_f22.sh:2429
- F06-FOCUS: run_f01_f22.sh:1050
- F06-KEYGEN: run_f01_f22.sh:1062
- F12-REMOTE-TYPE: run_f01_f22.sh:1679
- F13-GIT-LIST: run_f01_f22.sh:1688
- F8: NO DECLARATION
- FOLD0: fold_rows.sh:237
- FOLD1: fold_rows.sh:244
- FOLD10: fold_rows.sh:298
- FOLD11: fold_rows.sh:303
- FOLD12-CARET: fold_rows.sh:338
- FOLD12-DOWN: fold_rows.sh:332
- FOLD12-FOLD: fold_rows.sh:327
- FOLD12-MARKER: fold_rows.sh:334
- FOLD12-UNFOLD: fold_rows.sh:329
- FOLD13: fold_rows.sh:344
- FOLD14: fold_rows.sh:350
- FOLD2: fold_rows.sh:249
- FOLD3-REPLACE: fold_rows.sh:256
- FOLD3-TYPE: fold_rows.sh:254
- FOLD4: fold_rows.sh:261
- FOLD5: fold_rows.sh:268
- FOLD6: fold_rows.sh:273
- FOLD7: fold_rows.sh:278
- FOLD8: fold_rows.sh:284
- FOLD9: fold_rows.sh:289
- GT1: qa_touch.sh:805, qa_touch.sh:807, qa_touch.sh:809, qa_touch.sh:811
- GT3: qa_touch.sh:843
- GT4: qa_touch.sh:848, qa_touch.sh:850
- GT5: pty_rows.sh:301, pty_rows.sh:302, qa_touch.sh:868, maestro/run_maestro.sh:237, maestro/run_maestro.sh:239
- GT6: qa_touch.sh:877, qa_touch.sh:879, qa_touch.sh:881
- GT7: qa_touch.sh:885
- GT8: qa_touch.sh:887, maestro/run_maestro.sh:246
- HF0: qa_touch.sh:891
- HF1: qa_touch.sh:893
- HF2: qa_touch.sh:896
- HF3: qa_touch.sh:898
- IM-OVERLAY: ime_overlay_rows.sh:85, ime_overlay_rows.sh:89, ime_overlay_rows.sh:90, ime_overlay_rows.sh:117, ime_overlay_rows.sh:124, ime_overlay_rows.sh:127, ime_overlay_rows.sh:134
- L3: landscape_rows.sh:364
- L4: landscape_rows.sh:404
- L6: landscape_rows.sh:248, landscape_rows.sh:253, landscape_rows.sh:258, landscape_rows.sh:276
- R01-SAF-12MB: run_f01_f22.sh:1624
- R01-SAF-12MB-TEXT: run_f01_f22.sh:1630, run_f01_f22.sh:1632
- R01-SAF-2MB: run_f01_f22.sh:1602
- R01B-FIND: run_f01_f22.sh:2179, run_f01_f22.sh:2181
- R01B-GOTO: run_f01_f22.sh:2037, run_f01_f22.sh:2039, run_f01_f22.sh:2041
- R01B-MODE: run_f01_f22.sh:2046
- R01B-REFUSED: run_f01_f22.sh:2225, run_f01_f22.sh:2227, run_f01_f22.sh:2229, run_f01_f22.sh:2231
- R01B-SCROLL: run_f01_f22.sh:2084, run_f01_f22.sh:2086, run_f01_f22.sh:2088, run_f01_f22.sh:2090, run_f01_f22.sh:2092
- R01B-TAIL: run_f01_f22.sh:2191, run_f01_f22.sh:2193
- R01B-TRUNC: run_f01_f22.sh:2051, run_f01_f22.sh:2053
- MD-COPY-HTML: md_link_rows.sh:168, md_link_rows.sh:171
- MD-EXPORT-HTML: md_link_rows.sh:223, md_link_rows.sh:226
- MD-EXPORT-HTML-ASK: md_link_rows.sh:238, md_link_rows.sh:242
- MD-INSERT-TOC: md_link_rows.sh:181, md_link_rows.sh:184
- MD-LINK-CHECK: md_link_rows.sh:207, md_link_rows.sh:210
- MD-RENAME-HEADING: md_link_rows.sh:196, md_link_rows.sh:199
- MULTI-BACKSPACE-CLUSTER: arabic_ime_rows.sh:482, arabic_ime_rows.sh:485
- MULTI-RTL-CONTINUATION: arabic_ime_rows.sh:459
- PY-FORMAT-ON-SAVE: python_lsp_rows.sh:741, python_lsp_rows.sh:745
- PY-INSERT-DOCSTRING: python_lsp_rows.sh:706, python_lsp_rows.sh:709, python_lsp_rows.sh:712
- PY-ORGANIZE-IMPORTS: python_lsp_rows.sh:687, python_lsp_rows.sh:690, python_lsp_rows.sh:693
- PY-RUN-NEAREST-TEST: python_lsp_rows.sh:722, python_lsp_rows.sh:725, python_lsp_rows.sh:728
- R01-SAF-12MB: run_f01_f22.sh:1611
- R01-SAF-12MB-TEXT: run_f01_f22.sh:1617, run_f01_f22.sh:1619
- R01-SAF-2MB: run_f01_f22.sh:1589
- R01B-FIND: run_f01_f22.sh:2144, run_f01_f22.sh:2146
- R01B-GOTO: run_f01_f22.sh:2024, run_f01_f22.sh:2026, run_f01_f22.sh:2028
- R01B-MODE: run_f01_f22.sh:2033
- R01B-REFUSED: run_f01_f22.sh:2188, run_f01_f22.sh:2190, run_f01_f22.sh:2192
- R01B-SCROLL: run_f01_f22.sh:2061, run_f01_f22.sh:2063, run_f01_f22.sh:2065, run_f01_f22.sh:2067
- R01B-TAIL: run_f01_f22.sh:2156, run_f01_f22.sh:2158
- R01B-TRUNC: run_f01_f22.sh:2038, run_f01_f22.sh:2040
- R03: NO DECLARATION
- R04: run_f01_f22.sh:1690
- R05-CLOSE: run_f01_f22.sh:1248
- R05-SWITCH: run_f01_f22.sh:1244
- R06-FOCUS: r06_focus_rows.sh:174, r06_focus_rows.sh:177
- R06-SPLIT-MIRROR: caret_rows.sh:928, caret_rows.sh:930, caret_rows.sh:932, caret_rows.sh:934, caret_rows.sh:936, caret_rows.sh:938, caret_rows.sh:940, caret_rows.sh:942
- R06-TERMINAL: caret_rows.sh:1127, caret_rows.sh:1142, caret_rows.sh:1144, caret_rows.sh:1146, caret_rows.sh:1152
- R06-TYPE-LEFT: caret_rows.sh:1287, caret_rows.sh:1289, caret_rows.sh:1291, caret_rows.sh:1293
- R06-TYPE-RIGHT: caret_rows.sh:1277, caret_rows.sh:1279, caret_rows.sh:1281, caret_rows.sh:1283
- R08-KEYBINDINGS: run_f01_f22.sh:2451
- R08-USER-BINDING: run_f01_f22.sh:2458
- R09-REPLACE: run_f01_f22.sh:2438
- R15-LAYOUT-LINE: tablet_rows.sh:176, tablet_rows.sh:178
- R15a-VIEW-FILE: r15a_rows.sh:119
- R15a-VIEW-TEXT: r15a_rows.sh:117
- R16a-COLD-MEDIAN: r16_rows.sh:148
- R16a-QUICKOPEN: r16_rows.sh:220
- R16a-SOAK: r16_rows.sh:373
- R16a-THEME-CYCLE: r16_rows.sh:344, r16_rows.sh:346
- R16a-THEME-SURVIVE: r16_rows.sh:353, r16_rows.sh:355, r16_rows.sh:357, r16_rows.sh:359
- R16a-TREE-5000: r16_rows.sh:192, r16_rows.sh:194
- TABS-NEW-IN-VIEW: run_f01_f22.sh:2558
- TREE: run_f01_f22.sh:2525, run_f01_f22.sh:2555
- TT5: qa_touch.sh:766, qa_touch.sh:768, qa_touch.sh:770
- TV1: qa_touch.sh:447, qa_touch.sh:448, qa_touch.sh:449
- TV2: qa_touch.sh:470, qa_touch.sh:471, qa_touch.sh:472
- TV3: qa_touch.sh:477, qa_touch.sh:478, qa_touch.sh:479
- TV4: qa_touch.sh:495, qa_touch.sh:496
- TV5: qa_touch.sh:462, qa_touch.sh:463, qa_touch.sh:464
- SNIPPET-YAML-TOML-JSON: md_snippet_rows.sh:430
- TABS-NEW-IN-VIEW: run_f01_f22.sh:2506
- TREE: run_f01_f22.sh:2473, run_f01_f22.sh:2503
- TT5: qa_touch.sh:747, qa_touch.sh:749, qa_touch.sh:751
- TV1: qa_touch.sh:437, qa_touch.sh:438, qa_touch.sh:439
- TV2: qa_touch.sh:460, qa_touch.sh:461, qa_touch.sh:462
- TV3: qa_touch.sh:467, qa_touch.sh:468, qa_touch.sh:469
- TV4: qa_touch.sh:485, qa_touch.sh:486
- TV5: qa_touch.sh:452, qa_touch.sh:453, qa_touch.sh:454
<!-- END ROW COORDINATES -->
