# KeyPort feature inventory and QA coverage (from the 98 palette commands, manifest, Settings.kt, key handling at d5eb0ed)
Legend: PASS-run = a script row asserts it and it has passed on an emulator run; ROW = row written, not yet run; MANUAL = screenshot judgement only; NONE = no test. "touch" = finger input, "kbd" = hardware keys via adb. Nothing here is Verified until QA runs it alone and with earlier steps on a device.

| Area | Features | kbd | touch | Script / rows | Status |
| --- | --- | --- | --- | --- | --- |
| Launch | clean start, welcome panel, session restore, hot exit | y | - | run_f01_f22 F01-*, F20-*; qa_touch HF0 | PASS-run (F01-*, F20-*), ROW (HF0) |
| All-files access | first run with no grant: Ctrl+Shift+O opens the picker, and a folder picked without the grant gets the app's own explanation - what the grant covers, what stays closed, what declining leaves working - with both buttons, and no Settings jump the app did not put a sentence in front of | y | - | r03_tab_rows.sh AF-FIRSTOPEN, AF-FIRSTOPEN-EXPLAIN | PASS-run (AF-FIRSTOPEN, run 47871215653), ROW (AF-FIRSTOPEN-EXPLAIN) |
| Editing | type, Backspace, Enter, select all, undo/redo | y | tap caret | type and selection-replace: EF06 (Ctrl+L, typing replaces the line, Ln/Col checked) and HF1 (typing on first launch reaches the editor); select all: EF07 (Ctrl+A, typing replaces everything); undo/redo: EF08u (Ctrl+Z restores the text, Ctrl+Y redoes it); Backspace deleting one character on the hardware-key path: AR-BACKSPACE-LAND (landscape, land=1 required, IME dismissed: one Backspace drops the caret column by exactly one and the saved line loses exactly one letter, a second the next, two undos restore); the soft-keyboard path is claimed by no machine row - the only row that says it is AR-SOFTKEY-HAND, a manual hand test, because the runner's Gboard has no Arabic subtype and adb cannot inject non-ASCII; plain Enter as a newline: ACCEPT-ESC (Enter with the completion popup closed gives Ln+1 Col 1, read from the status line - that row reads no text) and ACCEPT-FILE-FOO-DOT for the text of the line above (it greps the saved buffer for `^foo\.$` and requires exactly one; in a shard where ESC did not run it reports NO-SIGNAL by name rather than passing on a count nobody took), also ACCEPT-Z and ACCEPT-ZZ (status line; ACCEPT-FILE greps `^z$` and `^foo\.zz$` for those two). Not cited: the frame row that deferred to e2e_flows and asserted nothing was retired into the buffer row above, so undo/redo has one claim and not two, GT1 measures touch caret placement rather than an edit. The e2e names E1-E7 are declared nowhere in this repo and the doc's only per-id statement about them is that E2 covers find/replace, so they stay marked <!-- gap: E1-E7 --> | PASS-run, ROW |
| Editing | Edit: Duplicate Selection (palette edit.duplicateSelection): duplicates the selection after itself, one undo restores, no selection says so (features/main a78db999) | y | - | r07_rows.sh DUPLICATE-SELECTION, DUPLICATE-SELECTION-NOSEL | ROW (written, not yet run) |
| Editing | duplicate, delete, move line, indent, comment, select next/line | y | - | run_f01_f22 F10-* (move), R07-*; qa_features EF01-EF03, EF06 | partial; comment NONE (needs file content read) |
| Multi-cursor | add cursor above/below, Ctrl+D, Esc | y | - | R07-* | PASS-run |
| Multi-caret | backspace removes the same grapheme cluster with two carets as with one (landed 2026-12-26, 584e5f39f) | y | - | arabic_ime_rows.sh MULTI-BACKSPACE-CLUSTER | ROW (written, not yet run) |
| Multi-caret | Alt+Click toggles a caret on the same line (features/main 7622f097): add a caret, type at both, refusal reasons, drag toggles nothing; inside a wrapped visual row the caret lands under the finger (2026-12-27-524622f7, ALT-CLICK-CARET-WRAP) | - | y | alt_click_rows.sh ALT-CLICK-CARET (instrumented AltClickCaretAndroidTest), ALT-CLICK-CARET-WRAP (its wrapped-row test run on its own) | ROW (written; needs the androidTest APK + device) |
| Multi-caret | the continuation bar sits on the side the line ends on (RTL vs LTR), read from the app's rtl-cont line (landed 2026-12-26, 584e5f39f) | y | - | arabic_ime_rows.sh MULTI-RTL-CONTINUATION | ROW (written, not yet run) |
| Find / replace | Ctrl+F, Ctrl+H, replace all, flags | y | - | e2e E2; qa_features EF05 | ROW |
| Go to line / bracket / outline / block range | Ctrl+G, Ctrl+Shift+\, Alt+O | y | - | F04-GOTO (Ctrl+G lands on the typed line, read from the status line's own Ln); the older qa_features row for the same chord was retired into it; jump-bracket, outline, block range NONE | partial |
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
New in this pass: qa_features.sh (the keyboard sweep: indent, go to line, find, select, undo, sort, tab size), qa_touch.sh (TV, TT, GT, HF), exit-1-on-FAIL in every script, MANUAL for non-assertions.

<!-- BEGIN ROW COORDINATES: generated by tools/qa/doc_citations.py, do not edit by hand -->
- ACCEPT-ESC: accept_rows.sh:182
- ACCEPT-FILE: accept_rows.sh:276
- ACCEPT-FILE-FOO-DOT: accept_rows.sh:282, accept_rows.sh:284
- ACCEPT-Z: accept_rows.sh:201
- ACCEPT-ZZ: accept_rows.sh:229
- AF-FIRSTOPEN: r03_tab_rows.sh:149
- AF-FIRSTOPEN-EXPLAIN: r03_tab_rows.sh:195
- ALT-CLICK-CARET: alt_click_rows.sh:37, alt_click_rows.sh:41, alt_click_rows.sh:42, alt_click_rows.sh:46, alt_click_rows.sh:48, alt_click_rows.sh:50
- ALT-CLICK-CARET-WRAP: alt_click_rows.sh:38, alt_click_rows.sh:55, alt_click_rows.sh:57, alt_click_rows.sh:59
- AR-BACKSPACE-LAND: arabic_ime_rows.sh:328, arabic_ime_rows.sh:330
- AR-SOFTKEY-HAND: arabic_ime_rows.sh:466, arabic_ime_rows.sh:468
- DISCARD-ROUTE: r11a_hunk_rows.sh:556, r11a_hunk_rows.sh:567
- DUPLICATE-SELECTION: r07_rows.sh:130
- DUPLICATE-SELECTION-NOSEL: r07_rows.sh:137
- E1: NO DECLARATION
- E2: NO DECLARATION
- E3: NO DECLARATION
- E4: NO DECLARATION
- E5: NO DECLARATION
- E6: NO DECLARATION
- E7: NO DECLARATION
- EF01: qa_features.sh:77
- EF02: qa_features.sh:79
- EF03: qa_features.sh:81
- EF05: qa_features.sh:85
- EF06: qa_features.sh:87
- EF07: qa_features.sh:89
- EF08u: qa_features.sh:92
- EF09: qa_features.sh:186, qa_features.sh:188, qa_features.sh:190
- EF10: qa_features.sh:195
- EF11: qa_features.sh:197
- EF12: qa_features.sh:200
- EF13: qa_features.sh:202
- EF15: qa_features.sh:206
- EF16: qa_features.sh:216
- EF17: qa_features.sh:218
- EF18: qa_features.sh:220
- EF19: qa_features.sh:223
- EF20: qa_features.sh:225
- F03: run_f01_f22.sh:2429
- F04-GOTO: caret_rows.sh:818, caret_rows.sh:820, caret_rows.sh:865, caret_rows.sh:867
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
- GT5: pty_rows.sh:306, pty_rows.sh:307, qa_touch.sh:868, maestro/run_maestro.sh:237, maestro/run_maestro.sh:239
- GT6: qa_touch.sh:877, qa_touch.sh:879, qa_touch.sh:881
- GT7: qa_touch.sh:885
- GT8: qa_touch.sh:887, maestro/run_maestro.sh:246
- HF0: qa_touch.sh:891
- HF1: qa_touch.sh:893
- HF2: qa_touch.sh:896
- HF3: qa_touch.sh:898
- IM-OVERLAY: ime_overlay_rows.sh:86, ime_overlay_rows.sh:90, ime_overlay_rows.sh:91, ime_overlay_rows.sh:118, ime_overlay_rows.sh:125, ime_overlay_rows.sh:128, ime_overlay_rows.sh:135
- L3: landscape_rows.sh:364
- L4: landscape_rows.sh:404
- L6: landscape_rows.sh:248, landscape_rows.sh:253, landscape_rows.sh:258, landscape_rows.sh:276
- MD-COPY-HTML: md_link_rows.sh:175, md_link_rows.sh:178
- MD-EXPORT-HTML: md_link_rows.sh:230, md_link_rows.sh:233
- MD-EXPORT-HTML-ASK: md_link_rows.sh:245, md_link_rows.sh:249
- MD-INSERT-TOC: md_link_rows.sh:188, md_link_rows.sh:191
- MD-LINK-CHECK: md_link_rows.sh:214, md_link_rows.sh:217
- MD-RENAME-HEADING: md_link_rows.sh:203, md_link_rows.sh:206
- MULTI-BACKSPACE-CLUSTER: arabic_ime_rows.sh:520, arabic_ime_rows.sh:522, arabic_ime_rows.sh:526
- MULTI-RTL-CONTINUATION: arabic_ime_rows.sh:488
- PY-FORMAT-ON-SAVE: python_lsp_rows.sh:741, python_lsp_rows.sh:745
- PY-INSERT-DOCSTRING: python_lsp_rows.sh:706, python_lsp_rows.sh:709, python_lsp_rows.sh:712
- PY-ORGANIZE-IMPORTS: python_lsp_rows.sh:687, python_lsp_rows.sh:690, python_lsp_rows.sh:693
- PY-RUN-NEAREST-TEST: python_lsp_rows.sh:722, python_lsp_rows.sh:725, python_lsp_rows.sh:728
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
- R03: NO DECLARATION
- R04: run_f01_f22.sh:1690
- R05-CLOSE: run_f01_f22.sh:1248
- R05-SWITCH: run_f01_f22.sh:1244
- R06-FOCUS: r06_focus_rows.sh:174, r06_focus_rows.sh:177
- R06-SPLIT-MIRROR: caret_rows.sh:955, caret_rows.sh:957, caret_rows.sh:959, caret_rows.sh:961, caret_rows.sh:963, caret_rows.sh:965, caret_rows.sh:967, caret_rows.sh:969
- R06-TERMINAL: caret_rows.sh:1157, caret_rows.sh:1172, caret_rows.sh:1174, caret_rows.sh:1176, caret_rows.sh:1182
- R06-TYPE-LEFT: caret_rows.sh:1317, caret_rows.sh:1319, caret_rows.sh:1321, caret_rows.sh:1323
- R06-TYPE-RIGHT: caret_rows.sh:1307, caret_rows.sh:1309, caret_rows.sh:1311, caret_rows.sh:1313
- R08-KEYBINDINGS: run_f01_f22.sh:2451
- R08-USER-BINDING: run_f01_f22.sh:2458
- R09-REPLACE: run_f01_f22.sh:2438
- R15-LAYOUT-LINE: tablet_rows.sh:176, tablet_rows.sh:178
- R15a-VIEW-FILE: r15a_rows.sh:92
- R15a-VIEW-TEXT: r15a_rows.sh:90
- R16a-COLD-MEDIAN: r16_rows.sh:121
- R16a-QUICKOPEN: r16_rows.sh:193
- R16a-SOAK: r16_rows.sh:346
- R16a-THEME-CYCLE: r16_rows.sh:317, r16_rows.sh:319
- R16a-THEME-SURVIVE: r16_rows.sh:326, r16_rows.sh:328, r16_rows.sh:330, r16_rows.sh:332
- R16a-TREE-5000: r16_rows.sh:165, r16_rows.sh:167
- SNIPPET-YAML-TOML-JSON: md_snippet_rows.sh:609
- TABS-NEW-IN-VIEW: run_f01_f22.sh:2558
- TREE: run_f01_f22.sh:2525, run_f01_f22.sh:2555
- TT5: qa_touch.sh:766, qa_touch.sh:768, qa_touch.sh:770
- TV1: qa_touch.sh:447, qa_touch.sh:448, qa_touch.sh:449
- TV2: qa_touch.sh:470, qa_touch.sh:471, qa_touch.sh:472
- TV3: qa_touch.sh:477, qa_touch.sh:478, qa_touch.sh:479
- TV4: qa_touch.sh:495, qa_touch.sh:496
- TV5: qa_touch.sh:462, qa_touch.sh:463, qa_touch.sh:464
<!-- END ROW COORDINATES -->
