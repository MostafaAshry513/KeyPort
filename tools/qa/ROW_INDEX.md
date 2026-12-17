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

Counts, computed from the rows below: 444 carry a guard, 225 derived, 219 proximity (49%), and 15 of the proximity rows name the default the row does read. Of the derived rows, 65 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 1314 rows below, 545 name a step, 19 say ambiguous with the rows that name the id and no step, 0 say CONFLICT, and 750 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 789 | asserting | - | - | - |
| AB2 | qa_touch.sh | 792 | asserting | - | - | - |
| AB3 | qa_touch.sh | 796 | asserting | - | - | - |
| AB4 | qa_touch.sh | 800 | asserting | - | AB3R | - |
| AB5 | qa_touch.sh | 803 | asserting | - | AB3R | - |
| ACCEPT-AL | accept_rows.sh | 206 | asserting | - | - | - |
| ACCEPT-CLEAN | accept_rows.sh | 156 | asserting | - | - | - |
| ACCEPT-ESC | accept_rows.sh | 178 | asserting | - | - | - |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 187 | asserting | - | - | - |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 115 | asserting | - | - | - |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 370 | asserting | - | FM1 | - |
| ACCEPT-FILE | accept_rows.sh | 272 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 278 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 280 | manual | - | - | - |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 298 | manual | - | - | - |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 116 | asserting | - | - | - |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 132 | asserting | - | - | - |
| ACCEPT-FUZZY | accept_rows.sh | 216 | asserting | - | - | - |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 102 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 146 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 149 | manual | - | - | - |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 156 | asserting | - | G3 | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 139 | manual | - | - | - |
| ACCEPT-IME-MID | completion_ime_rows.sh | 97 | asserting | - | - | - |
| ACCEPT-MID | accept_rows.sh | 245 | asserting | - | - | - |
| ACCEPT-MID-OTHER | accept_rows.sh | 261 | asserting | - | - | - |
| ACCEPT-NEG | completion_ime_rows.sh | 107 | asserting | - | - | - |
| ACCEPT-PY | accept_rows.sh | 339 | manual | - | AFG (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 355 | manual | - | PYL2 (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 357 | asserting | - | PYL2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 340 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 372 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 374 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 134 | manual | - | PF3 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 136 | asserting | - | PF3 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 341 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 385 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 387 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-RESTART | accept_rows.sh | 169 | asserting | - | - | - |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 314 | manual | - | TALLIDX (proximity) | - |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 362 | asserting | - | FM1 | - |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 268 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 270 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 243 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 245 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 256 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 258 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 132 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 162 | asserting | - | - | - |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 182 | asserting | - | - | - |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 246 | asserting | - | FLOORPX | - |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 309 | asserting | - | TALLIDX (proximity) | - |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 311 | manual | - | TALLIDX (proximity) | - |
| ACCEPT-TAB | accept_rows.sh | 233 | asserting | - | - | - |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 121 | asserting | - | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 123 | asserting | - | - | - |
| ACCEPT-Z | accept_rows.sh | 197 | asserting | - | - | - |
| ACCEPT-ZZ | accept_rows.sh | 225 | asserting | - | - | - |
| AF-FIRSTOPEN | r03_tab_rows.sh | 149 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 195 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2464 | manual | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2466 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2468 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2470 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2472 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2474 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 584 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 586 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 602 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 609 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 613 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 732 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 734 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 736 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 745 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2642 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2644 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2646 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2656 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2658 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 59 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2685 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2689 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2699 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2701 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 334 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 355 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 356 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 357 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 159 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 145 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 133 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 168 | manual | - | ARS | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 165 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 169 | manual | - | ARS | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 316 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 318 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 336 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 338 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 340 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 325 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 327 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 230 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 232 | asserting | - | - | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 241 | asserting | - | CC2 | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 250 | asserting | - | CC2 | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 298 | asserting | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 269 | control | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 258 | asserting | - | CC2 | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 180 | asserting | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 288 | asserting | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 329 | asserting | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 210 | control | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 199 | control | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 216 | manual | - | - | - |
| BC0 | breadcrumb_rows.sh | 147 | asserting | - | - | - |
| BC1 | breadcrumb_rows.sh | 122 | asserting | - | - | - |
| BC2 | breadcrumb_rows.sh | 127 | asserting | - | - | - |
| BC3 | breadcrumb_rows.sh | 132 | asserting | - | - | - |
| BC4 | breadcrumb_rows.sh | 137 | asserting | - | - | - |
| BC5 | breadcrumb_rows.sh | 152 | asserting | - | - | - |
| BCPRE | breadcrumb_rows.sh | 117 | asserting | - | - | - |
| BIG-CAP | bigfile_rows.sh | 621 | asserting | - | BIG_SIZE | R01a |
| BIG-CAP-GOTO | bigfile_rows.sh | 1033 | asserting | - | KENTER (proximity; the row reads BIG_SIZE) | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 873 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 780 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 797 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 802 | asserting | - | - | R01a |
| BOOT | preview_scale.sh | 201 | asserting | - | - | - |
| BOOT | r12_rows.sh | 109 | asserting | - | - | - |
| BOOT | r12_rows.sh | 137 | asserting | - | BOOT_ROWS (proximity) | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 250 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 283 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 264 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 204 | asserting | - | - | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 218 | manual | - | CH | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 220 | manual | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 237 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 241 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 229 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 233 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 292 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 299 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 305 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 307 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 272 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 476 | asserting | - | ED00 (proximity; the row reads ANRROW) | F08 |
| CLOSE1 | qa_touch.sh | 388 | asserting | - | N1D | - |
| COLD-TYPE-CTL | caret_rows.sh | 1098 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1106 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1100 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1102 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1104 | asserting | - | - | R06 |
| COPYCTL | r05_copy_rows.sh | 135 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 138 | manual | - | COPY_OFF (proximity) | - |
| CWD-AFTER | term_cwd_identity.sh | 240 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 190 | asserting | - | - | - |
| D01 | diff_frames.sh | 192 | asserting | - | - | - |
| D02 | diff_frames.sh | 196 | asserting | - | - | - |
| D03 | diff_frames.sh | 198 | asserting | - | - | - |
| D04 | diff_frames.sh | 209 | asserting | - | - | - |
| D05 | diff_frames.sh | 365 | asserting | - | - | - |
| D06 | diff_frames.sh | 370 | asserting | - | - | - |
| D06P | diff_frames.sh | 373 | asserting | - | - | - |
| D08 | diff_frames.sh | 381 | asserting | - | - | - |
| D09 | diff_frames.sh | 383 | asserting | - | - | - |
| D10 | diff_frames.sh | 385 | asserting | - | - | - |
| D11 | diff_frames.sh | 387 | asserting | - | - | - |
| D13 | diff_frames.sh | 389 | asserting | - | - | - |
| D14 | diff_frames.sh | 423 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 425 | asserting | - | DJFULL (proximity) | - |
| DBG-IMEUP | ime_dbg.sh | 105 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 115 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 110 | asserting | - | - | - |
| DBG0 | debug_rows.sh | 123 | manual | - | L1 (proximity) | - |
| DBG0 | debug_rows.sh | 165 | asserting | - | - | - |
| DBG1 | debug_rows.sh | 124 | manual | - | L1 (proximity) | - |
| DBG1 | debug_rows.sh | 211 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 214 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 219 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 220 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 125 | manual | - | DBG_EXPECT_RED | - |
| DBG1-CONTROL | debug_rows.sh | 212 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 215 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 126 | manual | - | DBG_EXPECT_RED | - |
| DBG2 | debug_rows.sh | 222 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 223 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DEND | diff_frames.sh | 447 | asserting | - | - | - |
| DF-KEY | diff_frames.sh | 131 | asserting | - | - | - |
| DF-SSH | diff_frames.sh | 136 | asserting | - | - | - |
| DFIT | diff_frames.sh | 313 | asserting | - | - | - |
| DFS13A | diff_frames.sh | 359 | asserting | - | - | - |
| DFS13B | diff_frames.sh | 354 | asserting | - | - | - |
| DIMS | diff_frames.sh | 186 | asserting | - | - | - |
| DIRTY1 | qa_touch.sh | 784 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 252 | asserting | - | - | - |
| DJSTEP | diff_frames.sh | 420 | asserting | - | DJFULL | - |
| DLAND | diff_frames.sh | 346 | asserting | - | - | - |
| DMENU | diff_frames.sh | 204 | asserting | - | - | - |
| DOC | preview_scale.sh | 110 | asserting | - | - | - |
| DPAGE | diff_frames.sh | 440 | asserting | - | - | - |
| DSTATE1 | diff_frames.sh | 455 | asserting | - | - | - |
| DSTATE2 | diff_frames.sh | 457 | asserting | - | - | - |
| DSTATE3 | diff_frames.sh | 463 | asserting | - | - | - |
| DSTATE4 | diff_frames.sh | 466 | asserting | - | - | - |
| DTERM | diff_frames.sh | 163 | asserting | - | - | - |
| DTERM | diff_frames.sh | 164 | asserting | - | - | - |
| EF01 | qa_features.sh | 73 | asserting | - | - | - |
| EF02 | qa_features.sh | 75 | asserting | - | - | - |
| EF03 | qa_features.sh | 77 | asserting | - | - | - |
| EF03b | qa_features.sh | 79 | asserting | - | - | - |
| EF04 | qa_features.sh | 81 | asserting | - | - | - |
| EF05 | qa_features.sh | 83 | asserting | - | - | - |
| EF06 | qa_features.sh | 85 | asserting | - | - | - |
| EF07 | qa_features.sh | 87 | asserting | - | - | - |
| EF08 | qa_features.sh | 89 | manual | - | - | - |
| EF08c | qa_features.sh | 93 | asserting | - | - | - |
| EF08e | qa_features.sh | 97 | asserting | - | - | - |
| EF08s | qa_features.sh | 99 | asserting | - | - | - |
| EF08t | qa_features.sh | 101 | asserting | - | - | - |
| EF08u | qa_features.sh | 91 | asserting | - | - | - |
| EF08x | qa_features.sh | 95 | asserting | - | - | - |
| EF09 | qa_features.sh | 185 | manual | - | - | - |
| EF09 | qa_features.sh | 187 | asserting | - | - | - |
| EF09 | qa_features.sh | 189 | asserting | - | - | - |
| EF09-CTL | qa_features.sh | 191 | control | - | - | F10 |
| EF10 | qa_features.sh | 194 | manual | - | - | - |
| EF11 | qa_features.sh | 196 | asserting | - | - | - |
| EF12 | qa_features.sh | 199 | asserting | - | - | - |
| EF13 | qa_features.sh | 201 | asserting | - | - | - |
| EF14 | qa_features.sh | 203 | asserting | - | - | - |
| EF15 | qa_features.sh | 205 | manual | - | - | - |
| EF16 | qa_features.sh | 207 | asserting | - | - | - |
| EF17 | qa_features.sh | 209 | asserting | - | - | - |
| EF18 | qa_features.sh | 211 | asserting | - | - | - |
| EF19 | qa_features.sh | 214 | asserting | - | - | - |
| EF20 | qa_features.sh | 216 | asserting | - | - | - |
| EF24 | qa_features.sh | 105 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 115 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 117 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 112 | asserting | - | - | - |
| EF25 | qa_features.sh | 124 | asserting | - | - | - |
| EF26 | qa_features.sh | 126 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 954 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 83 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 101 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 66 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 114 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 250 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 558 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 843 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 845 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 880 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 254 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 256 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 262 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 266 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 274 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 276 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 286 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 288 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 294 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 935 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 937 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 939 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 941 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 185 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 193 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 199 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 201 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 203 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 207 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 219 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 224 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 230 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 897 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 899 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 901 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 903 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 905 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 878 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2306 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 871 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 873 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 854 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 856 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2276 | asserting | - | - | - |
| F04-FIND | run_f01_f22.sh | 1882 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 960 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 962 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 976 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 978 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 980 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 697 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 699 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 744 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 746 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 758 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 771 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 773 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 775 | asserting | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 778 | control | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1877 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1696 | asserting | - | PG | - |
| F06-FOCUS | run_f01_f22.sh | 1022 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 1034 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1053 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1056 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1089 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1091 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1093 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1095 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1097 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1593 | asserting | - | - | - |
| F07-SFTP-SAVE | run_f01_f22.sh | 1605 | asserting | - | - | - |
| F08-PALETTE | caret_rows.sh | 503 | manual | - | CR0 | F08 |
| F08-PALETTE | caret_rows.sh | 505 | asserting | - | CR0 | F08 |
| F08-RUN | caret_rows.sh | 580 | manual | - | - | F08 |
| F08-RUN | caret_rows.sh | 582 | asserting | - | - | F08 |
| F08-RUN | caret_rows.sh | 613 | asserting | - | ROWS0 (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 628 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 638 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 640 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 645 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 647 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 649 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN-CTL | caret_rows.sh | 655 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2280 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1666 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1668 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1650 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1652 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1641 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1674 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1815 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1814 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1863 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1865 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1867 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1869 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1872 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1812 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1813 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1874 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1687 | asserting | - | PG | F10 |
| F10-WRAP | run_f01_f22.sh | 1839 | manual | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1841 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1843 | asserting | - | - | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1845 | control | - | - | F10 |
| F11-BRACKET | run_f01_f22.sh | 1736 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-JSON | run_f01_f22.sh | 1732 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1718 | manual | - | PANEL | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1720 | manual | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1722 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1724 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1622 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-END | run_f01_f22.sh | 1612 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1618 | asserting | - | - | ambiguous (F07, F19) |
| F13-C | f13_grammar_rows.sh | 156 | asserting | - | - | F13 |
| F13-CPP | f13_grammar_rows.sh | 157 | asserting | - | - | F13 |
| F13-DOCKER | f13_grammar_rows.sh | 159 | asserting | - | - | F13 |
| F13-GIT-LIST | run_f01_f22.sh | 1627 | asserting | - | - | F12 |
| F13-GO | f13_grammar_rows.sh | 151 | asserting | - | - | F13 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1744 | asserting | - | PRE | F12 |
| F13-RS | f13_grammar_rows.sh | 158 | asserting | - | - | F13 |
| F13-SQL | f13_grammar_rows.sh | 155 | asserting | - | - | F13 |
| F13-TOML | f13_grammar_rows.sh | 154 | asserting | - | - | F13 |
| F13-TS | f13_grammar_rows.sh | 152 | asserting | - | - | F13 |
| F13-YAML | f13_grammar_rows.sh | 153 | asserting | - | - | F13 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 192 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 188 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 172 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 177 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 198 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1771 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1773 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1803 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1805 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1807 | asserting | - | FB | F14 |
| F14-HOVER | run_f01_f22.sh | 1763 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1765 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1777 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1781 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1784 | asserting | - | RDLG | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1581 | asserting | - | - | ambiguous (F15, F16) |
| F15-SNIPPET | run_f01_f22.sh | 1789 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F15-SNIPPET-B | run_f01_f22.sh | 1792 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F16 | run_f01_f22.sh | 1586 | asserting | - | - | - |
| F17-SETTINGS | run_f01_f22.sh | 985 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 998 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1000 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1008 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1010 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1012 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1014 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1895 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1897 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1914 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1916 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1920 | asserting | - | OFP | F18 |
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
| F19-LOCAL-CRLF | run_f01_f22.sh | 1925 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 1931 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1114 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1116 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1118 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1135 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1137 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1139 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1141 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 329 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 384 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 386 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 988 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 862 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 860 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 131 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 133 | asserting | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 265 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 248 | asserting | - | - | - |
| FOCUSCTL | r06_focus_rows.sh | 148 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 78 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 84 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 85 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 257 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 241 | asserting | - | AFG (proximity) | - |
| FOLD1 | fold_rows.sh | 248 | asserting | - | AFG (proximity) | - |
| FOLD10 | fold_rows.sh | 302 | asserting | - | - | - |
| FOLD11 | fold_rows.sh | 307 | asserting | - | - | - |
| FOLD12-CARET | fold_rows.sh | 342 | asserting | - | - | R15 |
| FOLD12-DOWN | fold_rows.sh | 336 | asserting | - | FIXTAB | R15 |
| FOLD12-FOLD | fold_rows.sh | 331 | asserting | - | FIXTAB | R15 |
| FOLD12-MARKER | fold_rows.sh | 338 | asserting | - | FIXTAB | R15 |
| FOLD12-UNFOLD | fold_rows.sh | 333 | asserting | - | FIXTAB | R15 |
| FOLD13 | fold_rows.sh | 348 | asserting | - | - | - |
| FOLD14 | fold_rows.sh | 354 | asserting | - | - | - |
| FOLD2 | fold_rows.sh | 253 | asserting | - | AFG (proximity) | - |
| FOLD3-REPLACE | fold_rows.sh | 260 | asserting | - | - | R15 |
| FOLD3-TYPE | fold_rows.sh | 258 | asserting | - | - | R15 |
| FOLD4 | fold_rows.sh | 265 | asserting | - | - | - |
| FOLD5 | fold_rows.sh | 272 | asserting | - | - | - |
| FOLD6 | fold_rows.sh | 277 | asserting | - | - | - |
| FOLD7 | fold_rows.sh | 282 | asserting | - | - | - |
| FOLD8 | fold_rows.sh | 288 | asserting | - | - | - |
| FOLD9 | fold_rows.sh | 293 | asserting | - | - | - |
| FR-MC | fold_mc_rows.sh | 264 | manual | - | - | - |
| G0 | qa_guest2.sh | 78 | asserting | - | - | - |
| G0 | qa_guest2.sh | 79 | asserting | - | - | - |
| G0b | qa_guest2.sh | 83 | asserting | - | - | - |
| G1 | qa_guest2.sh | 102 | asserting | - | - | - |
| G1b | qa_guest2.sh | 107 | asserting | - | - | - |
| G2 | qa_guest2.sh | 113 | asserting | - | - | - |
| G2 | qa_guest2.sh | 115 | asserting | - | - | - |
| G3 | qa_guest2.sh | 123 | asserting | - | - | - |
| G4 | qa_guest2.sh | 134 | asserting | - | - | - |
| GAP-APK-ABI | gap_rows.sh | 305 | asserting | - | FD2 (proximity) | - |
| GAP-APK-ABI | gap_rows.sh | 307 | manual | - | FD2 (proximity) | - |
| GAP-FLING | gap_rows.sh | 182 | manual | - | FL | - |
| GAP-FLING | gap_rows.sh | 184 | manual | - | MOVED | - |
| GAP-FLING | gap_rows.sh | 186 | asserting | - | MOVED | - |
| GAP-FLING-DRAG | gap_rows.sh | 291 | manual | - | FT2 | - |
| GAP-FLING-DRAG | gap_rows.sh | 293 | manual | - | FT2 (proximity) | - |
| GAP-FLING-DRAG | gap_rows.sh | 295 | asserting | - | FD2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 262 | manual | - | FT2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 270 | asserting | - | MGOK | - |
| GAP-FLING-TWICE | gap_rows.sh | 237 | manual | - | FT2 | - |
| GAP-FLING-TWICE | gap_rows.sh | 239 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 241 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 243 | asserting | - | LNT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 588 | manual | - | FSCAT (proximity) | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 589 | manual | - | FSCAT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 589 | asserting | - | FSCAT | - |
| GAP-FS-DENIED | gap_rows.sh | 457 | manual | - | - | - |
| GAP-FS-DENIED | gap_rows.sh | 464 | asserting | - | FSTERM | - |
| GAP-FS-DENIED-PORT | gap_rows.sh | 466 | manual | - | FSTERM | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 509 | manual | - | - | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 509 | asserting | - | - | - |
| GAP-FS-MANIFEST | gap_rows.sh | 432 | asserting | - | WC1 (proximity) | - |
| GAP-FS-PALETTE | gap_rows.sh | 534 | asserting | - | - | - |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 495 | asserting | - | - | - |
| GAP-FS-PORT-F13 | gap_rows.sh | 528 | asserting | - | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 502 | manual | - | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 502 | asserting | - | - | - |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 518 | asserting | - | - | - |
| GAP-FS-PROMPT | gap_rows.sh | 445 | asserting | - | - | - |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 449 | asserting | - | - | - |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 443 | manual | - | - | - |
| GAP-FS-READ | gap_rows.sh | 574 | asserting | - | FSCAT | - |
| GAP-FS-READ | gap_rows.sh | 579 | manual | - | FSCAT (proximity) | - |
| GAP-FS-REVOKE | gap_rows.sh | 633 | manual | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 681 | asserting | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 683 | manual | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 685 | asserting | - | FSREVH | - |
| GAP-FS-REVOKE | gap_rows.sh | 687 | asserting | - | FSREVZ | - |
| GAP-FS-REVOKE | gap_rows.sh | 691 | manual | - | FSREVZ (proximity) | - |
| GAP-LINE-JOIN | gap_rows.sh | 318 | asserting | - | CL1 | - |
| GAP-PTY-IME | gap_rows.sh | 339 | manual | - | CL1 (proximity) | - |
| GAP-PTY-IME | gap_rows.sh | 343 | asserting | - | CL1 (proximity) | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 130 | asserting | - | SAME | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 147 | asserting | - | CS | - |
| GAP-TERM-BASIC | gap_rows.sh | 362 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 369 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 381 | asserting | - | TB_SKIP | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 140 | asserting | - | CS | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 113 | asserting | - | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 390 | manual | - | WA0 | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 391 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 394 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 411 | manual | - | PALLEFT | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 413 | asserting | - | WC1 | - |
| GIT-SCROLL | split_rows.sh | 252 | manual | - | - | - |
| GIT-WRAP | split_rows.sh | 257 | manual | - | - | - |
| GIT-WRAP-CLIP | split_rows.sh | 320 | manual | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 287 | asserting | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 289 | manual | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 304 | asserting | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 306 | manual | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 314 | asserting | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 316 | manual | - | - | - |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 274 | control | - | - | - |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 284 | asserting | - | - | - |
| GT1 | qa_touch.sh | 491 | asserting | - | B6 | - |
| GT2 | qa_touch.sh | 500 | manual | - | CE2 | - |
| GT2 | qa_touch.sh | 502 | manual | - | CE2 (proximity) | - |
| GT2 | qa_touch.sh | 504 | asserting | - | CE2 | - |
| GT3 | qa_touch.sh | 510 | manual | - | CE2 (proximity) | - |
| GT4 | qa_touch.sh | 514 | asserting | - | CE2 (proximity) | - |
| GT5 | pty_rows.sh | 181 | asserting | - | - | F06 |
| GT5 | pty_rows.sh | 182 | manual | - | - | F06 |
| GT5 | qa_touch.sh | 525 | asserting | - | C1B | F06 |
| GT5 | maestro/run_maestro.sh | 178 | asserting | - | - | F06 |
| GT5b | maestro/run_maestro.sh | 180 | asserting | - | - | - |
| GT5c | qa_touch.sh | 518 | asserting | - | C1B | - |
| GT5d | qa_touch.sh | 519 | asserting | - | C1B | - |
| GT6 | qa_touch.sh | 534 | manual | - | TP6 | F06 |
| GT6 | qa_touch.sh | 536 | manual | - | TP6 (proximity) | F06 |
| GT6 | qa_touch.sh | 538 | asserting | - | TP6 | F06 |
| GT7 | qa_touch.sh | 542 | asserting | - | B7 | F06 |
| GT8 | qa_touch.sh | 544 | manual | - | B7 | F06b |
| GT8 | maestro/run_maestro.sh | 184 | manual | - | - | F06b |
| GUEST0 | qa_touch.sh | 398 | asserting | - | - | - |
| GUEST1 | qa_touch.sh | 406 | asserting | - | - | - |
| HF0 | qa_touch.sh | 548 | asserting | - | B7 | - |
| HF1 | qa_touch.sh | 550 | asserting | - | B7 | - |
| HF2 | qa_touch.sh | 553 | asserting | - | B7 | - |
| HF3 | qa_touch.sh | 555 | asserting | - | B7 | - |
| HF4 | pty_rows.sh | 188 | asserting | - | - | F06 |
| HF4 | pty_rows.sh | 189 | manual | - | - | F06 |
| HF4 | qa_touch.sh | 562 | asserting | - | LB | F06 |
| HF4 | maestro/run_maestro.sh | 179 | asserting | - | - | F06 |
| HF5 | qa_touch.sh | 564 | manual | - | LB | - |
| HF6 | qa_touch.sh | 566 | asserting | - | LB | - |
| IDENTITY | preview_scale.sh | 182 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 75 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 79 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 80 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 107 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 114 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 117 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 124 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 177 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 179 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 156 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 159 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 196 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 198 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 201 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 242 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 235 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 238 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 221 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 184 | manual | - | - | - |
| INSTALL | preview_scale.sh | 178 | asserting | - | - | - |
| KB | diff_frames.sh | 476 | asserting | - | - | - |
| KFLOW-GRANT | land_keyboard_flow.sh | 663 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 595 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 641 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 606 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 626 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 289 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 291 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 293 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 298 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 300 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 305 | manual | - | - | - |
| L1 | landscape_rows.sh | 307 | asserting | - | - | - |
| L2 | landscape_rows.sh | 315 | manual | - | - | - |
| L2 | landscape_rows.sh | 317 | asserting | - | - | - |
| L3 | landscape_rows.sh | 323 | asserting | - | - | - |
| L3-BAND | landscape_rows.sh | 338 | manual | - | - | R15 |
| L3-BAND | landscape_rows.sh | 340 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 343 | manual | - | - | R15 |
| L3b | landscape_rows.sh | 354 | manual | - | - | - |
| L3b | landscape_rows.sh | 356 | manual | - | - | - |
| L3b | landscape_rows.sh | 358 | asserting | - | - | - |
| L4 | landscape_rows.sh | 363 | manual | - | - | - |
| L5 | landscape_rows.sh | 370 | manual | - | - | - |
| L5 | landscape_rows.sh | 372 | asserting | - | - | - |
| L6 | landscape_rows.sh | 207 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 212 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 217 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 235 | asserting | - | - | - |
| L6C | landscape_rows.sh | 447 | manual | - | - | - |
| L6C | landscape_rows.sh | 449 | manual | - | - | - |
| L7 | landscape_rows.sh | 378 | asserting | - | - | - |
| L8 | landscape_rows.sh | 402 | manual | - | TR | - |
| L8 | landscape_rows.sh | 406 | asserting | - | LANDLOG | - |
| L9 | landscape_rows.sh | 421 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 423 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 425 | asserting | - | LANDLOG (proximity) | - |
| LINK0 | qa_touch.sh | 691 | asserting | - | - | - |
| LINK0b | qa_touch.sh | 695 | asserting | - | - | - |
| LINK0c | qa_touch.sh | 699 | asserting | - | - | - |
| LINK1 | qa_touch.sh | 759 | asserting | - | - | - |
| LINK10 | qa_touch.sh | 766 | asserting | - | - | - |
| LINK2 | qa_touch.sh | 760 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 761 | asserting | - | - | - |
| LINK4 | qa_touch.sh | 762 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 763 | asserting | - | - | - |
| LINK6 | qa_touch.sh | 764 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 767 | asserting | - | - | - |
| LINK8 | qa_touch.sh | 700 | asserting | - | - | - |
| LINK9 | qa_touch.sh | 706 | asserting | - | - | - |
| LS-SHOWN | term_pane_facts.sh | 238 | asserting | - | - | F06 |
| MA01 | maestro/run_maestro.sh | 89 | asserting | - | - | - |
| MA02 | maestro/run_maestro.sh | 97 | asserting | - | - | F06 |
| MA03 | maestro/run_maestro.sh | 104 | asserting | - | - | F06 |
| MA04 | maestro/run_maestro.sh | 112 | asserting | - | - | F06 |
| MA04b | maestro/run_maestro.sh | 113 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 127 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 134 | asserting | - | - | - |
| MA06b | maestro/run_maestro.sh | 135 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 142 | asserting | - | - | - |
| MA08 | maestro/run_maestro.sh | 156 | asserting | - | - | - |
| MA09 | maestro/run_maestro.sh | 162 | asserting | - | - | - |
| MA10 | maestro/run_maestro.sh | 168 | asserting | - | - | - |
| MB1 | qa_touch.sh | 586 | asserting | - | LB (proximity) | - |
| MB2 | qa_touch.sh | 594 | asserting | - | - | - |
| MB3-CLOSE | qa_touch.sh | 608 | asserting | - | - | - |
| MB3-OPEN | qa_touch.sh | 603 | asserting | - | - | - |
| MC-SCROLL | fold_mc_rows.sh | 250 | asserting | - | - | - |
| NAV1 | qa_touch.sh | 618 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 640 | asserting | - | P3 (proximity) | - |
| NAV2 | qa_touch.sh | 642 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 644 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 647 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 657 | asserting | - | NAV2NODES (proximity) | - |
| OPEN | preview_scale.sh | 206 | asserting | - | - | - |
| OPEN | preview_scale.sh | 208 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 283 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 286 | manual | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 289 | asserting | - | - | - |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 267 | asserting | - | - | - |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 270 | asserting | - | - | - |
| PALETTE-STAGE | r11a_hunk_rows.sh | 274 | asserting | - | - | - |
| PALRAIL-CTRL | pal_rail_rows.sh | 161 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 191 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 202 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 231 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 233 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 237 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 240 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 224 | asserting | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 227 | manual | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 230 | asserting | - | - | - |
| PANEL-ENTRY | r11a_hunk_rows.sh | 175 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 191 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 193 | manual | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 195 | asserting | - | - | - |
| PANEL-STAGE | r11a_hunk_rows.sh | 201 | asserting | - | - | - |
| PERSIST-KILL-KIND | persist_rows.sh | 279 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 284 | manual | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 316 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 348 | asserting | - | - | F20 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 92 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 101 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 107 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 118 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 120 | asserting | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 124 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 92 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 97 | asserting | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 99 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 92 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 100 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 107 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 114 | asserting | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 123 | manual | - | - | - |
| PREFLIGHT | preview_scale.sh | 63 | asserting | - | - | - |
| PREFLIGHT | preview_scale.sh | 65 | asserting | - | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1591 | asserting | - | - | - |
| PTY0 | pty_rows.sh | 117 | asserting | - | - | - |
| PTY0a | pty_rows.sh | 138 | manual | - | HN | - |
| PTY0a-hw | pty_rows.sh | 141 | manual | - | HN | - |
| PTY0b | pty_rows.sh | 158 | asserting | - | - | - |
| PTY0b | pty_rows.sh | 160 | manual | - | - | - |
| PTY0f | pty_rows.sh | 134 | asserting | - | HN | - |
| PTY1 | pty_rows.sh | 166 | asserting | - | - | - |
| PTY1 | pty_rows.sh | 167 | manual | - | - | - |
| PTY10 | pty_rows.sh | 252 | manual | - | - | - |
| PTY11-CLOSE | pty_rows.sh | 259 | asserting | - | - | - |
| PTY11-REOPEN | pty_rows.sh | 262 | asserting | - | - | - |
| PTY12-EXPLORER | pty_rows.sh | 296 | manual | - | - | - |
| PTY12-GIT | pty_rows.sh | 278 | asserting | - | - | - |
| PTY12-KEEP | pty_rows.sh | 300 | manual | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 272 | asserting | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 281 | asserting | - | - | - |
| PTY2 | pty_rows.sh | 174 | asserting | - | - | - |
| PTY2 | pty_rows.sh | 175 | manual | - | - | - |
| PTY5 | pty_rows.sh | 195 | asserting | - | - | - |
| PTY5 | pty_rows.sh | 196 | manual | - | - | - |
| PTY6 | pty_rows.sh | 208 | manual | - | - | - |
| PTY6 | pty_rows.sh | 211 | asserting | - | - | - |
| PTY6 | pty_rows.sh | 212 | manual | - | - | - |
| PTY6 | pty_rows.sh | 214 | manual | - | - | - |
| PTY6 | pty_rows.sh | 216 | manual | - | - | - |
| PTY8 | pty_rows.sh | 239 | manual | - | - | - |
| PTY8 | pty_rows.sh | 241 | asserting | - | - | - |
| PTY8 | pty_rows.sh | 243 | manual | - | - | - |
| PTY8 | pty_rows.sh | 245 | manual | - | - | - |
| PTY9 | pty_rows.sh | 251 | asserting | - | - | - |
| PWD-SHOWN | term_pane_facts.sh | 226 | asserting | - | - | F06 |
| PY0 | python_lsp_rows.sh | 413 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 422 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 436 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 439 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 473 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 476 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 492 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 495 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 506 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 517 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 527 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 536 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 553 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 562 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 571 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 775 | asserting | - | - | - |
| R-ARM | qa_release.sh | 95 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 229 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 231 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 233 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 254 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 256 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 258 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 260 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 268 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 270 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 428 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 433 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 439 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 442 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 461 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 464 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 467 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 470 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 494 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 498 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 500 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 360 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 363 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 366 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 369 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 372 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 375 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 378 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 381 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 385 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 314 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 323 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 326 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 329 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 397 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 404 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 407 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 285 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 287 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 289 | asserting | - | RS (proximity) | - |
| R-FRESH | qa_release.sh | 45 | asserting | - | FRESH_OK | - |
| R-FRESH | qa_release.sh | 50 | asserting | - | FRESH_OK (proximity) | - |
| R-FRESH | qa_release.sh | 50 | asserting | - | FRESH_OK (proximity) | - |
| R-REL1 | qa_release.sh | 79 | asserting | - | - | - |
| R-REL1 | qa_release.sh | 83 | asserting | - | - | - |
| R-REL2 | qa_release.sh | 80 | asserting | - | - | - |
| R-REL2 | qa_release.sh | 80 | asserting | - | - | - |
| R-REL3 | qa_release.sh | 81 | asserting | - | - | - |
| R-REL3 | qa_release.sh | 81 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG1 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG1 | qa_release.sh | 72 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 74 | asserting | - | - | - |
| R-UPG2 | qa_release.sh | 69 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG2 | qa_release.sh | 69 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG3 | qa_release.sh | 70 | asserting | - | - | - |
| R-UPG3 | qa_release.sh | 70 | asserting | - | - | - |
| R01-SAF-12MB | run_f01_f22.sh | 1567 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1573 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1575 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1545 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1484 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1486 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1488 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2056 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2058 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2012 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2027 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2032 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2013 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2030 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2037 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 1951 | manual | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 1953 | asserting | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 1955 | manual | - | - | R01b |
| R01B-MODE | run_f01_f22.sh | 1960 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2100 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2102 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2104 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1988 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1990 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1992 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1994 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2068 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2070 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1965 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1967 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1604 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 268 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 276 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 233 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 222 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1629 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1208 | asserting | - | - | R05 |
| R05-COPYMODE | run_f01_f22.sh | 1206 | asserting | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1226 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1228 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1248 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1250 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1252 | control | - | - | R05 |
| R05-SECOND | run_f01_f22.sh | 1202 | asserting | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 116 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 126 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1204 | asserting | - | - | R05 |
| R06-CARET | caret_rows.sh | 1139 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1142 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1145 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1165 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 902 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 925 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 927 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 929 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 932 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 956 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 958 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 960 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 871 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 878 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 880 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 882 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 140 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 143 | asserting | - | - | - |
| R06-RESET-CTL | caret_rows.sh | 843 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-ROTATE | caret_rows.sh | 985 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 987 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 989 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 991 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 993 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 995 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 826 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 828 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 830 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 832 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 834 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 836 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 838 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 840 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 842 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1188 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1190 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1192 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1194 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1196 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1025 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1040 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1042 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1044 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1050 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1003 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1005 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1007 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1009 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1184 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1140 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1143 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1146 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1160 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1176 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1178 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1180 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1182 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1168 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1170 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1172 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 844 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-UNDO | caret_rows.sh | 943 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 945 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 947 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 949 | control | - | - | R06 |
| R07-BACKSPACE | r07_rows.sh | 89 | asserting | - | - | R07 |
| R07-CTRL-D | r07_rows.sh | 99 | control | - | - | R07 |
| R07-CTRL-D-UNDO | r07_rows.sh | 101 | control | - | - | R07 |
| R07-ESC | r07_rows.sh | 96 | asserting | - | - | R07 |
| R07-MULTI-TYPE | r07_rows.sh | 84 | asserting | - | - | R07 |
| R07-MULTI-UNDO | r07_rows.sh | 86 | asserting | - | - | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2294 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2298 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2303 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2316 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2318 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2327 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2329 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2305 | asserting | - | - | R08 |
| R09-REPLACE | run_f01_f22.sh | 2285 | asserting | - | - | R09 |
| R09-UNDO | run_f01_f22.sh | 2287 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 299 | control | - | - | - |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 240 | control | - | - | - |
| R11A-DISCARD | r11a_hunk_rows.sh | 257 | asserting | - | - | - |
| R11A-KEY | r11a_hunk_rows.sh | 152 | asserting | - | - | - |
| R11A-PALETTE | r11a_hunk_rows.sh | 297 | asserting | - | - | - |
| R11A-PANEL | r11a_hunk_rows.sh | 238 | asserting | - | - | - |
| R11A-SSH | r11a_hunk_rows.sh | 157 | asserting | - | - | - |
| R12-COMP | r12_rows.sh | 384 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 357 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 337 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 371 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 407 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 399 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 349 | asserting | - | R_CALL (proximity) | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 135 | control | - | - | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 137 | control | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 228 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 230 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 233 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 238 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 241 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 242 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 243 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 244 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 245 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 261 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 263 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 265 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 267 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 269 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 168 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 172 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 174 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 182 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 200 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 203 | asserting | - | - | R12 |
| R12-OUTLINE | r12_rows.sh | 309 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 325 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 291 | asserting | - | - | - |
| R12PRE | r12_rows.sh | 290 | asserting | - | - | - |
| R15-FIXTURE | tablet_rows.sh | 116 | asserting | - | - | - |
| R15-LAYOUT-LINE | tablet_rows.sh | 138 | asserting | - | ANY | - |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 209 | asserting | - | OFF | - |
| R15MENU-411-VIS | tablet_rows.sh | 210 | manual | - | OFF | - |
| R15MENU-LAND-ROW | tablet_rows.sh | 192 | asserting | - | CW | - |
| R15MENU-LAND-VIS | tablet_rows.sh | 193 | manual | - | CW | - |
| R15SHORT-ALIVE | tablet_rows.sh | 164 | asserting | - | - | - |
| R15SHORT-LAYOUT | tablet_rows.sh | 165 | manual | - | - | - |
| R15SHORT-LINE | tablet_rows.sh | 162 | asserting | - | ANY | - |
| R15SHORT-SPLIT | tablet_rows.sh | 163 | asserting | - | - | - |
| R15TAB-ALIVE | tablet_rows.sh | 141 | asserting | - | ANY | - |
| R15TAB-DOCK | tablet_rows.sh | 139 | asserting | - | ANY | - |
| R15TAB-LAYOUT | tablet_rows.sh | 142 | manual | - | ANY | - |
| R15TAB-RESTORE | tablet_rows.sh | 200 | asserting | - | CW | - |
| R15TAB-SPLIT | tablet_rows.sh | 140 | asserting | - | ANY | - |
| R15a-ARABIC-CARET | r15a_rows.sh | 128 | asserting | - | - | - |
| R15a-ARABIC-WRAP | r15a_rows.sh | 125 | asserting | - | - | - |
| R15a-BACK | r15a_rows.sh | 118 | manual | - | - | - |
| R15a-COLD | r15a_rows.sh | 103 | asserting | - | - | - |
| R15a-PYSTATUS | r15a_rows.sh | 115 | asserting | - | - | - |
| R15a-REOPEN | r15a_rows.sh | 111 | asserting | - | - | - |
| R15a-SPLIT | r15a_rows.sh | 141 | manual | - | - | - |
| R15a-VIEW-FILE | r15a_rows.sh | 97 | asserting | - | - | - |
| R15a-VIEW-TEXT | r15a_rows.sh | 95 | asserting | - | - | - |
| R15a-WARM | r15a_rows.sh | 107 | asserting | - | - | - |
| R15a-WIDTH | r15a_rows.sh | 136 | asserting | - | - | - |
| R16a-COLD-MEDIAN | r16_rows.sh | 113 | asserting | - | - | - |
| R16a-COLD-STATUSBAR | r16_rows.sh | 117 | asserting | - | - | - |
| R16a-QUICKOPEN | r16_rows.sh | 185 | asserting | - | HIT | - |
| R16a-QUICKOPEN-100 | r16_rows.sh | 189 | manual | - | HIT | - |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 186 | control | - | HIT | - |
| R16a-SOAK | r16_rows.sh | 285 | asserting | - | P0 | - |
| R16a-THEME-CYCLE | r16_rows.sh | 256 | manual | - | - | - |
| R16a-THEME-CYCLE | r16_rows.sh | 258 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 265 | manual | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 267 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 269 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 271 | asserting | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 157 | manual | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 159 | asserting | - | - | - |
| R16a-TREE-5000-CTL | r16_rows.sh | 161 | control | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 235 | manual | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 237 | asserting | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 240 | asserting | - | - | - |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 242 | control | - | - | - |
| RD-DIRTY | subfolder_restart_dirty.sh | 239 | manual | - | - | R18 |
| RD-DIRTY | subfolder_restart_dirty.sh | 414 | asserting | - | LAYOUT_N | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 238 | manual | - | - | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 253 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 230 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 234 | manual | - | - | R18 |
| REMOTE-LIST | remote_open_probe.sh | 248 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 259 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 261 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 266 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 271 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 273 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 277 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 279 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 249 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 259 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 261 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 267 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 271 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 274 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 280 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 287 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 292 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 294 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 238 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 247 | asserting | - | - | F06 |
| RESULT | preview_scale.sh | 69 | asserting | - | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - | - |
| RESULT | preview_scale.sh | 229 | asserting | - | - | - |
| ROWHEIGHT | diff_frames.sh | 312 | asserting | - | - | - |
| RT-MC | split_rows.sh | 211 | asserting | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 221 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 159 | asserting | - | - | - |
| RT6 | qa_features.sh | 162 | asserting | - | - | - |
| SB1 | qa_touch.sh | 809 | asserting | - | AB3R | - |
| SB2 | qa_touch.sh | 813 | asserting | - | SB1H | - |
| SESSION-SAME | term_cwd_identity.sh | 231 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 664 | asserting | - | NAV2NODES (proximity) | - |
| SET2 | qa_touch.sh | 669 | asserting | - | - | - |
| SET3 | qa_touch.sh | 676 | asserting | - | - | - |
| SET3 | qa_touch.sh | 678 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 674 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 676 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 678 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 680 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 682 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 684 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 686 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 692 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 540 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 542 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 547 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 492 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 494 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 402 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 404 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 406 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 408 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 412 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 414 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 733 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 735 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 344 | manual | - | - | - |
| SH-1-ssh | split_rows.sh | 341 | asserting | - | - | - |
| SH-2 | split_rows.sh | 338 | asserting | - | - | - |
| SHIM | split_rows.sh | 331 | asserting | - | - | - |
| SP1 | split_rows.sh | 139 | asserting | - | - | - |
| SP10 | split_rows.sh | 247 | manual | - | - | - |
| SP11 | split_rows.sh | 175 | asserting | - | - | - |
| SP12 | split_rows.sh | 241 | asserting | - | - | - |
| SP12pre | split_rows.sh | 234 | asserting | - | - | - |
| SP13 | split_rows.sh | 171 | asserting | - | - | - |
| SP14 | fold_mc_rows.sh | 143 | asserting | - | - | - |
| SP15 | fold_mc_rows.sh | 147 | asserting | - | - | - |
| SP16 | split_rows.sh | 324 | manual | - | - | - |
| SP2 | split_rows.sh | 143 | asserting | - | - | - |
| SP3 | split_rows.sh | 147 | manual | - | - | - |
| SP4 | split_rows.sh | 149 | manual | - | - | - |
| SP4b | split_rows.sh | 163 | manual | - | - | - |
| SP5 | split_rows.sh | 152 | asserting | - | - | - |
| SP6 | split_rows.sh | 156 | asserting | - | - | - |
| SP8 | split_rows.sh | 167 | asserting | - | - | - |
| SP9 | split_rows.sh | 179 | manual | - | - | - |
| SPISO | split_rows.sh | 160 | asserting | - | - | - |
| SPLIT-FOLD-14 | split_rows.sh | 187 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 191 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 249 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 232 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 254 | asserting | - | - | R18 |
| T03-COLLIDE | tree_rows.sh | 123 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 147 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 163 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 179 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 171 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 114 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 131 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 96 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 101 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 188 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 154 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 140 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 189 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 149 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 184 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 208 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 192 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 163 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 139 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 157 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 124 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 127 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 200 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 172 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 182 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 211 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 415 | asserting | - | - | - |
| TA2 | qa_touch.sh | 419 | asserting | - | - | - |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2380 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2346 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2376 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2376 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 394 | asserting | - | N1D | - |
| TEP-ACCESS | terminal_exec_probe.sh | 236 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 249 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 295 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 225 | asserting | - | - | F06 |
| TERM-CONTINUES | term_newroot_explicit.sh | 439 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 440 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 159 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 161 | control | - | - | - |
| TERM-DEATH-CTL | pty_rows.sh | 498 | control | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 469 | manual | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 472 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 413 | manual | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 415 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 426 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 405 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 407 | asserting | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 431 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 438 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 441 | asserting | - | DMARK | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 450 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 459 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 461 | asserting | - | DMARK (proximity) | F06 |
| TERM-EXPLICIT | term_newroot_explicit.sh | 407 | asserting | - | KEY_MARK (proximity) | R18 |
| TERM-FS-READ | term_probe_rows.sh | 143 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 490 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 187 | asserting | - | LSP_N (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 516 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 534 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 558 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 560 | asserting | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 517 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 535 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 569 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 583 | control | - | CTLMARK (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 150 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 151 | asserting | - | - | - |
| TERMCHORD-CTRL | term_chords_rows.sh | 68 | control | - | - | - |
| TERMCHORD-E | term_chords_rows.sh | 97 | manual | - | SZ | - |
| TERMCHORD-G | term_chords_rows.sh | 85 | asserting | - | SZ | - |
| TERMCHORD-P | term_chords_rows.sh | 77 | asserting | - | SZ | - |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 91 | asserting | - | SZ | - |
| TERMRESIZE1 | qa_touch.sh | 439 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 441 | asserting | - | - | F06 |
| TERMRESIZE1-CTL | qa_touch.sh | 443 | control | - | - | F06 |
| TREE | run_f01_f22.sh | 2347 | manual | - | TREE_ROW | - |
| TREE | run_f01_f22.sh | 2377 | asserting | - | P5 | - |
| TS-COMPLETE | ts_rows.sh | 193 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 195 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 197 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 160 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 131 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 138 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 136 | asserting | - | - | - |
| TS-INSTALL | ts_rows.sh | 122 | asserting | - | - | - |
| TS-RESTART | ts_rows.sh | 208 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 213 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 128 | asserting | - | - | - |
| TSPRE | ts_rows.sh | 114 | asserting | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 156 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 162 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 118 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 110 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 125 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 164 | asserting | - | - | - |
| TSW-AFTER | terminal_switch_control.sh | 164 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 135 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 151 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 448 | asserting | - | - | F06 |
| TT1 | qa_touch.sh | 451 | asserting | - | B1 | F06 |
| TT1b | qa_touch.sh | 455 | asserting | - | B1 | - |
| TT2 | qa_touch.sh | 462 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 463 | asserting | - | B2 | F06 |
| TT3 | qa_touch.sh | 466 | asserting | - | B2 | F06 |
| TT4 | qa_touch.sh | 477 | asserting | - | B2 (proximity) | F06 |
| TT5 | qa_touch.sh | 479 | asserting | - | B2 (proximity) | F06 |
| TT6 | qa_touch.sh | 483 | asserting | - | B6 | F06 |
| TV0 | qa_touch.sh | 304 | asserting | - | - | - |
| TV1 | qa_touch.sh | 309 | asserting | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 310 | manual | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 311 | asserting | - | TAP_SENT | - |
| TV1d | qa_touch.sh | 365 | asserting | - | TAP_SENT (proximity) | - |
| TV2 | qa_touch.sh | 332 | asserting | - | CHOOSER_STUCK | - |
| TV2 | qa_touch.sh | 333 | manual | - | LAUNCHED | - |
| TV2 | qa_touch.sh | 334 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 339 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 340 | manual | - | LAUNCHED | - |
| TV3 | qa_touch.sh | 341 | asserting | - | TAP_SENT | - |
| TV3d | qa_touch.sh | 375 | asserting | - | N1D | - |
| TV4 | qa_touch.sh | 357 | manual | - | TAP_SENT (proximity) | - |
| TV4 | qa_touch.sh | 358 | manual | - | TAP_SENT (proximity) | - |
| TV5 | qa_touch.sh | 324 | manual | - | LAUNCHED | - |
| TV5 | qa_touch.sh | 325 | asserting | - | CHOOSER_STUCK | - |
| TV5 | qa_touch.sh | 326 | asserting | - | CHOOSER_STUCK | - |
| TV5d | qa_touch.sh | 371 | manual | - | N1D | - |
| TV5d | qa_touch.sh | 372 | asserting | - | N1D | - |
| TXT-OPEN | term_text_rows.sh | 233 | asserting | - | - | F06 |
| TXT-OPEN | term_text_rows.sh | 234 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 254 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 255 | manual | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 256 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 109 | asserting | - | - | F06 |
| TXT0 | term_text_rows.sh | 265 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 123 | asserting | - | - | F06 |
| TXT1 | term_text_rows.sh | 273 | asserting | - | - | F06 |
| TXT2 | term_text_rows.sh | 280 | asserting | - | - | F06 |
| TXT3 | term_text_rows.sh | 293 | asserting | - | - | F06 |
| TXT3 | term_text_selftest.sh | 106 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 357 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 363 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 101 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 121 | asserting | - | - | F06 |
| TXT5 | term_text_rows.sh | 306 | manual | - | - | F06 |
| TXT5 | term_text_rows.sh | 307 | asserting | - | - | F06 |
| UX1-BINARY | ux1_rows.sh | 154 | manual | - | U2 (proximity) | - |
| UX1-LINK | ux1_rows.sh | 157 | manual | - | U2 (proximity) | - |
| UX1-MENU | ux1_rows.sh | 114 | manual | - | MG | - |
| UX1-MENU-BAR | ux1_rows.sh | 113 | asserting | - | MG | - |
| UX1-SETTINGS | ux1_rows.sh | 118 | manual | - | MG | - |
| UX1-WELCOME | ux1_rows.sh | 133 | asserting | - | T3 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 140 | asserting | - | U2 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 142 | manual | - | U2 | - |
| UX1-WELCOME2 | ux1_rows.sh | 147 | manual | - | U2 (proximity) | - |
| UX2-CHROME | ux2_rows.sh | 192 | asserting | - | - | - |
| UX2-CLIPARROW | ux2_rows.sh | 212 | manual | - | - | - |
| UX2-EXITS | ux2_rows.sh | 139 | asserting | - | - | - |
| UX2-KBSHIFT | ux2_rows.sh | 179 | asserting | - | MOPEN (proximity) | - |
| UX2-MENUSCROLL | ux2_rows.sh | 155 | asserting | - | MOPEN | - |
| UX2-MENUSCROLL | ux2_rows.sh | 157 | manual | - | MOPEN | - |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 153 | asserting | - | MOPEN | - |
| UX2-SETTINGS | ux2_rows.sh | 217 | manual | - | - | - |
| W01-NODES | gate_walk.sh | 112 | asserting | - | - | - |
| W02-NODES | gate_walk.sh | 115 | asserting | - | - | - |
| W03-NODES | gate_walk.sh | 118 | asserting | - | - | - |
| W04-NODES | gate_walk.sh | 121 | asserting | - | - | - |
| W05-NODES | gate_walk.sh | 133 | asserting | - | - | - |
| W06-NODES | gate_walk.sh | 137 | asserting | - | - | - |
| W07-NODES | gate_walk.sh | 140 | asserting | - | - | - |
| W08-SETTINGS-CLOSED | gate_walk.sh | 146 | asserting | - | - | - |
| W08-THEME-PIXELS | gate_walk.sh | 144 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 157 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 175 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 165 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 168 | asserting | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 176 | manual | - | - | - |
| W11-NODES | gate_walk.sh | 183 | asserting | - | - | - |
| W11-TERMINAL-CLOSED | gate_walk.sh | 179 | asserting | - | - | - |
| W12-ARABIC-SAVED | gate_walk.sh | 199 | asserting | - | ARN | - |
| W12-EDITOR-FOCUS | gate_walk.sh | 186 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 285 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 287 | asserting | - | - | - |
| W14-REGRESSION | gate_walk.sh | 273 | asserting | - | - | - |
| WEL1 | qa_touch.sh | 381 | asserting | - | N1D | - |
| WELCOME-TAB | r12_rows.sh | 104 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 131 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 133 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 135 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 818 | asserting | - | SB1H | - |
