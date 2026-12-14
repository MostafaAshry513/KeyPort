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
| ACCEPT-AL | accept_rows.sh | 203 | asserting | - | - | - |
| ACCEPT-CLEAN | accept_rows.sh | 153 | asserting | - | - | - |
| ACCEPT-ESC | accept_rows.sh | 175 | asserting | - | - | - |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 184 | asserting | - | - | - |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 112 | asserting | - | - | - |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 262 | asserting | - | FM1 | - |
| ACCEPT-FILE | accept_rows.sh | 269 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 275 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 277 | manual | - | - | - |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 295 | manual | - | - | - |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 115 | asserting | - | - | - |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 131 | asserting | - | - | - |
| ACCEPT-FUZZY | accept_rows.sh | 213 | asserting | - | - | - |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 101 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 145 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 148 | manual | - | - | - |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 154 | asserting | - | G3 | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 138 | manual | - | - | - |
| ACCEPT-IME-MID | completion_ime_rows.sh | 96 | asserting | - | - | - |
| ACCEPT-MID | accept_rows.sh | 242 | asserting | - | - | - |
| ACCEPT-MID-OTHER | accept_rows.sh | 258 | asserting | - | - | - |
| ACCEPT-NEG | completion_ime_rows.sh | 106 | asserting | - | - | - |
| ACCEPT-PY | accept_rows.sh | 336 | manual | - | AFG (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 352 | manual | - | PYL2 (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 354 | asserting | - | PYL2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 337 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 369 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 371 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 131 | manual | - | PF3 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 133 | asserting | - | PF3 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 338 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 382 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 384 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-RESTART | accept_rows.sh | 166 | asserting | - | - | - |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 206 | manual | - | - | - |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 254 | asserting | - | FM1 | - |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 265 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 267 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 240 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 242 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 253 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 255 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 131 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 159 | asserting | - | - | - |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 179 | asserting | - | - | - |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 202 | asserting | - | - | - |
| ACCEPT-TAB | accept_rows.sh | 230 | asserting | - | - | - |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 118 | asserting | - | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 122 | asserting | - | - | - |
| ACCEPT-Z | accept_rows.sh | 194 | asserting | - | - | - |
| ACCEPT-ZZ | accept_rows.sh | 222 | asserting | - | - | - |
| AF-FIRSTOPEN | r03_tab_rows.sh | 147 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 193 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2373 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2375 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2377 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2379 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2381 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 547 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 549 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 565 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 572 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 576 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 687 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 689 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 691 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 700 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2549 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2551 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2553 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2563 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2565 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 59 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2592 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2596 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2601 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2603 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 314 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 335 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 336 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 337 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 160 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 146 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 134 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 169 | manual | - | ARS | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 166 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 170 | manual | - | ARS | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 313 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 315 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 333 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 335 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 337 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 322 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 324 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 227 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 229 | asserting | - | - | F17b |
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
| BC0 | breadcrumb_rows.sh | 147 | asserting | - | - | - |
| BC1 | breadcrumb_rows.sh | 122 | asserting | - | - | - |
| BC2 | breadcrumb_rows.sh | 127 | asserting | - | - | - |
| BC3 | breadcrumb_rows.sh | 132 | asserting | - | - | - |
| BC4 | breadcrumb_rows.sh | 137 | asserting | - | - | - |
| BC5 | breadcrumb_rows.sh | 152 | asserting | - | - | - |
| BCPRE | breadcrumb_rows.sh | 117 | asserting | - | - | - |
| BIG-CAP | bigfile_rows.sh | 605 | asserting | - | BIG_SIZE | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 857 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 764 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 781 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 786 | asserting | - | - | R01a |
| BOOT | r12_rows.sh | 107 | asserting | - | - | - |
| BOOT | r12_rows.sh | 135 | asserting | - | BOOT_ROWS (proximity) | - |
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
| COPYCTL | r05_copy_rows.sh | 131 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 134 | manual | - | COPY_OFF (proximity) | - |
| CWD-AFTER | term_cwd_identity.sh | 236 | asserting | - | - | F06 |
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
| DBG-IMEUP | ime_dbg.sh | 104 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 114 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 109 | asserting | - | - | - |
| DBG0 | debug_rows.sh | 116 | manual | - | L1 (proximity) | - |
| DBG0 | debug_rows.sh | 158 | asserting | - | - | - |
| DBG1 | debug_rows.sh | 117 | manual | - | L1 (proximity) | - |
| DBG1 | debug_rows.sh | 204 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 207 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 212 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1 | debug_rows.sh | 213 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 118 | manual | - | DBG_EXPECT_RED | - |
| DBG1-CONTROL | debug_rows.sh | 205 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG1-CONTROL | debug_rows.sh | 208 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 119 | manual | - | DBG_EXPECT_RED | - |
| DBG2 | debug_rows.sh | 215 | manual | - | DBG_EXPECT_RED (proximity) | - |
| DBG2 | debug_rows.sh | 216 | asserting | - | DBG_EXPECT_RED (proximity) | - |
| DEND | diff_frames.sh | 447 | asserting | - | - | - |
| DF-KEY | diff_frames.sh | 131 | asserting | - | - | - |
| DF-SSH | diff_frames.sh | 136 | asserting | - | - | - |
| DFIT | diff_frames.sh | 313 | asserting | - | - | - |
| DFS13A | diff_frames.sh | 359 | asserting | - | - | - |
| DFS13B | diff_frames.sh | 354 | asserting | - | - | - |
| DIMS | diff_frames.sh | 186 | asserting | - | - | - |
| DIRTY1 | qa_touch.sh | 746 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 250 | asserting | - | - | - |
| DJSTEP | diff_frames.sh | 420 | asserting | - | DJFULL | - |
| DLAND | diff_frames.sh | 346 | asserting | - | - | - |
| DMENU | diff_frames.sh | 204 | asserting | - | - | - |
| DOC | preview_scale.sh | 108 | asserting | - | - | - |
| DPAGE | diff_frames.sh | 440 | asserting | - | - | - |
| DSTATE1 | diff_frames.sh | 455 | asserting | - | - | - |
| DSTATE2 | diff_frames.sh | 457 | asserting | - | - | - |
| DSTATE3 | diff_frames.sh | 463 | asserting | - | - | - |
| DSTATE4 | diff_frames.sh | 466 | asserting | - | - | - |
| DTERM | diff_frames.sh | 163 | asserting | - | - | - |
| DTERM | diff_frames.sh | 164 | asserting | - | - | - |
| EF01 | qa_features.sh | 70 | asserting | - | - | - |
| EF02 | qa_features.sh | 72 | asserting | - | - | - |
| EF03 | qa_features.sh | 74 | asserting | - | - | - |
| EF03b | qa_features.sh | 76 | asserting | - | - | - |
| EF04 | qa_features.sh | 78 | asserting | - | - | - |
| EF05 | qa_features.sh | 80 | asserting | - | - | - |
| EF06 | qa_features.sh | 82 | asserting | - | - | - |
| EF07 | qa_features.sh | 84 | asserting | - | - | - |
| EF08 | qa_features.sh | 86 | manual | - | - | - |
| EF08c | qa_features.sh | 90 | asserting | - | - | - |
| EF08e | qa_features.sh | 94 | asserting | - | - | - |
| EF08s | qa_features.sh | 96 | asserting | - | - | - |
| EF08t | qa_features.sh | 98 | asserting | - | - | - |
| EF08u | qa_features.sh | 88 | asserting | - | - | - |
| EF08x | qa_features.sh | 92 | asserting | - | - | - |
| EF09 | qa_features.sh | 182 | manual | - | - | - |
| EF09 | qa_features.sh | 184 | asserting | - | - | - |
| EF09 | qa_features.sh | 186 | asserting | - | - | - |
| EF09-CTL | qa_features.sh | 188 | control | - | - | F10 |
| EF10 | qa_features.sh | 191 | manual | - | - | - |
| EF11 | qa_features.sh | 193 | asserting | - | - | - |
| EF12 | qa_features.sh | 196 | asserting | - | - | - |
| EF13 | qa_features.sh | 198 | asserting | - | - | - |
| EF14 | qa_features.sh | 200 | asserting | - | - | - |
| EF15 | qa_features.sh | 202 | manual | - | - | - |
| EF16 | qa_features.sh | 204 | asserting | - | - | - |
| EF17 | qa_features.sh | 206 | asserting | - | - | - |
| EF18 | qa_features.sh | 208 | asserting | - | - | - |
| EF19 | qa_features.sh | 211 | asserting | - | - | - |
| EF20 | qa_features.sh | 213 | asserting | - | - | - |
| EF24 | qa_features.sh | 102 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 112 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 114 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 109 | asserting | - | - | - |
| EF25 | qa_features.sh | 121 | asserting | - | - | - |
| EF26 | qa_features.sh | 123 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 938 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 65 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 83 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 49 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 96 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 246 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 545 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 798 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 800 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 835 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 249 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 251 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 257 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 261 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 269 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 271 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 281 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 283 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 289 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 890 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 892 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 894 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 896 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 180 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 188 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 194 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 196 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 198 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 202 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 214 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 219 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 225 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 852 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 854 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 856 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 858 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 860 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 833 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2251 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 826 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 828 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 809 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 811 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2221 | asserting | - | - | - |
| F04-FIND | run_f01_f22.sh | 1853 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 915 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 917 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 931 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 933 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 935 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 700 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 702 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 747 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 749 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 761 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 774 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 776 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 778 | asserting | - | TFB (proximity) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 781 | control | - | TFB (proximity) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1848 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1669 | asserting | - | - | - |
| F06-FOCUS | run_f01_f22.sh | 977 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 989 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1008 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1011 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1044 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1046 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1048 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1050 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1052 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1546 | asserting | - | - | - |
| F07-SFTP-SAVE | run_f01_f22.sh | 1558 | asserting | - | - | - |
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
| F09-FIND-FILES | run_f01_f22.sh | 2225 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1619 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1621 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1603 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1605 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1594 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1627 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1788 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1787 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1834 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1836 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1838 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1840 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1843 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1785 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1786 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1845 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1660 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1810 | manual | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1812 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1814 | asserting | - | - | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1816 | control | - | - | F10 |
| F11-BRACKET | run_f01_f22.sh | 1709 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-JSON | run_f01_f22.sh | 1705 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1691 | manual | - | PANEL | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1693 | manual | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1695 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1697 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1575 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-END | run_f01_f22.sh | 1565 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1571 | asserting | - | - | ambiguous (F07, F19) |
| F13-GIT-LIST | run_f01_f22.sh | 1580 | asserting | - | - | F12 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1717 | asserting | - | PRE | F12 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 190 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 186 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 170 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 175 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 196 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1744 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1746 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1776 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1778 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1780 | asserting | - | FB | F14 |
| F14-HOVER | run_f01_f22.sh | 1736 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1738 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1750 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1754 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1757 | asserting | - | RDLG | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1534 | asserting | - | - | ambiguous (F15, F16) |
| F15-SNIPPET | run_f01_f22.sh | 1762 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F15-SNIPPET-B | run_f01_f22.sh | 1765 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F16 | run_f01_f22.sh | 1539 | asserting | - | - | - |
| F17-SETTINGS | run_f01_f22.sh | 940 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 953 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 955 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 963 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 965 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 967 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 969 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1866 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1868 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1885 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1887 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1891 | asserting | - | OFP | F18 |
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
| F19-LOCAL-CRLF | run_f01_f22.sh | 1896 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 1902 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1069 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1071 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1073 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1090 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1092 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1094 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1096 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 334 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 390 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 392 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 943 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 817 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 815 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 129 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 131 | asserting | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 263 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 246 | asserting | - | - | - |
| FOCUSCTL | r06_focus_rows.sh | 146 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 76 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 82 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 83 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 253 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 228 | asserting | - | AFG (proximity) | - |
| FOLD1 | fold_rows.sh | 235 | asserting | - | AFG (proximity) | - |
| FOLD10 | fold_rows.sh | 289 | asserting | - | - | - |
| FOLD11 | fold_rows.sh | 294 | asserting | - | - | - |
| FOLD12-CARET | fold_rows.sh | 329 | asserting | - | - | R15 |
| FOLD12-DOWN | fold_rows.sh | 323 | asserting | - | FIXTAB | R15 |
| FOLD12-FOLD | fold_rows.sh | 318 | asserting | - | FIXTAB | R15 |
| FOLD12-MARKER | fold_rows.sh | 325 | asserting | - | FIXTAB | R15 |
| FOLD12-UNFOLD | fold_rows.sh | 320 | asserting | - | FIXTAB | R15 |
| FOLD13 | fold_rows.sh | 335 | asserting | - | - | - |
| FOLD14 | fold_rows.sh | 341 | asserting | - | - | - |
| FOLD2 | fold_rows.sh | 240 | asserting | - | AFG (proximity) | - |
| FOLD3-REPLACE | fold_rows.sh | 247 | asserting | - | - | R15 |
| FOLD3-TYPE | fold_rows.sh | 245 | asserting | - | - | R15 |
| FOLD4 | fold_rows.sh | 252 | asserting | - | - | - |
| FOLD5 | fold_rows.sh | 259 | asserting | - | - | - |
| FOLD6 | fold_rows.sh | 264 | asserting | - | - | - |
| FOLD7 | fold_rows.sh | 269 | asserting | - | - | - |
| FOLD8 | fold_rows.sh | 275 | asserting | - | - | - |
| FOLD9 | fold_rows.sh | 280 | asserting | - | - | - |
| FR-MC | fold_mc_rows.sh | 260 | manual | - | - | - |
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
| GIT-SCROLL | split_rows.sh | 251 | manual | - | - | - |
| GIT-WRAP | split_rows.sh | 256 | manual | - | - | - |
| GIT-WRAP-CLIP | split_rows.sh | 319 | manual | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 286 | asserting | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 288 | manual | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 303 | asserting | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 305 | manual | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 313 | asserting | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 315 | manual | - | - | - |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 273 | control | - | - | - |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 283 | asserting | - | - | - |
| GT1 | qa_touch.sh | 484 | asserting | - | B6 | - |
| GT2 | qa_touch.sh | 493 | manual | - | CE2 | - |
| GT2 | qa_touch.sh | 495 | manual | - | CE2 (proximity) | - |
| GT2 | qa_touch.sh | 497 | asserting | - | CE2 | - |
| GT3 | qa_touch.sh | 503 | manual | - | CE2 (proximity) | - |
| GT4 | qa_touch.sh | 507 | asserting | - | CE2 (proximity) | - |
| GT5 | pty_rows.sh | 177 | asserting | - | - | - |
| GT5 | pty_rows.sh | 178 | manual | - | - | - |
| GT5 | qa_touch.sh | 518 | asserting | - | C1B | - |
| GT5 | maestro/run_maestro.sh | 178 | asserting | - | - | - |
| GT5b | maestro/run_maestro.sh | 180 | asserting | - | - | - |
| GT5c | qa_touch.sh | 511 | asserting | - | C1B | - |
| GT5d | qa_touch.sh | 512 | asserting | - | C1B | - |
| GT6 | qa_touch.sh | 527 | manual | - | TP6 | - |
| GT6 | qa_touch.sh | 529 | manual | - | TP6 (proximity) | - |
| GT6 | qa_touch.sh | 531 | asserting | - | TP6 | - |
| GT7 | qa_touch.sh | 535 | asserting | - | B7 | - |
| GT8 | qa_touch.sh | 537 | manual | - | B7 | - |
| GT8 | maestro/run_maestro.sh | 184 | manual | - | - | - |
| GUEST0 | qa_touch.sh | 391 | asserting | - | - | - |
| GUEST1 | qa_touch.sh | 399 | asserting | - | - | - |
| HF0 | qa_touch.sh | 541 | asserting | - | B7 | - |
| HF1 | qa_touch.sh | 543 | asserting | - | B7 | - |
| HF2 | qa_touch.sh | 546 | asserting | - | B7 | - |
| HF3 | qa_touch.sh | 548 | asserting | - | B7 | - |
| HF4 | pty_rows.sh | 184 | asserting | - | - | - |
| HF4 | pty_rows.sh | 185 | manual | - | - | - |
| HF4 | qa_touch.sh | 555 | asserting | - | LB | - |
| HF4 | maestro/run_maestro.sh | 179 | asserting | - | - | - |
| HF5 | qa_touch.sh | 557 | manual | - | LB | - |
| HF6 | qa_touch.sh | 559 | asserting | - | LB | - |
| IM-OVERLAY | ime_overlay_rows.sh | 76 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 80 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 81 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 108 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 115 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 118 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 125 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 173 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 175 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 152 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 155 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 192 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 194 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 197 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 238 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 231 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 234 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 217 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 180 | manual | - | - | - |
| KB | diff_frames.sh | 476 | asserting | - | - | - |
| KFLOW-GRANT | land_keyboard_flow.sh | 453 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 389 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 435 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 400 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 420 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 286 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 288 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 290 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 295 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 297 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 225 | manual | - | - | - |
| L1 | landscape_rows.sh | 227 | asserting | - | - | - |
| L2 | landscape_rows.sh | 235 | manual | - | - | - |
| L2 | landscape_rows.sh | 237 | asserting | - | - | - |
| L3 | landscape_rows.sh | 243 | asserting | - | - | - |
| L3b | landscape_rows.sh | 253 | manual | - | - | - |
| L3b | landscape_rows.sh | 255 | manual | - | - | - |
| L3b | landscape_rows.sh | 257 | asserting | - | - | - |
| L4 | landscape_rows.sh | 262 | manual | - | - | - |
| L5 | landscape_rows.sh | 269 | manual | - | - | - |
| L5 | landscape_rows.sh | 271 | asserting | - | - | - |
| L6 | landscape_rows.sh | 281 | asserting | - | - | - |
| L7 | landscape_rows.sh | 287 | asserting | - | - | - |
| L8 | landscape_rows.sh | 311 | manual | - | TR | - |
| L8 | landscape_rows.sh | 315 | asserting | - | LANDLOG | - |
| L9 | landscape_rows.sh | 330 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 332 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 334 | asserting | - | LANDLOG (proximity) | - |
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
| MA01 | maestro/run_maestro.sh | 89 | asserting | - | - | - |
| MA02 | maestro/run_maestro.sh | 97 | asserting | - | - | - |
| MA03 | maestro/run_maestro.sh | 104 | asserting | - | - | - |
| MA04 | maestro/run_maestro.sh | 112 | asserting | - | - | - |
| MA04b | maestro/run_maestro.sh | 113 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 127 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 134 | asserting | - | - | - |
| MA06b | maestro/run_maestro.sh | 135 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 142 | asserting | - | - | - |
| MA08 | maestro/run_maestro.sh | 156 | asserting | - | - | - |
| MA09 | maestro/run_maestro.sh | 162 | asserting | - | - | - |
| MA10 | maestro/run_maestro.sh | 168 | asserting | - | - | - |
| MB1 | qa_touch.sh | 579 | asserting | - | LB (proximity) | - |
| MB2 | qa_touch.sh | 587 | asserting | - | - | - |
| MB3-CLOSE | qa_touch.sh | 601 | asserting | - | - | - |
| MB3-OPEN | qa_touch.sh | 596 | asserting | - | - | - |
| MC-SCROLL | fold_mc_rows.sh | 246 | asserting | - | - | - |
| NAV1 | qa_touch.sh | 611 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 633 | asserting | - | P3 (proximity) | - |
| NAV2 | qa_touch.sh | 635 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 637 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 640 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 650 | asserting | - | NAV2NODES (proximity) | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 281 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 284 | manual | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 287 | asserting | - | - | - |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 265 | asserting | - | - | - |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 268 | asserting | - | - | - |
| PALETTE-STAGE | r11a_hunk_rows.sh | 272 | asserting | - | - | - |
| PALRAIL-CTRL | pal_rail_rows.sh | 160 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 186 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 197 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 224 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 226 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 230 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 233 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 222 | asserting | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 225 | manual | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 228 | asserting | - | - | - |
| PANEL-ENTRY | r11a_hunk_rows.sh | 173 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 189 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 191 | manual | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 193 | asserting | - | - | - |
| PANEL-STAGE | r11a_hunk_rows.sh | 199 | asserting | - | - | - |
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
| PREREQ-SSH | run_f01_f22.sh | 1544 | asserting | - | - | - |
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
| PY0 | python_lsp_rows.sh | 403 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 412 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 426 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 429 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 463 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 466 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 482 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 485 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 496 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 507 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 517 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 526 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 543 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 552 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 561 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 737 | asserting | - | - | - |
| R-ARM | qa_release.sh | 95 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 228 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 230 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 232 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 253 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 255 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 257 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 259 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 267 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 269 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 427 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 432 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 438 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 441 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 460 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 463 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 466 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 469 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 493 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 497 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 499 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 359 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 362 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 365 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 368 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 371 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 374 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 377 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 380 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 384 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 313 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 322 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 325 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 328 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 396 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 403 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 406 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 284 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 286 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 288 | asserting | - | RS (proximity) | - |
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
| R01-SAF-12MB | run_f01_f22.sh | 1520 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1526 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1528 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1500 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1439 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1441 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1443 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2001 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2003 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1957 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1972 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1977 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1958 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1975 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1982 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 1910 | manual | - | OFP (proximity) | R01b |
| R01B-GOTO | run_f01_f22.sh | 1912 | manual | - | OFP (proximity) | R01b |
| R01B-MODE | run_f01_f22.sh | 1917 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2045 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2047 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2049 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1935 | manual | - | - | R01b |
| R01B-SCROLL | run_f01_f22.sh | 1941 | manual | - | - | R01b |
| R01B-TAIL | run_f01_f22.sh | 2013 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2015 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1922 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1924 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1557 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 266 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 274 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 231 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 220 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1582 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1163 | asserting | - | - | ambiguous (F06, R05) |
| R05-COPYMODE | run_f01_f22.sh | 1161 | asserting | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1181 | control | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1183 | manual | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1203 | control | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1205 | manual | - | - | ambiguous (F06, R05) |
| R05-CTRLC | run_f01_f22.sh | 1207 | control | - | - | ambiguous (F06, R05) |
| R05-SECOND | run_f01_f22.sh | 1157 | asserting | - | - | ambiguous (F06, R05) |
| R05-SEL | r05_copy_rows.sh | 112 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 122 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1159 | asserting | - | - | ambiguous (F06, R05) |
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
| R06-FOCUS | r06_focus_rows.sh | 138 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 141 | asserting | - | - | - |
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
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1143 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1145 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1147 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1149 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1151 | asserting | - | - | R06 |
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
| R07-BACKSPACE | run_f01_f22.sh | 1643 | asserting | - | PG | R07 |
| R07-CTRL-D | run_f01_f22.sh | 1653 | control | - | - | R07 |
| R07-CTRL-D-UNDO | run_f01_f22.sh | 1655 | control | - | - | R07 |
| R07-ESC | run_f01_f22.sh | 1650 | asserting | - | PG | R07 |
| R07-MULTI-TYPE | run_f01_f22.sh | 1638 | asserting | - | PG | R07 |
| R07-MULTI-UNDO | run_f01_f22.sh | 1640 | asserting | - | PG | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2239 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2243 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2248 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2261 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2263 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2272 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2274 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2250 | asserting | - | - | R08 |
| R09-REPLACE | run_f01_f22.sh | 2230 | asserting | - | - | R09 |
| R09-UNDO | run_f01_f22.sh | 2232 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 297 | control | - | - | - |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 238 | control | - | - | - |
| R11A-DISCARD | r11a_hunk_rows.sh | 255 | asserting | - | - | - |
| R11A-KEY | r11a_hunk_rows.sh | 150 | asserting | - | - | - |
| R11A-PALETTE | r11a_hunk_rows.sh | 295 | asserting | - | - | - |
| R11A-PANEL | r11a_hunk_rows.sh | 236 | asserting | - | - | - |
| R11A-SSH | r11a_hunk_rows.sh | 155 | asserting | - | - | - |
| R12-COMP | r12_rows.sh | 382 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 355 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 335 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 369 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 405 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 397 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 347 | asserting | - | R_CALL (proximity) | R12 |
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
| R12-OUTLINE | r12_rows.sh | 307 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 323 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 289 | asserting | - | - | - |
| R12PRE | r12_rows.sh | 288 | asserting | - | - | - |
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
| R15a-ARABIC-CARET | r15a_rows.sh | 125 | asserting | - | - | - |
| R15a-ARABIC-WRAP | r15a_rows.sh | 122 | asserting | - | - | - |
| R15a-BACK | r15a_rows.sh | 115 | manual | - | - | - |
| R15a-COLD | r15a_rows.sh | 100 | asserting | - | - | - |
| R15a-PYSTATUS | r15a_rows.sh | 112 | asserting | - | - | - |
| R15a-REOPEN | r15a_rows.sh | 108 | asserting | - | - | - |
| R15a-SPLIT | r15a_rows.sh | 138 | manual | - | - | - |
| R15a-VIEW-FILE | r15a_rows.sh | 94 | asserting | - | - | - |
| R15a-VIEW-TEXT | r15a_rows.sh | 92 | asserting | - | - | - |
| R15a-WARM | r15a_rows.sh | 104 | asserting | - | - | - |
| R15a-WIDTH | r15a_rows.sh | 133 | asserting | - | - | - |
| R16a-COLD-MEDIAN | r16_rows.sh | 110 | asserting | - | - | - |
| R16a-COLD-STATUSBAR | r16_rows.sh | 114 | asserting | - | - | - |
| R16a-QUICKOPEN | r16_rows.sh | 182 | asserting | - | HIT | - |
| R16a-QUICKOPEN-100 | r16_rows.sh | 186 | manual | - | HIT | - |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 183 | control | - | HIT | - |
| R16a-SOAK | r16_rows.sh | 282 | asserting | - | P0 | - |
| R16a-THEME-CYCLE | r16_rows.sh | 253 | manual | - | - | - |
| R16a-THEME-CYCLE | r16_rows.sh | 255 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 262 | manual | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 264 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 266 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 268 | asserting | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 154 | manual | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 156 | asserting | - | - | - |
| R16a-TREE-5000-CTL | r16_rows.sh | 158 | control | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 232 | manual | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 234 | asserting | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 237 | asserting | - | - | - |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 239 | control | - | - | - |
| RD-DIRTY | subfolder_restart_dirty.sh | 204 | asserting | - | SAME_EV | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 164 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 154 | asserting | - | - | R18 |
| RESULT | preview_scale.sh | 67 | asserting | - | - | - |
| RESULT | preview_scale.sh | 219 | asserting | - | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - | - |
| ROWHEIGHT | diff_frames.sh | 312 | asserting | - | - | - |
| RT-MC | split_rows.sh | 210 | asserting | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 220 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 156 | asserting | - | - | - |
| RT6 | qa_features.sh | 159 | asserting | - | - | - |
| SB1 | qa_touch.sh | 771 | asserting | - | AB3R | - |
| SB2 | qa_touch.sh | 775 | asserting | - | SB1H | - |
| SESSION-SAME | term_cwd_identity.sh | 227 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 657 | asserting | - | NAV2NODES (proximity) | - |
| SET2 | qa_touch.sh | 662 | asserting | - | - | - |
| SET3 | qa_touch.sh | 669 | asserting | - | - | - |
| SET3 | qa_touch.sh | 671 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 671 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 673 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 675 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 677 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 679 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 681 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 683 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 689 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 537 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 539 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 544 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 489 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 491 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 399 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 401 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 403 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 405 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 409 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 411 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 730 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 732 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 343 | manual | - | - | - |
| SH-1-ssh | split_rows.sh | 340 | asserting | - | - | - |
| SH-2 | split_rows.sh | 337 | asserting | - | - | - |
| SHIM | split_rows.sh | 330 | asserting | - | - | - |
| SP1 | split_rows.sh | 138 | asserting | - | - | - |
| SP10 | split_rows.sh | 246 | manual | - | - | - |
| SP11 | split_rows.sh | 174 | asserting | - | - | - |
| SP12 | split_rows.sh | 240 | asserting | - | - | - |
| SP12pre | split_rows.sh | 233 | asserting | - | - | - |
| SP13 | split_rows.sh | 170 | asserting | - | - | - |
| SP14 | fold_mc_rows.sh | 139 | asserting | - | - | - |
| SP15 | fold_mc_rows.sh | 143 | asserting | - | - | - |
| SP16 | split_rows.sh | 323 | manual | - | - | - |
| SP2 | split_rows.sh | 142 | asserting | - | - | - |
| SP3 | split_rows.sh | 146 | manual | - | - | - |
| SP4 | split_rows.sh | 148 | manual | - | - | - |
| SP4b | split_rows.sh | 162 | manual | - | - | - |
| SP5 | split_rows.sh | 151 | asserting | - | - | - |
| SP6 | split_rows.sh | 155 | asserting | - | - | - |
| SP8 | split_rows.sh | 166 | asserting | - | - | - |
| SP9 | split_rows.sh | 178 | manual | - | - | - |
| SPISO | split_rows.sh | 159 | asserting | - | - | - |
| SPLIT-FOLD-14 | split_rows.sh | 186 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 190 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 247 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 228 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 250 | asserting | - | - | R18 |
| T03-COLLIDE | tree_rows.sh | 114 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 138 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 154 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 170 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 162 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 105 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 122 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 87 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 92 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 179 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 145 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 131 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 180 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 140 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 175 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 199 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 183 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 154 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 130 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 148 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 115 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 118 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 191 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 163 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 173 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 202 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 408 | asserting | - | - | - |
| TA2 | qa_touch.sh | 412 | asserting | - | - | - |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2325 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2291 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2321 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2321 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 387 | asserting | - | N1D | - |
| TEP-ACCESS | terminal_exec_probe.sh | 232 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 245 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 291 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 221 | asserting | - | - | F06 |
| TERM-CONTINUES | term_newroot_explicit.sh | 378 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 379 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 157 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 159 | control | - | - | - |
| TERM-EXPLICIT | term_newroot_explicit.sh | 346 | asserting | - | - | R18 |
| TERM-FS-READ | term_probe_rows.sh | 141 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 429 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 185 | asserting | - | LSP_N (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 148 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 149 | asserting | - | - | - |
| TERMCHORD-CTRL | term_chords_rows.sh | 64 | control | - | - | - |
| TERMCHORD-E | term_chords_rows.sh | 93 | manual | - | SZ | - |
| TERMCHORD-G | term_chords_rows.sh | 81 | asserting | - | SZ | - |
| TERMCHORD-P | term_chords_rows.sh | 73 | asserting | - | SZ | - |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 87 | asserting | - | SZ | - |
| TERMRESIZE1 | qa_touch.sh | 432 | manual | - | - | - |
| TERMRESIZE1 | qa_touch.sh | 434 | asserting | - | - | - |
| TERMRESIZE1-CTL | qa_touch.sh | 436 | control | - | - | F06 |
| TREE | run_f01_f22.sh | 2292 | manual | - | TREE_ROW | - |
| TREE | run_f01_f22.sh | 2322 | asserting | - | P5 | - |
| TS-COMPLETE | ts_rows.sh | 190 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 192 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 194 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 157 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 128 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 135 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 133 | asserting | - | - | - |
| TS-INSTALL | ts_rows.sh | 119 | asserting | - | - | - |
| TS-RESTART | ts_rows.sh | 205 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 210 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 125 | asserting | - | - | - |
| TSPRE | ts_rows.sh | 111 | asserting | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 155 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 161 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 117 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 109 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 124 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 163 | asserting | - | - | - |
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
| UX1-BINARY | ux1_rows.sh | 151 | manual | - | U2 (proximity) | - |
| UX1-LINK | ux1_rows.sh | 154 | manual | - | U2 (proximity) | - |
| UX1-MENU | ux1_rows.sh | 111 | manual | - | MG | - |
| UX1-MENU-BAR | ux1_rows.sh | 110 | asserting | - | MG | - |
| UX1-SETTINGS | ux1_rows.sh | 115 | manual | - | MG | - |
| UX1-WELCOME | ux1_rows.sh | 130 | asserting | - | T3 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 137 | asserting | - | U2 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 139 | manual | - | U2 | - |
| UX1-WELCOME2 | ux1_rows.sh | 144 | manual | - | U2 (proximity) | - |
| UX2-CHROME | ux2_rows.sh | 191 | asserting | - | - | - |
| UX2-CLIPARROW | ux2_rows.sh | 211 | manual | - | - | - |
| UX2-EXITS | ux2_rows.sh | 138 | asserting | - | - | - |
| UX2-KBSHIFT | ux2_rows.sh | 178 | asserting | - | MOPEN (proximity) | - |
| UX2-MENUSCROLL | ux2_rows.sh | 154 | asserting | - | MOPEN | - |
| UX2-MENUSCROLL | ux2_rows.sh | 156 | manual | - | MOPEN | - |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 152 | asserting | - | MOPEN | - |
| UX2-SETTINGS | ux2_rows.sh | 216 | manual | - | - | - |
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
| WELCOME-TAB | r12_rows.sh | 102 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 129 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 131 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 133 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 780 | asserting | - | SB1H | - |
