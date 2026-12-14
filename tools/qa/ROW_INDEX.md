# ROW_INDEX - GENERATED FILE, DO NOT EDIT

Generated from the scripts themselves: every row id, the script that declares it, its kind
(asserting = fails on a broken build, manual = a human judges a picture, control = must go red on a
mutation build), and the mutation or guard the same script hangs it on. Regenerate with:

    python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md

Editing this file by hand changes nothing: the next generation overwrites it, and the check fails
when it is stale.

A guard marked (proximity) was assigned by the 25-line rule and is NOT read by the row own emitter line, the
block that encloses it, or a helper it calls: it names a variable near the row, not necessarily one the row
reads. An unmarked guard was read in one of those places. Where the row reads a DIFFERENT default the cell
names it after the mark - "the row reads X" - so the two disagreeing is stated rather than hedged; the rows
with a bare (proximity) read no default at all, and that is a fact about the row, not about this reader.

Counts, computed from the rows below: 426 carry a guard, 224 derived, 202 proximity (47%), and 0 of the proximity rows name the default the row does read. Of the derived rows, 67 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 1234 rows below, 434 name a step, 28 say ambiguous with the rows that name the id and no step, 0 say CONFLICT, and 772 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 751 | asserting | - | - | - |
| AB2 | qa_touch.sh | 754 | asserting | - | - | - |
| AB3 | qa_touch.sh | 758 | asserting | - | - | - |
| AB4 | qa_touch.sh | 762 | asserting | - | AB3R | - |
| AB5 | qa_touch.sh | 765 | asserting | - | AB3R | - |
| ACCEPT-AL | accept_rows.sh | 207 | asserting | - | - | - |
| ACCEPT-CLEAN | accept_rows.sh | 157 | asserting | - | - | - |
| ACCEPT-ESC | accept_rows.sh | 179 | asserting | - | - | - |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 188 | asserting | - | - | - |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 112 | asserting | - | - | - |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 262 | asserting | - | FM1 | - |
| ACCEPT-FILE | accept_rows.sh | 273 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 279 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 281 | manual | - | - | - |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 299 | manual | - | - | - |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 115 | asserting | - | - | - |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 131 | asserting | - | - | - |
| ACCEPT-FUZZY | accept_rows.sh | 217 | asserting | - | - | - |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 101 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 145 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 148 | manual | - | - | - |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 154 | asserting | - | G3 | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 138 | manual | - | - | - |
| ACCEPT-IME-MID | completion_ime_rows.sh | 96 | asserting | - | - | - |
| ACCEPT-MID | accept_rows.sh | 246 | asserting | - | - | - |
| ACCEPT-MID-OTHER | accept_rows.sh | 262 | asserting | - | - | - |
| ACCEPT-NEG | completion_ime_rows.sh | 106 | asserting | - | - | - |
| ACCEPT-PY | accept_rows.sh | 340 | manual | - | AFG (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 356 | manual | - | PYL2 (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 358 | asserting | - | PYL2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 341 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 373 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 375 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 131 | manual | - | PF3 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 133 | asserting | - | PF3 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 342 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 386 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 388 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-RESTART | accept_rows.sh | 170 | asserting | - | - | - |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 206 | manual | - | - | - |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 254 | asserting | - | FM1 | - |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 269 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 271 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 244 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 246 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 257 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 259 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 135 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 159 | asserting | - | - | - |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 179 | asserting | - | - | - |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 202 | asserting | - | - | - |
| ACCEPT-TAB | accept_rows.sh | 234 | asserting | - | - | - |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 118 | asserting | - | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 122 | asserting | - | - | - |
| ACCEPT-Z | accept_rows.sh | 198 | asserting | - | - | - |
| ACCEPT-ZZ | accept_rows.sh | 226 | asserting | - | - | - |
| AF-FIRSTOPEN | r03_tab_rows.sh | 150 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 196 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2372 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2374 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2376 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2378 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2380 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 546 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 548 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 564 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 571 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 575 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 686 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 688 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 690 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 699 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2548 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2550 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2552 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2562 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2564 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 59 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2591 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2595 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2600 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2602 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 313 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 334 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 335 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 336 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 160 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 146 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 134 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 169 | manual | - | ARS | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 166 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 170 | manual | - | ARS | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 317 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 319 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 337 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 339 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 341 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 326 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 328 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 231 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 233 | asserting | - | - | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 242 | asserting | - | CC2 | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 251 | asserting | - | CC2 | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 299 | asserting | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 270 | control | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 259 | asserting | - | CC2 | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 181 | asserting | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 289 | asserting | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 330 | asserting | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 211 | control | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 200 | control | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 217 | manual | - | - | - |
| BC0 | breadcrumb_rows.sh | 149 | asserting | - | - | - |
| BC1 | breadcrumb_rows.sh | 124 | asserting | - | - | - |
| BC2 | breadcrumb_rows.sh | 129 | asserting | - | - | - |
| BC3 | breadcrumb_rows.sh | 134 | asserting | - | - | - |
| BC4 | breadcrumb_rows.sh | 139 | asserting | - | - | - |
| BC5 | breadcrumb_rows.sh | 154 | asserting | - | - | - |
| BCPRE | breadcrumb_rows.sh | 119 | asserting | - | - | - |
| BIG-CAP | bigfile_rows.sh | 605 | asserting | - | BIG_SIZE | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 857 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 764 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 781 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 786 | asserting | - | - | R01a |
| BOOT | r12_rows.sh | 110 | asserting | - | - | - |
| BOOT | r12_rows.sh | 138 | asserting | - | BOOT_ROWS (proximity) | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 249 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 282 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 263 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 203 | asserting | - | - | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 217 | manual | - | CH | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 219 | manual | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 236 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 240 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 228 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 232 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 291 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 298 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 304 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 306 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 271 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 479 | asserting | - | ED00 (proximity) | F08 |
| CLOSE1 | qa_touch.sh | 381 | asserting | - | N1D | - |
| COLD-TYPE-CTL | caret_rows.sh | 1101 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1109 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1103 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1105 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1107 | asserting | - | - | R06 |
| COPYCTL | r05_copy_rows.sh | 132 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 135 | manual | - | COPY_OFF (proximity) | - |
| CWD-AFTER | term_cwd_identity.sh | 236 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 193 | asserting | - | - | - |
| D01 | diff_frames.sh | 195 | asserting | - | - | - |
| D02 | diff_frames.sh | 199 | asserting | - | - | - |
| D03 | diff_frames.sh | 201 | asserting | - | - | - |
| D04 | diff_frames.sh | 212 | asserting | - | - | - |
| D05 | diff_frames.sh | 368 | asserting | - | - | - |
| D06 | diff_frames.sh | 373 | asserting | - | - | - |
| D06P | diff_frames.sh | 376 | asserting | - | - | - |
| D08 | diff_frames.sh | 384 | asserting | - | - | - |
| D09 | diff_frames.sh | 386 | asserting | - | - | - |
| D10 | diff_frames.sh | 388 | asserting | - | - | - |
| D11 | diff_frames.sh | 390 | asserting | - | - | - |
| D13 | diff_frames.sh | 392 | asserting | - | - | - |
| D14 | diff_frames.sh | 426 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 428 | asserting | - | DJFULL (proximity) | - |
| DBG-IMEUP | ime_dbg.sh | 108 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 118 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 113 | asserting | - | - | - |
| DBG0 | debug_rows.sh | 117 | manual | - | L1 (proximity) | - |
| DBG0 | debug_rows.sh | 159 | asserting | - | - | - |
| DBG1 | debug_rows.sh | 118 | manual | - | L1 (proximity) | - |
| DBG1 | debug_rows.sh | 205 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 208 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 213 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 214 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 119 | manual | - | DBG_EXPECT_RED | - |
| DBG1-CONTROL | debug_rows.sh | 206 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 209 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 120 | manual | - | DBG_EXPECT_RED | - |
| DBG2 | debug_rows.sh | 216 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 217 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DEND | diff_frames.sh | 450 | asserting | - | - | - |
| DF-KEY | diff_frames.sh | 134 | asserting | - | - | - |
| DF-SSH | diff_frames.sh | 139 | asserting | - | - | - |
| DFIT | diff_frames.sh | 316 | asserting | - | - | - |
| DFS13A | diff_frames.sh | 362 | asserting | - | - | - |
| DFS13B | diff_frames.sh | 357 | asserting | - | - | - |
| DIMS | diff_frames.sh | 189 | asserting | - | - | - |
| DIRTY1 | qa_touch.sh | 746 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 253 | asserting | - | - | - |
| DJSTEP | diff_frames.sh | 423 | asserting | - | DJFULL | - |
| DLAND | diff_frames.sh | 349 | asserting | - | - | - |
| DMENU | diff_frames.sh | 207 | asserting | - | - | - |
| DOC | preview_scale.sh | 108 | asserting | - | - | - |
| DPAGE | diff_frames.sh | 443 | asserting | - | - | - |
| DSTATE1 | diff_frames.sh | 458 | asserting | - | - | - |
| DSTATE2 | diff_frames.sh | 460 | asserting | - | - | - |
| DSTATE3 | diff_frames.sh | 466 | asserting | - | - | - |
| DSTATE4 | diff_frames.sh | 469 | asserting | - | - | - |
| DTERM | diff_frames.sh | 166 | asserting | - | - | - |
| DTERM | diff_frames.sh | 167 | asserting | - | - | - |
| EF01 | qa_features.sh | 74 | asserting | - | - | - |
| EF02 | qa_features.sh | 76 | asserting | - | - | - |
| EF03 | qa_features.sh | 78 | asserting | - | - | - |
| EF03b | qa_features.sh | 80 | asserting | - | - | - |
| EF04 | qa_features.sh | 82 | asserting | - | - | - |
| EF05 | qa_features.sh | 84 | asserting | - | - | - |
| EF06 | qa_features.sh | 86 | asserting | - | - | - |
| EF07 | qa_features.sh | 88 | asserting | - | - | - |
| EF08 | qa_features.sh | 90 | manual | - | - | - |
| EF08c | qa_features.sh | 94 | asserting | - | - | - |
| EF08e | qa_features.sh | 98 | asserting | - | - | - |
| EF08s | qa_features.sh | 100 | asserting | - | - | - |
| EF08t | qa_features.sh | 102 | asserting | - | - | - |
| EF08u | qa_features.sh | 92 | asserting | - | - | - |
| EF08x | qa_features.sh | 96 | asserting | - | - | - |
| EF09 | qa_features.sh | 186 | manual | - | - | - |
| EF09 | qa_features.sh | 188 | asserting | - | - | - |
| EF09 | qa_features.sh | 190 | asserting | - | - | - |
| EF09-CTL | qa_features.sh | 192 | control | - | - | F10 |
| EF10 | qa_features.sh | 195 | manual | - | - | - |
| EF11 | qa_features.sh | 197 | asserting | - | - | - |
| EF12 | qa_features.sh | 200 | asserting | - | - | - |
| EF13 | qa_features.sh | 202 | asserting | - | - | - |
| EF14 | qa_features.sh | 204 | asserting | - | - | - |
| EF15 | qa_features.sh | 206 | manual | - | - | - |
| EF16 | qa_features.sh | 208 | asserting | - | - | - |
| EF17 | qa_features.sh | 210 | asserting | - | - | - |
| EF18 | qa_features.sh | 212 | asserting | - | - | - |
| EF19 | qa_features.sh | 215 | asserting | - | - | - |
| EF20 | qa_features.sh | 217 | asserting | - | - | - |
| EF24 | qa_features.sh | 106 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 116 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 118 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 113 | asserting | - | - | - |
| EF25 | qa_features.sh | 125 | asserting | - | - | - |
| EF26 | qa_features.sh | 127 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 938 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 65 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 83 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 49 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 96 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 246 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 545 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 797 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 799 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 834 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 251 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 253 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 259 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 263 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 271 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 273 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 283 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 285 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 291 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 889 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 891 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 893 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 895 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 182 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 190 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 196 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 198 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 200 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 204 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 216 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 221 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 227 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 851 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 853 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 855 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 857 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 859 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 832 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2250 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 825 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 827 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 808 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 810 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2220 | asserting | - | - | - |
| F04-FIND | run_f01_f22.sh | 1852 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 914 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 916 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 930 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 932 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 934 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 700 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 702 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 747 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 749 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 761 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 774 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 776 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 778 | asserting | - | TFB (proximity) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 781 | control | - | TFB (proximity) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1847 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1668 | asserting | - | - | - |
| F06-FOCUS | run_f01_f22.sh | 976 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 988 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1007 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1010 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1043 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1045 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1047 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1049 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1051 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1545 | asserting | - | - | - |
| F07-SFTP-SAVE | run_f01_f22.sh | 1557 | asserting | - | - | - |
| F08-PALETTE | caret_rows.sh | 506 | manual | - | CR0 | F08 |
| F08-PALETTE | caret_rows.sh | 508 | asserting | - | CR0 | F08 |
| F08-RUN | caret_rows.sh | 583 | manual | - | - | F08 |
| F08-RUN | caret_rows.sh | 585 | asserting | - | - | F08 |
| F08-RUN | caret_rows.sh | 616 | asserting | - | ROWS0 (proximity) | F08 |
| F08-RUN | caret_rows.sh | 631 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 641 | asserting | - | QF (proximity) | F08 |
| F08-RUN | caret_rows.sh | 643 | asserting | - | QF (proximity) | F08 |
| F08-RUN | caret_rows.sh | 648 | asserting | - | QF (proximity) | F08 |
| F08-RUN | caret_rows.sh | 650 | asserting | - | QF (proximity) | F08 |
| F08-RUN | caret_rows.sh | 652 | asserting | - | QF (proximity) | F08 |
| F08-RUN-CTL | caret_rows.sh | 658 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2224 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1618 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1620 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1602 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1604 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1593 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1626 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1787 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1786 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1833 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1835 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1837 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1839 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1842 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1784 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1785 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1844 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1659 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1809 | manual | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1811 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1813 | asserting | - | - | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1815 | control | - | - | F10 |
| F11-BRACKET | run_f01_f22.sh | 1708 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-JSON | run_f01_f22.sh | 1704 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1690 | manual | - | PANEL | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1692 | manual | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1694 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1696 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1574 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-END | run_f01_f22.sh | 1564 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1570 | asserting | - | - | ambiguous (F07, F19) |
| F13-GIT-LIST | run_f01_f22.sh | 1579 | asserting | - | - | F12 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1716 | asserting | - | PRE | F12 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 191 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 187 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 171 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 176 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 197 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1743 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1745 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1775 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1777 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1779 | asserting | - | FB | F14 |
| F14-HOVER | run_f01_f22.sh | 1735 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1737 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1749 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1753 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1756 | asserting | - | RDLG | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1533 | asserting | - | - | ambiguous (F15, F16) |
| F15-SNIPPET | run_f01_f22.sh | 1761 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F15-SNIPPET-B | run_f01_f22.sh | 1764 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F16 | run_f01_f22.sh | 1538 | asserting | - | - | - |
| F17-SETTINGS | run_f01_f22.sh | 939 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 952 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 954 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 962 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 964 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 966 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 968 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1865 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1867 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1884 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1886 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1890 | asserting | - | OFP | F18 |
| F19-CRLF | f19_pair.inc.sh | 156 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 158 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 160 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 162 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 164 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 166 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 168 | asserting | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 131 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 133 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 135 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 137 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 139 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 141 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 143 | asserting | - | - | F19 |
| F19-LOCAL-CRLF | run_f01_f22.sh | 1895 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 1901 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1068 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1070 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1072 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1089 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1091 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1093 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1095 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 334 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 390 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 392 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 942 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 816 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 814 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 132 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 134 | asserting | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 266 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 249 | asserting | - | - | - |
| FOCUSCTL | r06_focus_rows.sh | 147 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 78 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 84 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 85 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 258 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 232 | asserting | - | AFG (proximity) | - |
| FOLD1 | fold_rows.sh | 239 | asserting | - | AFG (proximity) | - |
| FOLD10 | fold_rows.sh | 293 | asserting | - | - | - |
| FOLD11 | fold_rows.sh | 298 | asserting | - | - | - |
| FOLD12-CARET | fold_rows.sh | 333 | asserting | - | - | R15 |
| FOLD12-DOWN | fold_rows.sh | 327 | asserting | - | FIXTAB | R15 |
| FOLD12-FOLD | fold_rows.sh | 322 | asserting | - | FIXTAB | R15 |
| FOLD12-MARKER | fold_rows.sh | 329 | asserting | - | FIXTAB | R15 |
| FOLD12-UNFOLD | fold_rows.sh | 324 | asserting | - | FIXTAB | R15 |
| FOLD13 | fold_rows.sh | 339 | asserting | - | - | - |
| FOLD14 | fold_rows.sh | 345 | asserting | - | - | - |
| FOLD2 | fold_rows.sh | 244 | asserting | - | AFG (proximity) | - |
| FOLD3-REPLACE | fold_rows.sh | 251 | asserting | - | - | R15 |
| FOLD3-TYPE | fold_rows.sh | 249 | asserting | - | - | R15 |
| FOLD4 | fold_rows.sh | 256 | asserting | - | - | - |
| FOLD5 | fold_rows.sh | 263 | asserting | - | - | - |
| FOLD6 | fold_rows.sh | 268 | asserting | - | - | - |
| FOLD7 | fold_rows.sh | 273 | asserting | - | - | - |
| FOLD8 | fold_rows.sh | 279 | asserting | - | - | - |
| FOLD9 | fold_rows.sh | 284 | asserting | - | - | - |
| FR-MC | fold_mc_rows.sh | 265 | manual | - | - | - |
| G0 | qa_guest2.sh | 78 | asserting | - | - | - |
| G0 | qa_guest2.sh | 79 | asserting | - | - | - |
| G0b | qa_guest2.sh | 83 | asserting | - | - | - |
| G1 | qa_guest2.sh | 102 | asserting | - | - | - |
| G1b | qa_guest2.sh | 107 | asserting | - | - | - |
| G2 | qa_guest2.sh | 113 | asserting | - | - | - |
| G2 | qa_guest2.sh | 115 | asserting | - | - | - |
| G3 | qa_guest2.sh | 123 | asserting | - | - | - |
| G4 | qa_guest2.sh | 134 | asserting | - | - | - |
| GAP-APK-ABI | gap_rows.sh | 299 | asserting | - | FD2 (proximity) | - |
| GAP-APK-ABI | gap_rows.sh | 301 | manual | - | FD2 (proximity) | - |
| GAP-FLING | gap_rows.sh | 176 | manual | - | FL | - |
| GAP-FLING | gap_rows.sh | 178 | manual | - | MOVED | - |
| GAP-FLING | gap_rows.sh | 180 | asserting | - | MOVED | - |
| GAP-FLING-DRAG | gap_rows.sh | 285 | manual | - | FT2 | - |
| GAP-FLING-DRAG | gap_rows.sh | 287 | manual | - | FT2 (proximity) | - |
| GAP-FLING-DRAG | gap_rows.sh | 289 | asserting | - | FD2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 256 | manual | - | FT2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 264 | asserting | - | MGOK | - |
| GAP-FLING-TWICE | gap_rows.sh | 231 | manual | - | FT2 | - |
| GAP-FLING-TWICE | gap_rows.sh | 233 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 235 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 237 | asserting | - | LNT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 545 | manual | - | FSCAT (proximity) | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 546 | manual | - | FSCAT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 546 | asserting | - | FSCAT | - |
| GAP-FS-DENIED | gap_rows.sh | 424 | manual | - | - | - |
| GAP-FS-DENIED | gap_rows.sh | 431 | asserting | - | FSTERM | - |
| GAP-FS-DENIED-PORT | gap_rows.sh | 433 | manual | - | FSTERM | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 476 | manual | - | - | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 476 | asserting | - | - | - |
| GAP-FS-MANIFEST | gap_rows.sh | 399 | asserting | - | WC1 (proximity) | - |
| GAP-FS-PALETTE | gap_rows.sh | 501 | asserting | - | - | - |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 462 | asserting | - | - | - |
| GAP-FS-PORT-F13 | gap_rows.sh | 495 | asserting | - | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 469 | manual | - | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 469 | asserting | - | - | - |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 485 | asserting | - | - | - |
| GAP-FS-PROMPT | gap_rows.sh | 412 | asserting | - | - | - |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 416 | asserting | - | - | - |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 410 | manual | - | - | - |
| GAP-FS-READ | gap_rows.sh | 534 | asserting | - | FSCAT | - |
| GAP-FS-READ | gap_rows.sh | 536 | manual | - | FSCAT (proximity) | - |
| GAP-FS-REVOKE | gap_rows.sh | 603 | asserting | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 605 | asserting | - | FSREVH | - |
| GAP-FS-REVOKE | gap_rows.sh | 607 | asserting | - | FSREVZ | - |
| GAP-FS-REVOKE | gap_rows.sh | 609 | manual | - | FSREVZ (proximity) | - |
| GAP-LINE-JOIN | gap_rows.sh | 312 | asserting | - | CL1 | - |
| GAP-PTY-IME | gap_rows.sh | 333 | manual | - | CL1 (proximity) | - |
| GAP-PTY-IME | gap_rows.sh | 337 | asserting | - | CL1 (proximity) | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 124 | asserting | - | SAME | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 141 | asserting | - | CS | - |
| GAP-TERM-BASIC | gap_rows.sh | 349 | asserting | - | - | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 134 | asserting | - | CS | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 107 | asserting | - | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 357 | manual | - | WA0 | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 358 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 361 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 378 | manual | - | PALLEFT | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 380 | asserting | - | WC1 | - |
| GIT-SCROLL | split_rows.sh | 255 | manual | - | - | - |
| GIT-WRAP | split_rows.sh | 260 | manual | - | - | - |
| GIT-WRAP-CLIP | split_rows.sh | 323 | manual | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 290 | asserting | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 292 | manual | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 307 | asserting | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 309 | manual | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 317 | asserting | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 319 | manual | - | - | - |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 277 | control | - | - | - |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 287 | asserting | - | - | - |
| GT1 | qa_touch.sh | 484 | asserting | - | B6 | - |
| GT2 | qa_touch.sh | 493 | manual | - | CE2 | - |
| GT2 | qa_touch.sh | 495 | manual | - | CE2 (proximity) | - |
| GT2 | qa_touch.sh | 497 | asserting | - | CE2 | - |
| GT3 | qa_touch.sh | 503 | manual | - | CE2 (proximity) | - |
| GT4 | qa_touch.sh | 507 | asserting | - | CE2 (proximity) | - |
| GT5 | pty_rows.sh | 177 | asserting | - | - | - |
| GT5 | pty_rows.sh | 178 | manual | - | - | - |
| GT5 | qa_touch.sh | 518 | asserting | - | C1B | - |
| GT5 | maestro/run_maestro.sh | 177 | asserting | - | - | - |
| GT5b | maestro/run_maestro.sh | 179 | asserting | - | - | - |
| GT5c | qa_touch.sh | 511 | asserting | - | C1B | - |
| GT5d | qa_touch.sh | 512 | asserting | - | C1B | - |
| GT6 | qa_touch.sh | 527 | manual | - | TP6 | - |
| GT6 | qa_touch.sh | 529 | manual | - | TP6 (proximity) | - |
| GT6 | qa_touch.sh | 531 | asserting | - | TP6 | - |
| GT7 | qa_touch.sh | 535 | asserting | - | B7 | - |
| GT8 | qa_touch.sh | 537 | manual | - | B7 | - |
| GT8 | maestro/run_maestro.sh | 183 | manual | - | - | - |
| GUEST0 | qa_touch.sh | 391 | asserting | - | - | - |
| GUEST1 | qa_touch.sh | 399 | asserting | - | - | - |
| HF0 | qa_touch.sh | 541 | asserting | - | B7 | - |
| HF1 | qa_touch.sh | 543 | asserting | - | B7 | - |
| HF2 | qa_touch.sh | 546 | asserting | - | B7 | - |
| HF3 | qa_touch.sh | 548 | asserting | - | B7 | - |
| HF4 | pty_rows.sh | 184 | asserting | - | - | - |
| HF4 | pty_rows.sh | 185 | manual | - | - | - |
| HF4 | qa_touch.sh | 555 | asserting | - | LB | - |
| HF4 | maestro/run_maestro.sh | 178 | asserting | - | - | - |
| HF5 | qa_touch.sh | 557 | manual | - | LB | - |
| HF6 | qa_touch.sh | 559 | asserting | - | LB | - |
| IM-OVERLAY | ime_overlay_rows.sh | 76 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 80 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 81 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 108 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 115 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 118 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 125 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 178 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 180 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 157 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 160 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 197 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 199 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 202 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 243 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 236 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 239 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 222 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 185 | manual | - | - | - |
| KB | diff_frames.sh | 479 | asserting | - | - | - |
| KFLOW-GRANT | land_keyboard_flow.sh | 453 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 389 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 435 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 400 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 420 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 290 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 292 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 294 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 299 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 301 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 229 | manual | - | - | - |
| L1 | landscape_rows.sh | 231 | asserting | - | - | - |
| L2 | landscape_rows.sh | 239 | manual | - | - | - |
| L2 | landscape_rows.sh | 241 | asserting | - | - | - |
| L3 | landscape_rows.sh | 247 | asserting | - | - | - |
| L3b | landscape_rows.sh | 257 | manual | - | - | - |
| L3b | landscape_rows.sh | 259 | manual | - | - | - |
| L3b | landscape_rows.sh | 261 | asserting | - | - | - |
| L4 | landscape_rows.sh | 266 | manual | - | - | - |
| L5 | landscape_rows.sh | 273 | manual | - | - | - |
| L5 | landscape_rows.sh | 275 | asserting | - | - | - |
| L6 | landscape_rows.sh | 285 | asserting | - | - | - |
| L7 | landscape_rows.sh | 291 | asserting | - | - | - |
| L8 | landscape_rows.sh | 315 | manual | - | TR | - |
| L8 | landscape_rows.sh | 319 | asserting | - | LANDLOG | - |
| L9 | landscape_rows.sh | 334 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 336 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 338 | asserting | - | LANDLOG (proximity) | - |
| LINK0 | qa_touch.sh | 684 | asserting | - | - | - |
| LINK0b | qa_touch.sh | 688 | asserting | - | - | - |
| LINK0c | qa_touch.sh | 692 | asserting | - | - | - |
| LINK1 | qa_touch.sh | 716 | asserting | - | - | - |
| LINK10 | qa_touch.sh | 728 | asserting | - | - | - |
| LINK2 | qa_touch.sh | 717 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 718 | asserting | - | - | - |
| LINK4 | qa_touch.sh | 723 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 724 | asserting | - | - | - |
| LINK6 | qa_touch.sh | 725 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 729 | asserting | - | - | - |
| LINK8 | qa_touch.sh | 693 | asserting | - | - | - |
| LINK9 | qa_touch.sh | 699 | asserting | - | - | - |
| LS-SHOWN | term_pane_facts.sh | 234 | asserting | - | - | F06 |
| MA01 | maestro/run_maestro.sh | 88 | asserting | - | - | - |
| MA02 | maestro/run_maestro.sh | 96 | asserting | - | - | - |
| MA03 | maestro/run_maestro.sh | 103 | asserting | - | - | - |
| MA04 | maestro/run_maestro.sh | 111 | asserting | - | - | - |
| MA04b | maestro/run_maestro.sh | 112 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 126 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 133 | asserting | - | - | - |
| MA06b | maestro/run_maestro.sh | 134 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 141 | asserting | - | - | - |
| MA08 | maestro/run_maestro.sh | 155 | asserting | - | - | - |
| MA09 | maestro/run_maestro.sh | 161 | asserting | - | - | - |
| MA10 | maestro/run_maestro.sh | 167 | asserting | - | - | - |
| MB1 | qa_touch.sh | 579 | asserting | - | LB (proximity) | - |
| MB2 | qa_touch.sh | 587 | asserting | - | - | - |
| MB3-CLOSE | qa_touch.sh | 601 | asserting | - | - | - |
| MB3-OPEN | qa_touch.sh | 596 | asserting | - | - | - |
| MC-SCROLL | fold_mc_rows.sh | 251 | asserting | - | - | - |
| NAV1 | qa_touch.sh | 611 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 633 | asserting | - | P3 (proximity) | - |
| NAV2 | qa_touch.sh | 635 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 637 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 640 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 650 | asserting | - | NAV2NODES (proximity) | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 284 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 287 | manual | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 290 | asserting | - | - | - |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 268 | asserting | - | - | - |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 271 | asserting | - | - | - |
| PALETTE-STAGE | r11a_hunk_rows.sh | 275 | asserting | - | - | - |
| PALRAIL-CTRL | pal_rail_rows.sh | 160 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 186 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 197 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 224 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 226 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 230 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 233 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 225 | asserting | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 228 | manual | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 231 | asserting | - | - | - |
| PANEL-ENTRY | r11a_hunk_rows.sh | 176 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 192 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 194 | manual | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 196 | asserting | - | - | - |
| PANEL-STAGE | r11a_hunk_rows.sh | 202 | asserting | - | - | - |
| PERSIST-KILL-KIND | persist_rows.sh | 279 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 284 | manual | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 316 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 348 | asserting | - | - | F20 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 87 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 96 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 102 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 113 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 115 | asserting | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 119 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 87 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 92 | asserting | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 94 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 87 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 95 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 102 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 109 | asserting | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 118 | manual | - | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1543 | asserting | - | - | - |
| PTY0 | pty_rows.sh | 113 | asserting | - | - | - |
| PTY0a | pty_rows.sh | 134 | manual | - | HN | - |
| PTY0a-hw | pty_rows.sh | 137 | manual | - | HN | - |
| PTY0b | pty_rows.sh | 154 | asserting | - | - | - |
| PTY0b | pty_rows.sh | 156 | manual | - | - | - |
| PTY0f | pty_rows.sh | 130 | asserting | - | HN | - |
| PTY1 | pty_rows.sh | 162 | asserting | - | - | - |
| PTY1 | pty_rows.sh | 163 | manual | - | - | - |
| PTY10 | pty_rows.sh | 247 | manual | - | - | - |
| PTY11-CLOSE | pty_rows.sh | 254 | asserting | - | - | - |
| PTY11-REOPEN | pty_rows.sh | 257 | asserting | - | - | - |
| PTY12-EXPLORER | pty_rows.sh | 290 | manual | - | - | - |
| PTY12-GIT | pty_rows.sh | 272 | asserting | - | - | - |
| PTY12-KEEP | pty_rows.sh | 294 | manual | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 267 | asserting | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 275 | asserting | - | - | - |
| PTY2 | pty_rows.sh | 170 | asserting | - | - | - |
| PTY2 | pty_rows.sh | 171 | manual | - | - | - |
| PTY5 | pty_rows.sh | 191 | asserting | - | - | - |
| PTY5 | pty_rows.sh | 192 | manual | - | - | - |
| PTY6 | pty_rows.sh | 204 | manual | - | - | - |
| PTY6 | pty_rows.sh | 207 | asserting | - | - | - |
| PTY6 | pty_rows.sh | 208 | manual | - | - | - |
| PTY6 | pty_rows.sh | 210 | manual | - | - | - |
| PTY6 | pty_rows.sh | 212 | manual | - | - | - |
| PTY8 | pty_rows.sh | 235 | manual | - | - | - |
| PTY8 | pty_rows.sh | 237 | asserting | - | - | - |
| PTY8 | pty_rows.sh | 239 | manual | - | - | - |
| PTY8 | pty_rows.sh | 241 | manual | - | - | - |
| PTY9 | pty_rows.sh | 246 | asserting | - | - | - |
| PWD-SHOWN | term_pane_facts.sh | 222 | asserting | - | - | F06 |
| PY0 | python_lsp_rows.sh | 408 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 417 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 431 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 434 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 468 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 471 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 487 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 490 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 501 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 512 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 522 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 531 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 548 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 557 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 566 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 737 | asserting | - | - | - |
| R-ARM | qa_release.sh | 94 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 87 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 87 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 90 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 90 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 232 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 234 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 236 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 257 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 259 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 261 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 263 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 271 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 273 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 431 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 436 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 442 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 445 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 464 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 467 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 470 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 473 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 497 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 501 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 503 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 363 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 366 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 369 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 372 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 375 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 378 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 381 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 384 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 388 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 317 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 326 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 329 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 332 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 400 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 407 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 410 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 288 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 290 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 292 | asserting | - | RS (proximity) | - |
| R-FRESH | qa_release.sh | 44 | asserting | - | FRESH_OK | - |
| R-FRESH | qa_release.sh | 49 | asserting | - | FRESH_OK (proximity) | - |
| R-FRESH | qa_release.sh | 49 | asserting | - | FRESH_OK (proximity) | - |
| R-REL1 | qa_release.sh | 78 | asserting | - | - | - |
| R-REL1 | qa_release.sh | 82 | asserting | - | - | - |
| R-REL2 | qa_release.sh | 79 | asserting | - | - | - |
| R-REL2 | qa_release.sh | 79 | asserting | - | - | - |
| R-REL3 | qa_release.sh | 80 | asserting | - | - | - |
| R-REL3 | qa_release.sh | 80 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 67 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG1 | qa_release.sh | 67 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG1 | qa_release.sh | 71 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 73 | asserting | - | - | - |
| R-UPG2 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG2 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG3 | qa_release.sh | 69 | asserting | - | - | - |
| R-UPG3 | qa_release.sh | 69 | asserting | - | - | - |
| R01-SAF-12MB | run_f01_f22.sh | 1519 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1525 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1527 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1499 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1438 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1440 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1442 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2000 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2002 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1956 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1971 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1976 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1957 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1974 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1981 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 1909 | manual | - | OFP (proximity) | R01b |
| R01B-GOTO | run_f01_f22.sh | 1911 | manual | - | OFP (proximity) | R01b |
| R01B-MODE | run_f01_f22.sh | 1916 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2044 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2046 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2048 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1934 | manual | - | - | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1940 | manual | - | - | R01b |
| R01B-TAIL | run_f01_f22.sh | 2012 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2014 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1921 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1923 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1556 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 269 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 277 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 234 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 223 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1581 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1162 | asserting | - | - | ambiguous (F06, R05) |
| R05-COPYMODE | run_f01_f22.sh | 1160 | asserting | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1180 | control | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1182 | manual | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1202 | control | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1204 | manual | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1206 | control | - | - | ambiguous (F06, R05) |
| R05-SECOND | run_f01_f22.sh | 1156 | asserting | - | - | ambiguous (F06, R05) |
| R05-SEL | r05_copy_rows.sh | 113 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 123 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1158 | asserting | - | - | ambiguous (F06, R05) |
| R06-CARET | caret_rows.sh | 1142 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1145 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1148 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1168 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 905 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 928 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 930 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 932 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 935 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 959 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 961 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 963 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 874 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 881 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 883 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 885 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 139 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 142 | asserting | - | - | - |
| R06-RESET-CTL | caret_rows.sh | 846 | control | - | EDZ (proximity) | R06 |
| R06-ROTATE | caret_rows.sh | 988 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 990 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 992 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 994 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 996 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 998 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 829 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 831 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 833 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 835 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 837 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 839 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 841 | asserting | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 843 | asserting | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 845 | control | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1142 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1144 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1146 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1148 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1150 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1028 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1043 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1045 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1047 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1053 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1006 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1008 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1010 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1012 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1187 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1143 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1146 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1149 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1163 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1179 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1181 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1183 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1185 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1171 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1173 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1175 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 847 | control | - | EDZ (proximity) | R06 |
| R06-UNDO | caret_rows.sh | 946 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 948 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 950 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 952 | control | - | - | R06 |
| R07-BACKSPACE | run_f01_f22.sh | 1642 | asserting | - | PG | R07 |
| R07-CTRL-D | run_f01_f22.sh | 1652 | control | - | - | R07 |
| R07-CTRL-D-UNDO | run_f01_f22.sh | 1654 | control | - | - | R07 |
| R07-ESC | run_f01_f22.sh | 1649 | asserting | - | PG | R07 |
| R07-MULTI-TYPE | run_f01_f22.sh | 1637 | asserting | - | PG | R07 |
| R07-MULTI-UNDO | run_f01_f22.sh | 1639 | asserting | - | PG | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2238 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2242 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2247 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2260 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2262 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2271 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2273 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2249 | asserting | - | - | R08 |
| R09-REPLACE | run_f01_f22.sh | 2229 | asserting | - | - | R09 |
| R09-UNDO | run_f01_f22.sh | 2231 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 300 | control | - | - | - |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 241 | control | - | - | - |
| R11A-DISCARD | r11a_hunk_rows.sh | 258 | asserting | - | - | - |
| R11A-KEY | r11a_hunk_rows.sh | 153 | asserting | - | - | - |
| R11A-PALETTE | r11a_hunk_rows.sh | 298 | asserting | - | - | - |
| R11A-PANEL | r11a_hunk_rows.sh | 239 | asserting | - | - | - |
| R11A-SSH | r11a_hunk_rows.sh | 158 | asserting | - | - | - |
| R12-COMP | r12_rows.sh | 385 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 358 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 338 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 372 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 408 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 400 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 350 | asserting | - | R_CALL (proximity) | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 131 | control | - | - | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 133 | control | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 224 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 226 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 229 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 234 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 237 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 238 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 239 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 240 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 241 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 257 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 259 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 261 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 263 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 265 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 164 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 168 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 170 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 178 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 196 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 199 | asserting | - | - | R12 |
| R12-OUTLINE | r12_rows.sh | 310 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 326 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 292 | asserting | - | - | - |
| R12PRE | r12_rows.sh | 291 | asserting | - | - | - |
| R15-FIXTURE | tablet_rows.sh | 117 | asserting | - | - | - |
| R15-LAYOUT-LINE | tablet_rows.sh | 139 | asserting | - | ANY | - |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 210 | asserting | - | OFF | - |
| R15MENU-411-VIS | tablet_rows.sh | 211 | manual | - | OFF | - |
| R15MENU-LAND-ROW | tablet_rows.sh | 193 | asserting | - | CW | - |
| R15MENU-LAND-VIS | tablet_rows.sh | 194 | manual | - | CW | - |
| R15SHORT-ALIVE | tablet_rows.sh | 165 | asserting | - | - | - |
| R15SHORT-LAYOUT | tablet_rows.sh | 166 | manual | - | - | - |
| R15SHORT-LINE | tablet_rows.sh | 163 | asserting | - | ANY | - |
| R15SHORT-SPLIT | tablet_rows.sh | 164 | asserting | - | - | - |
| R15TAB-ALIVE | tablet_rows.sh | 142 | asserting | - | ANY | - |
| R15TAB-DOCK | tablet_rows.sh | 140 | asserting | - | ANY | - |
| R15TAB-LAYOUT | tablet_rows.sh | 143 | manual | - | ANY | - |
| R15TAB-RESTORE | tablet_rows.sh | 201 | asserting | - | CW | - |
| R15TAB-SPLIT | tablet_rows.sh | 141 | asserting | - | ANY | - |
| R15a-ARABIC-CARET | r15a_rows.sh | 129 | asserting | - | - | - |
| R15a-ARABIC-WRAP | r15a_rows.sh | 126 | asserting | - | - | - |
| R15a-BACK | r15a_rows.sh | 119 | manual | - | - | - |
| R15a-COLD | r15a_rows.sh | 104 | asserting | - | - | - |
| R15a-PYSTATUS | r15a_rows.sh | 116 | asserting | - | - | - |
| R15a-REOPEN | r15a_rows.sh | 112 | asserting | - | - | - |
| R15a-SPLIT | r15a_rows.sh | 142 | manual | - | - | - |
| R15a-VIEW-FILE | r15a_rows.sh | 98 | asserting | - | - | - |
| R15a-VIEW-TEXT | r15a_rows.sh | 96 | asserting | - | - | - |
| R15a-WARM | r15a_rows.sh | 108 | asserting | - | - | - |
| R15a-WIDTH | r15a_rows.sh | 137 | asserting | - | - | - |
| R16a-COLD-MEDIAN | r16_rows.sh | 114 | asserting | - | - | - |
| R16a-COLD-STATUSBAR | r16_rows.sh | 118 | asserting | - | - | - |
| R16a-QUICKOPEN | r16_rows.sh | 186 | asserting | - | HIT | - |
| R16a-QUICKOPEN-100 | r16_rows.sh | 190 | manual | - | HIT | - |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 187 | control | - | HIT | - |
| R16a-SOAK | r16_rows.sh | 286 | asserting | - | P0 | - |
| R16a-THEME-CYCLE | r16_rows.sh | 257 | manual | - | - | - |
| R16a-THEME-CYCLE | r16_rows.sh | 259 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 266 | manual | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 268 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 270 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 272 | asserting | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 158 | manual | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 160 | asserting | - | - | - |
| R16a-TREE-5000-CTL | r16_rows.sh | 162 | control | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 236 | manual | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 238 | asserting | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 241 | asserting | - | - | - |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 243 | control | - | - | - |
| RD-DIRTY | subfolder_restart_dirty.sh | 204 | asserting | - | SAME_EV | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 164 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 154 | asserting | - | - | R18 |
| RESULT | preview_scale.sh | 67 | asserting | - | - | - |
| RESULT | preview_scale.sh | 219 | asserting | - | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - | - |
| ROWHEIGHT | diff_frames.sh | 315 | asserting | - | - | - |
| RT-MC | split_rows.sh | 214 | asserting | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 224 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 160 | asserting | - | - | - |
| RT6 | qa_features.sh | 163 | asserting | - | - | - |
| SB1 | qa_touch.sh | 771 | asserting | - | AB3R | - |
| SB2 | qa_touch.sh | 775 | asserting | - | SB1H | - |
| SESSION-SAME | term_cwd_identity.sh | 227 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 657 | asserting | - | NAV2NODES (proximity) | - |
| SET2 | qa_touch.sh | 662 | asserting | - | - | - |
| SET3 | qa_touch.sh | 669 | asserting | - | - | - |
| SET3 | qa_touch.sh | 671 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 675 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 677 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 679 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 681 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 683 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 685 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 687 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 693 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 541 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 543 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 548 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 493 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 495 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 403 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 405 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 407 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 409 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 413 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 415 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 734 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 736 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 347 | manual | - | - | - |
| SH-1-ssh | split_rows.sh | 344 | asserting | - | - | - |
| SH-2 | split_rows.sh | 341 | asserting | - | - | - |
| SHIM | split_rows.sh | 334 | asserting | - | - | - |
| SP1 | split_rows.sh | 142 | asserting | - | - | - |
| SP10 | split_rows.sh | 250 | manual | - | - | - |
| SP11 | split_rows.sh | 178 | asserting | - | - | - |
| SP12 | split_rows.sh | 244 | asserting | - | - | - |
| SP12pre | split_rows.sh | 237 | asserting | - | - | - |
| SP13 | split_rows.sh | 174 | asserting | - | - | - |
| SP14 | fold_mc_rows.sh | 144 | asserting | - | - | - |
| SP15 | fold_mc_rows.sh | 148 | asserting | - | - | - |
| SP16 | split_rows.sh | 327 | manual | - | - | - |
| SP2 | split_rows.sh | 146 | asserting | - | - | - |
| SP3 | split_rows.sh | 150 | manual | - | - | - |
| SP4 | split_rows.sh | 152 | manual | - | - | - |
| SP4b | split_rows.sh | 166 | manual | - | - | - |
| SP5 | split_rows.sh | 155 | asserting | - | - | - |
| SP6 | split_rows.sh | 159 | asserting | - | - | - |
| SP8 | split_rows.sh | 170 | asserting | - | - | - |
| SP9 | split_rows.sh | 182 | manual | - | - | - |
| SPISO | split_rows.sh | 163 | asserting | - | - | - |
| SPLIT-FOLD-14 | split_rows.sh | 190 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 194 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 247 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 228 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 250 | asserting | - | - | R18 |
| T03-COLLIDE | tree_rows.sh | 117 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 141 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 157 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 173 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 165 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 108 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 125 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 90 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 95 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 182 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 148 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 134 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 183 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 143 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 178 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 202 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 186 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 157 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 133 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 151 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 118 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 121 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 194 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 166 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 176 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 205 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 408 | asserting | - | - | - |
| TA2 | qa_touch.sh | 412 | asserting | - | - | - |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2324 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2290 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2320 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2320 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 387 | asserting | - | N1D | - |
| TEP-ACCESS | terminal_exec_probe.sh | 232 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 245 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 291 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 221 | asserting | - | - | F06 |
| TERM-CONTINUES | term_newroot_explicit.sh | 378 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 379 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 158 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 160 | control | - | - | - |
| TERM-EXPLICIT | term_newroot_explicit.sh | 346 | asserting | - | - | R18 |
| TERM-FS-READ | term_probe_rows.sh | 142 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 429 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 185 | asserting | - | LSP_N (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 149 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 150 | asserting | - | - | - |
| TERMCHORD-CTRL | term_chords_rows.sh | 64 | control | - | - | - |
| TERMCHORD-E | term_chords_rows.sh | 93 | manual | - | SZ | - |
| TERMCHORD-G | term_chords_rows.sh | 81 | asserting | - | SZ | - |
| TERMCHORD-P | term_chords_rows.sh | 73 | asserting | - | SZ | - |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 87 | asserting | - | SZ | - |
| TERMRESIZE1 | qa_touch.sh | 432 | manual | - | - | - |
| TERMRESIZE1 | qa_touch.sh | 434 | asserting | - | - | - |
| TERMRESIZE1-CTL | qa_touch.sh | 436 | control | - | - | F06 |
| TREE | run_f01_f22.sh | 2291 | manual | - | TREE_ROW | - |
| TREE | run_f01_f22.sh | 2321 | asserting | - | P5 | - |
| TS-COMPLETE | ts_rows.sh | 194 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 196 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 198 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 161 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 132 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 139 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 137 | asserting | - | - | - |
| TS-INSTALL | ts_rows.sh | 123 | asserting | - | - | - |
| TS-RESTART | ts_rows.sh | 209 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 214 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 129 | asserting | - | - | - |
| TSPRE | ts_rows.sh | 115 | asserting | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 159 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 165 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 121 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 113 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 128 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 167 | asserting | - | - | - |
| TSW-AFTER | terminal_switch_control.sh | 160 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 131 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 147 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 441 | asserting | - | - | - |
| TT1 | qa_touch.sh | 444 | asserting | - | B1 | - |
| TT1b | qa_touch.sh | 448 | asserting | - | B1 | - |
| TT2 | qa_touch.sh | 455 | manual | - | B2P | - |
| TT2 | qa_touch.sh | 456 | asserting | - | B2 | - |
| TT3 | qa_touch.sh | 459 | asserting | - | B2 | - |
| TT4 | qa_touch.sh | 470 | asserting | - | B2 (proximity) | - |
| TT5 | qa_touch.sh | 472 | asserting | - | B2 (proximity) | - |
| TT6 | qa_touch.sh | 476 | asserting | - | B6 | - |
| TV0 | qa_touch.sh | 297 | asserting | - | - | - |
| TV1 | qa_touch.sh | 302 | asserting | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 303 | manual | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 304 | asserting | - | TAP_SENT | - |
| TV1d | qa_touch.sh | 358 | asserting | - | TAP_SENT (proximity) | - |
| TV2 | qa_touch.sh | 325 | asserting | - | CHOOSER_STUCK | - |
| TV2 | qa_touch.sh | 326 | manual | - | LAUNCHED | - |
| TV2 | qa_touch.sh | 327 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 332 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 333 | manual | - | LAUNCHED | - |
| TV3 | qa_touch.sh | 334 | asserting | - | TAP_SENT | - |
| TV3d | qa_touch.sh | 368 | asserting | - | N1D | - |
| TV4 | qa_touch.sh | 350 | manual | - | TAP_SENT (proximity) | - |
| TV4 | qa_touch.sh | 351 | manual | - | TAP_SENT (proximity) | - |
| TV5 | qa_touch.sh | 317 | manual | - | LAUNCHED | - |
| TV5 | qa_touch.sh | 318 | asserting | - | CHOOSER_STUCK | - |
| TV5 | qa_touch.sh | 319 | asserting | - | CHOOSER_STUCK | - |
| TV5d | qa_touch.sh | 364 | manual | - | N1D | - |
| TV5d | qa_touch.sh | 365 | asserting | - | N1D | - |
| TXT-OPEN | term_text_rows.sh | 231 | asserting | - | - | F06 |
| TXT-OPEN | term_text_rows.sh | 232 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 252 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 253 | manual | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 254 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 109 | asserting | - | - | F06 |
| TXT0 | term_text_rows.sh | 263 | asserting | - | - | - |
| TXT0 | term_text_selftest.sh | 117 | asserting | - | - | - |
| TXT0 | term_text_selftest.sh | 119 | asserting | - | - | - |
| TXT0 | term_text_selftest.sh | 123 | asserting | - | - | - |
| TXT1 | term_text_rows.sh | 271 | asserting | - | - | - |
| TXT2 | term_text_rows.sh | 278 | asserting | - | - | - |
| TXT3 | term_text_rows.sh | 291 | asserting | - | - | - |
| TXT3 | term_text_selftest.sh | 106 | asserting | - | - | - |
| TXT4 | term_text_rows.sh | 355 | asserting | - | - | - |
| TXT4 | term_text_rows.sh | 361 | asserting | - | - | - |
| TXT4 | term_text_selftest.sh | 101 | asserting | - | - | - |
| TXT4 | term_text_selftest.sh | 121 | asserting | - | - | - |
| TXT5 | term_text_rows.sh | 304 | manual | - | - | - |
| TXT5 | term_text_rows.sh | 305 | asserting | - | - | - |
| UX1-BINARY | ux1_rows.sh | 155 | manual | - | U2 (proximity) | - |
| UX1-LINK | ux1_rows.sh | 158 | manual | - | U2 (proximity) | - |
| UX1-MENU | ux1_rows.sh | 115 | manual | - | MG | - |
| UX1-MENU-BAR | ux1_rows.sh | 114 | asserting | - | MG | - |
| UX1-SETTINGS | ux1_rows.sh | 119 | manual | - | MG | - |
| UX1-WELCOME | ux1_rows.sh | 134 | asserting | - | T3 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 141 | asserting | - | U2 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 143 | manual | - | U2 | - |
| UX1-WELCOME2 | ux1_rows.sh | 148 | manual | - | U2 (proximity) | - |
| UX2-CHROME | ux2_rows.sh | 195 | asserting | - | - | - |
| UX2-CLIPARROW | ux2_rows.sh | 215 | manual | - | - | - |
| UX2-EXITS | ux2_rows.sh | 142 | asserting | - | - | - |
| UX2-KBSHIFT | ux2_rows.sh | 182 | asserting | - | MOPEN (proximity) | - |
| UX2-MENUSCROLL | ux2_rows.sh | 158 | asserting | - | MOPEN | - |
| UX2-MENUSCROLL | ux2_rows.sh | 160 | manual | - | MOPEN | - |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 156 | asserting | - | MOPEN | - |
| UX2-SETTINGS | ux2_rows.sh | 220 | manual | - | - | - |
| W01-NODES | gate_walk.sh | 110 | asserting | - | - | - |
| W02-NODES | gate_walk.sh | 113 | asserting | - | - | - |
| W03-NODES | gate_walk.sh | 116 | asserting | - | - | - |
| W04-NODES | gate_walk.sh | 119 | asserting | - | - | - |
| W05-NODES | gate_walk.sh | 131 | asserting | - | - | - |
| W06-NODES | gate_walk.sh | 135 | asserting | - | - | - |
| W07-NODES | gate_walk.sh | 138 | asserting | - | - | - |
| W08-SETTINGS-CLOSED | gate_walk.sh | 144 | asserting | - | - | - |
| W08-THEME-PIXELS | gate_walk.sh | 142 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 155 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 173 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 163 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 166 | asserting | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 174 | manual | - | - | - |
| W11-NODES | gate_walk.sh | 181 | asserting | - | - | - |
| W11-TERMINAL-CLOSED | gate_walk.sh | 177 | asserting | - | - | - |
| W12-ARABIC-SAVED | gate_walk.sh | 197 | asserting | - | ARN | - |
| W12-EDITOR-FOCUS | gate_walk.sh | 184 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 283 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 285 | asserting | - | - | - |
| W14-REGRESSION | gate_walk.sh | 271 | asserting | - | - | - |
| WEL1 | qa_touch.sh | 374 | asserting | - | N1D | - |
| WELCOME-TAB | r12_rows.sh | 105 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 132 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 134 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 136 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 780 | asserting | - | SB1H | - |
