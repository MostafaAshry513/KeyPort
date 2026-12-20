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

Counts, computed from the rows below: 501 carry a guard, 258 derived, 243 proximity (49%), and 16 of the proximity rows name the default the row does read. Of the derived rows, 74 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 1550 rows below, 735 name a step, 21 say ambiguous with the rows that name the id and no step, 0 say CONFLICT, and 794 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 975 | asserting | - | - | - |
| AB2 | qa_touch.sh | 978 | asserting | - | - | - |
| AB3 | qa_touch.sh | 982 | asserting | - | - | - |
| AB4 | qa_touch.sh | 986 | asserting | - | AB3R | - |
| AB5 | qa_touch.sh | 989 | asserting | - | AB3R | - |
| ACCEPT-AL | accept_rows.sh | 212 | asserting | - | - | - |
| ACCEPT-CLEAN | accept_rows.sh | 162 | asserting | - | - | - |
| ACCEPT-ESC | accept_rows.sh | 184 | asserting | - | - | - |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 193 | asserting | - | - | - |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 115 | asserting | - | - | - |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 406 | asserting | - | FM1 | - |
| ACCEPT-FILE | accept_rows.sh | 278 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 284 | asserting | - | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 286 | manual | - | - | - |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 304 | manual | - | - | - |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 124 | asserting | - | - | - |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 140 | asserting | - | - | - |
| ACCEPT-FUZZY | accept_rows.sh | 222 | asserting | - | - | - |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 110 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 193 | asserting | - | - | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 227 | manual | - | IMEV_WINTOP (proximity) | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 229 | manual | - | IMEV_WINTOP (proximity) | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 231 | asserting | - | IMEV_WINTOP | - |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 239 | asserting | - | G3 | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 181 | manual | - | - | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 183 | manual | - | - | - |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 185 | asserting | - | - | - |
| ACCEPT-IME-MID | completion_ime_rows.sh | 105 | asserting | - | - | - |
| ACCEPT-MID | accept_rows.sh | 251 | asserting | - | - | - |
| ACCEPT-MID-OTHER | accept_rows.sh | 267 | asserting | - | - | - |
| ACCEPT-NEG | completion_ime_rows.sh | 115 | asserting | - | - | - |
| ACCEPT-PY | accept_rows.sh | 345 | manual | - | AFG (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 361 | manual | - | PYL2 (proximity) | - |
| ACCEPT-PY | accept_rows.sh | 363 | asserting | - | PYL2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 346 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 378 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK | accept_rows.sh | 380 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 134 | manual | - | PF3 (proximity) | - |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 136 | asserting | - | PF3 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 347 | manual | - | AFG (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 391 | manual | - | PYK2 (proximity) | - |
| ACCEPT-PY-Z | accept_rows.sh | 393 | asserting | - | PYK2 (proximity) | - |
| ACCEPT-RESTART | accept_rows.sh | 175 | asserting | - | - | - |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 350 | asserting | - | RP_POS_AFTER | - |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 398 | asserting | - | FM1 | - |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 274 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 276 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 249 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 251 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 262 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 264 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 138 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 162 | asserting | - | - | - |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 182 | asserting | - | - | - |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 281 | asserting | - | FLOORPX | - |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 344 | asserting | - | TALLIDX (proximity) | - |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 346 | manual | - | TALLIDX (proximity) | - |
| ACCEPT-TAB | accept_rows.sh | 239 | asserting | - | - | - |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 121 | asserting | - | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 131 | asserting | - | - | - |
| ACCEPT-Z | accept_rows.sh | 203 | asserting | - | - | - |
| ACCEPT-ZZ | accept_rows.sh | 231 | asserting | - | - | - |
| AF-FIRSTOPEN | r03_tab_rows.sh | 155 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 201 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2490 | manual | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2492 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2494 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2496 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2498 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2500 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 591 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 593 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 609 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 616 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 620 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 739 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 741 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 743 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 752 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2668 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2670 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2672 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2682 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2684 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 59 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2711 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2715 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2725 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2727 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 341 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 362 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 363 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 364 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| APPLET-CORE | term_applets_rows.sh | 76 | asserting | - | - | F06 |
| APPLET-HASH | term_applets_rows.sh | 85 | asserting | - | - | F06 |
| APPLET-TEXT | term_applets_rows.sh | 80 | asserting | - | - | F06 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 161 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 147 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 135 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 170 | manual | - | ARS | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 167 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 171 | manual | - | ARS | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 322 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 324 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 342 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 344 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 346 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 331 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 333 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 236 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 238 | asserting | - | - | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 243 | asserting | - | CC2 | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 252 | asserting | - | CC2 | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 300 | asserting | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 271 | control | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 260 | asserting | - | CC2 | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 182 | asserting | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 290 | asserting | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 331 | asserting | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 212 | control | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 201 | control | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 218 | manual | - | - | - |
| BC0 | breadcrumb_rows.sh | 153 | asserting | - | - | R13 |
| BC1 | breadcrumb_rows.sh | 128 | asserting | - | - | R13 |
| BC2 | breadcrumb_rows.sh | 133 | asserting | - | - | R13 |
| BC3 | breadcrumb_rows.sh | 138 | asserting | - | - | R13 |
| BC4 | breadcrumb_rows.sh | 143 | asserting | - | - | R13 |
| BC5 | breadcrumb_rows.sh | 158 | asserting | - | - | R13 |
| BCPRE | breadcrumb_rows.sh | 123 | asserting | - | - | R13 |
| BIG-CAP | bigfile_rows.sh | 621 | asserting | - | BIG_SIZE | R01a |
| BIG-CAP-GOTO | bigfile_rows.sh | 1033 | asserting | - | KENTER (proximity; the row reads BIG_SIZE) | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 873 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 780 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 797 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 802 | asserting | - | - | R01a |
| BOOT | preview_scale.sh | 201 | asserting | - | - | - |
| BOOT | r12_rows.sh | 115 | asserting | - | - | - |
| BOOT | r12_rows.sh | 143 | asserting | - | BOOT_ROWS (proximity) | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 252 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 285 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 266 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 206 | asserting | - | - | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 220 | manual | - | CH | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 222 | manual | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 239 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 243 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 231 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 235 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 294 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 301 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 307 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 309 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 274 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 476 | asserting | - | ED00 (proximity; the row reads ANRROW) | F08 |
| CLOSE1 | qa_touch.sh | 501 | asserting | - | N1D | - |
| COLD-TYPE-CTL | caret_rows.sh | 1125 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1133 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1127 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1129 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1131 | asserting | - | - | R06 |
| COPYCTL | r05_copy_rows.sh | 141 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 144 | manual | - | COPY_OFF (proximity) | - |
| CT-ALL | close_tabs_rows.sh | 168 | asserting | - | - | F01 |
| CT-ARM | close_tabs_rows.sh | 143 | asserting | - | - | F01 |
| CT-CLOSED | close_tabs_rows.sh | 156 | asserting | - | - | F01 |
| CT-OPEN | close_tabs_rows.sh | 127 | manual | - | - | F01 |
| CT-OPEN | close_tabs_rows.sh | 132 | asserting | - | - | F01 |
| CWD-AFTER | term_cwd_identity.sh | 240 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 196 | asserting | - | - | - |
| D01 | diff_frames.sh | 198 | asserting | - | - | - |
| D02 | diff_frames.sh | 202 | asserting | - | - | - |
| D03 | diff_frames.sh | 204 | asserting | - | - | - |
| D04 | diff_frames.sh | 215 | asserting | - | - | - |
| D05 | diff_frames.sh | 371 | asserting | - | - | - |
| D06 | diff_frames.sh | 376 | asserting | - | - | - |
| D06P | diff_frames.sh | 379 | asserting | - | - | - |
| D08 | diff_frames.sh | 387 | asserting | - | - | - |
| D09 | diff_frames.sh | 389 | asserting | - | - | - |
| D10 | diff_frames.sh | 391 | asserting | - | - | - |
| D11 | diff_frames.sh | 393 | asserting | - | - | - |
| D13 | diff_frames.sh | 395 | asserting | - | - | - |
| D14 | diff_frames.sh | 429 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 431 | asserting | - | DJFULL (proximity) | - |
| DBG-IMEUP | ime_dbg.sh | 111 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 121 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 116 | asserting | - | - | - |
| DBG0 | debug_rows.sh | 145 | manual | - | L1 (proximity) | R14 |
| DBG0 | debug_rows.sh | 199 | asserting | - | - | R14 |
| DBG1 | debug_rows.sh | 146 | manual | - | L1 (proximity) | R14 |
| DBG1 | debug_rows.sh | 377 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 380 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 425 | manual | - | - | R14 |
| DBG1 | debug_rows.sh | 426 | asserting | - | - | R14 |
| DBG1-CONTROL | debug_rows.sh | 147 | manual | - | DBG_EXPECT_RED | R14 |
| DBG1-CONTROL | debug_rows.sh | 378 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1-CONTROL | debug_rows.sh | 381 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG2 | debug_rows.sh | 148 | manual | - | DBG_EXPECT_RED | R14 |
| DBG2 | debug_rows.sh | 428 | manual | - | - | R14 |
| DBG2 | debug_rows.sh | 429 | asserting | - | - | R14 |
| DBG3 | debug_rows.sh | 149 | manual | - | DBG_EXPECT_RED | R14 |
| DBG3 | debug_rows.sh | 383 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 385 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 431 | manual | - | - | R14 |
| DBG3 | debug_rows.sh | 432 | asserting | - | - | R14 |
| DBG3-CONTROL | debug_rows.sh | 386 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 150 | manual | - | DBG_EXPECT_RED | R14 |
| DBG4 | debug_rows.sh | 390 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 393 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 435 | manual | - | - | R14 |
| DBG4 | debug_rows.sh | 438 | asserting | - | - | R14 |
| DBG4-CONTROL | debug_rows.sh | 394 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 151 | manual | - | DBG_EXPECT_RED | R14 |
| DBG5 | debug_rows.sh | 391 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 419 | asserting | - | - | R14 |
| DBG5 | debug_rows.sh | 436 | manual | - | - | R14 |
| DBG5 | debug_rows.sh | 451 | asserting | - | - | R14 |
| DBG5-CONTROL | debug_rows.sh | 420 | asserting | - | - | R14 |
| DBG6 | debug_rows.sh | 152 | manual | - | DBG_EXPECT_RED | R14 |
| DBG6 | debug_rows.sh | 396 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG6 | debug_rows.sh | 398 | asserting | - | DBG_EXPECT_RED (proximity; the row reads N1) | R14 |
| DBG6 | debug_rows.sh | 440 | manual | - | - | R14 |
| DBG6 | debug_rows.sh | 441 | asserting | - | - | R14 |
| DBG6-CONTROL | debug_rows.sh | 399 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 153 | manual | - | DBG_EXPECT_RED | R14 |
| DBG7 | debug_rows.sh | 402 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 404 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 443 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 444 | asserting | - | - | R14 |
| DBG7-CONTROL | debug_rows.sh | 405 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 154 | manual | - | DBG_EXPECT_RED | R14 |
| DBG8 | debug_rows.sh | 408 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 410 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 446 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 447 | asserting | - | - | R14 |
| DBG8-CONTROL | debug_rows.sh | 411 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 155 | manual | - | DBG_EXPECT_RED | R14 |
| DBG9 | debug_rows.sh | 414 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 416 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 449 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 450 | asserting | - | - | R14 |
| DBG9-CONTROL | debug_rows.sh | 417 | asserting | - | - | R14 |
| DEND | diff_frames.sh | 453 | asserting | - | - | - |
| DF-KEY | diff_frames.sh | 137 | asserting | - | - | - |
| DF-SSH | diff_frames.sh | 142 | asserting | - | - | - |
| DFIT | diff_frames.sh | 319 | asserting | - | - | - |
| DFS13A | diff_frames.sh | 365 | asserting | - | - | - |
| DFS13B | diff_frames.sh | 360 | asserting | - | - | - |
| DIMS | diff_frames.sh | 192 | asserting | - | - | - |
| DIRTY1 | qa_touch.sh | 970 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 258 | asserting | - | - | - |
| DJSTEP | diff_frames.sh | 426 | asserting | - | DJFULL | - |
| DLAND | diff_frames.sh | 352 | asserting | - | - | - |
| DMENU | diff_frames.sh | 210 | asserting | - | - | - |
| DOC | preview_scale.sh | 110 | asserting | - | - | - |
| DPAGE | diff_frames.sh | 446 | asserting | - | - | - |
| DSTATE1 | diff_frames.sh | 461 | asserting | - | - | - |
| DSTATE2 | diff_frames.sh | 463 | asserting | - | - | - |
| DSTATE3 | diff_frames.sh | 469 | asserting | - | - | - |
| DSTATE4 | diff_frames.sh | 472 | asserting | - | - | - |
| DTERM | diff_frames.sh | 169 | asserting | - | - | - |
| DTERM | diff_frames.sh | 170 | asserting | - | - | - |
| EF01 | qa_features.sh | 79 | asserting | - | ROW_EXPECT_DEAD | - |
| EF02 | qa_features.sh | 81 | asserting | - | ROW_EXPECT_DEAD | - |
| EF03 | qa_features.sh | 83 | asserting | - | ROW_EXPECT_DEAD | - |
| EF03b | qa_features.sh | 85 | asserting | - | ROW_EXPECT_DEAD | - |
| EF04 | qa_features.sh | 87 | asserting | - | ROW_EXPECT_DEAD | - |
| EF05 | qa_features.sh | 89 | asserting | - | ROW_EXPECT_DEAD | - |
| EF06 | qa_features.sh | 91 | asserting | - | ROW_EXPECT_DEAD | - |
| EF07 | qa_features.sh | 93 | asserting | - | - | - |
| EF08 | qa_features.sh | 95 | manual | - | - | - |
| EF08c | qa_features.sh | 99 | asserting | - | - | - |
| EF08e | qa_features.sh | 103 | asserting | - | - | - |
| EF08s | qa_features.sh | 105 | asserting | - | - | - |
| EF08t | qa_features.sh | 107 | asserting | - | - | - |
| EF08u | qa_features.sh | 97 | asserting | - | - | - |
| EF08x | qa_features.sh | 101 | asserting | - | - | - |
| EF09 | qa_features.sh | 191 | manual | - | - | - |
| EF09 | qa_features.sh | 193 | asserting | - | - | - |
| EF09 | qa_features.sh | 195 | asserting | - | - | - |
| EF09-CTL | qa_features.sh | 197 | control | - | - | F10 |
| EF10 | qa_features.sh | 200 | manual | - | - | - |
| EF11 | qa_features.sh | 202 | asserting | - | - | - |
| EF12 | qa_features.sh | 205 | asserting | - | - | - |
| EF13 | qa_features.sh | 207 | asserting | - | - | - |
| EF14 | qa_features.sh | 209 | asserting | - | - | - |
| EF15 | qa_features.sh | 211 | manual | - | - | - |
| EF16 | qa_features.sh | 213 | asserting | - | - | - |
| EF17 | qa_features.sh | 215 | asserting | - | - | - |
| EF18 | qa_features.sh | 217 | asserting | - | - | - |
| EF19 | qa_features.sh | 220 | asserting | - | - | - |
| EF20 | qa_features.sh | 222 | asserting | - | - | - |
| EF24 | qa_features.sh | 111 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 121 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 123 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 118 | asserting | - | - | - |
| EF25 | qa_features.sh | 130 | asserting | - | - | - |
| EF26 | qa_features.sh | 132 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 954 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 90 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 108 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 73 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 136 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 250 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 558 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 850 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 852 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 887 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 260 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 262 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 268 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 272 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 280 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 282 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 292 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 294 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 300 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 942 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 944 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 946 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 948 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 191 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 199 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 205 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 207 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 209 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 213 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 225 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 230 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 236 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 904 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 906 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 908 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 910 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 912 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 885 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2332 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 878 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 880 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 861 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 863 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2302 | asserting | - | - | - |
| F04-FIND | run_f01_f22.sh | 1908 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 967 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 969 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 983 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 985 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 987 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 724 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 726 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 771 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 773 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 785 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 798 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 800 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 802 | asserting | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 805 | control | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1903 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1707 | asserting | - | PG | - |
| F06-FOCUS | run_f01_f22.sh | 1029 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 1041 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1060 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1063 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1096 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1098 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1100 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1102 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1104 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1604 | asserting | - | - | - |
| F07-SFTP-SAVE | run_f01_f22.sh | 1616 | asserting | - | - | - |
| F08-PALETTE | caret_rows.sh | 503 | manual | - | CR0 | F08 |
| F08-PALETTE | caret_rows.sh | 505 | asserting | - | CR0 | F08 |
| F08-RUN | caret_rows.sh | 607 | manual | - | - | F08 |
| F08-RUN | caret_rows.sh | 609 | asserting | - | - | F08 |
| F08-RUN | caret_rows.sh | 640 | asserting | - | ROWS0 (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 655 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 665 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 667 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 672 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 674 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 676 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN-CTL | caret_rows.sh | 682 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2306 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1677 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1679 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1661 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1663 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1652 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1685 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1841 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1840 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1889 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1891 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1893 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1895 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1898 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1838 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1839 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1900 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1698 | asserting | - | PG | F10 |
| F10-WRAP | run_f01_f22.sh | 1865 | manual | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1867 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1869 | asserting | - | - | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1871 | control | - | - | F10 |
| F11-BRACKET | run_f01_f22.sh | 1747 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-JSON | run_f01_f22.sh | 1743 | asserting | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1729 | manual | - | PANEL | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1731 | manual | - | PRE | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1733 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F11-UNDEFINED | run_f01_f22.sh | 1735 | asserting | - | PRE (proximity) | ambiguous (F07, F09, F11, R04) |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1633 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-END | run_f01_f22.sh | 1623 | asserting | - | - | ambiguous (F07, F19) |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1629 | asserting | - | - | ambiguous (F07, F19) |
| F13-C | f13_grammar_rows.sh | 221 | asserting | - | - | F13 |
| F13-CPP | f13_grammar_rows.sh | 222 | asserting | - | - | F13 |
| F13-DOCKER | f13_grammar_rows.sh | 224 | asserting | - | - | F13 |
| F13-GIT-LIST | run_f01_f22.sh | 1638 | asserting | - | - | - |
| F13-GO | f13_grammar_rows.sh | 216 | asserting | - | - | F13 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1755 | asserting | - | PRE | - |
| F13-RS | f13_grammar_rows.sh | 223 | asserting | - | - | F13 |
| F13-SQL | f13_grammar_rows.sh | 220 | asserting | - | - | F13 |
| F13-TOML | f13_grammar_rows.sh | 219 | asserting | - | - | F13 |
| F13-TS | f13_grammar_rows.sh | 217 | asserting | - | - | F13 |
| F13-YAML | f13_grammar_rows.sh | 218 | asserting | - | - | F13 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 262 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 258 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 238 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 243 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 268 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1782 | manual | - | SAF_NAMED (proximity) | - |
| F14-DEFINITION | run_f01_f22.sh | 1784 | asserting | - | SAF_NAMED (proximity) | - |
| F14-FORMAT | run_f01_f22.sh | 1829 | manual | - | FM (proximity) | - |
| F14-FORMAT | run_f01_f22.sh | 1831 | manual | - | FB | - |
| F14-FORMAT | run_f01_f22.sh | 1833 | asserting | - | FB | - |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 88 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 102 | asserting | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 89 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 114 | asserting | - | - | F14 |
| F14-HOVER | run_f01_f22.sh | 1774 | manual | - | SAF_NAMED (proximity) | - |
| F14-HOVER | run_f01_f22.sh | 1776 | asserting | - | SAF_NAMED (proximity) | - |
| F14-RENAME | run_f01_f22.sh | 1788 | manual | - | SAF_NAMED (proximity) | - |
| F14-RENAME | run_f01_f22.sh | 1792 | manual | - | RDLG | - |
| F14-RENAME | run_f01_f22.sh | 1795 | asserting | - | RDLG | - |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 116 | manual | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 165 | manual | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 179 | manual | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 196 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 117 | manual | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 166 | manual | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 180 | manual | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 217 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 118 | manual | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 167 | manual | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 181 | manual | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 249 | asserting | - | T0 | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 119 | manual | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 168 | manual | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 182 | manual | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 280 | asserting | - | C0 | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1592 | asserting | - | - | ambiguous (F15, F16) |
| F15-SNIPPET | run_f01_f22.sh | 1807 | manual | - | RDLG (proximity) | ambiguous (F15, F16) |
| F15-SNIPPET | run_f01_f22.sh | 1809 | asserting | - | RDLG (proximity) | ambiguous (F15, F16) |
| F15-SNIPPET-B | run_f01_f22.sh | 1815 | manual | - | - | ambiguous (F15, F16) |
| F15-SNIPPET-B | run_f01_f22.sh | 1817 | asserting | - | - | ambiguous (F15, F16) |
| F16 | run_f01_f22.sh | 1597 | asserting | - | - | - |
| F16-PREVIEW-BLOCKS | f16_preview_rows.sh | 92 | asserting | - | - | F16 |
| F16-PREVIEW-CONTROL | f16_preview_rows.sh | 80 | asserting | - | - | F16 |
| F16-PREVIEW-ESC | f16_preview_rows.sh | 97 | asserting | - | - | F16 |
| F16-PREVIEW-HEADING | f16_preview_rows.sh | 86 | asserting | - | - | F16 |
| F17-SETTINGS | run_f01_f22.sh | 992 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1005 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1007 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1015 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1017 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1019 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1021 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1921 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1923 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1940 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1942 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1946 | asserting | - | OFP | F18 |
| F19-CRLF | f19_pair.inc.sh | 161 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 163 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 165 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 167 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 169 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 171 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 173 | asserting | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 136 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 138 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 140 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 142 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 144 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 146 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 148 | asserting | - | - | F19 |
| F19-LOCAL-CRLF | run_f01_f22.sh | 1951 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 1957 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1121 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1123 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1125 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1142 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1144 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1146 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1148 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 301 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 303 | asserting | - | KP | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 305 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 307 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 309 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 317 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 323 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 329 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 367 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 369 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 371 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 373 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 375 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 378 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 382 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 384 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 386 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 995 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 869 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 867 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 137 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 139 | asserting | - | - | - |
| FIXTURE | r11a_newfile_rows.sh | 112 | asserting | - | ROW_EXPECT_DEAD | - |
| FIXTURE | r11a_partial_rows.sh | 102 | asserting | - | ROW_EXPECT_DEAD | - |
| FIXTURE2 | r11a_hunk_rows.sh | 271 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 254 | asserting | - | - | - |
| FO-FILE | folder_open_rows.sh | 282 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 285 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 290 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 273 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 289 | manual | - | - | F03 |
| FO-OPEN-CTL | folder_open_rows.sh | 303 | control | - | - | - |
| FOCUSCTL | r06_focus_rows.sh | 171 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 84 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 90 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 91 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 263 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 247 | asserting | - | AFG (proximity) | - |
| FOLD1 | fold_rows.sh | 254 | asserting | - | AFG (proximity) | R13 |
| FOLD10 | fold_rows.sh | 308 | asserting | - | - | R13 |
| FOLD11 | fold_rows.sh | 313 | asserting | - | - | R13 |
| FOLD12-CARET | fold_rows.sh | 348 | asserting | - | - | R15 |
| FOLD12-DOWN | fold_rows.sh | 342 | asserting | - | FIXTAB | R15 |
| FOLD12-FOLD | fold_rows.sh | 337 | asserting | - | FIXTAB | R15 |
| FOLD12-MARKER | fold_rows.sh | 344 | asserting | - | FIXTAB | R15 |
| FOLD12-UNFOLD | fold_rows.sh | 339 | asserting | - | FIXTAB | R15 |
| FOLD13 | fold_rows.sh | 354 | asserting | - | - | R13 |
| FOLD14 | fold_rows.sh | 360 | asserting | - | - | R13 |
| FOLD2 | fold_rows.sh | 259 | asserting | - | AFG (proximity) | R13 |
| FOLD3-REPLACE | fold_rows.sh | 266 | asserting | - | - | R15 |
| FOLD3-TYPE | fold_rows.sh | 264 | asserting | - | - | R15 |
| FOLD4 | fold_rows.sh | 271 | asserting | - | - | R13 |
| FOLD5 | fold_rows.sh | 278 | asserting | - | - | R13 |
| FOLD6 | fold_rows.sh | 283 | asserting | - | - | R13 |
| FOLD7 | fold_rows.sh | 288 | asserting | - | - | R13 |
| FOLD8 | fold_rows.sh | 294 | asserting | - | - | R13 |
| FOLD9 | fold_rows.sh | 299 | asserting | - | - | R13 |
| FR-MC | fold_mc_rows.sh | 282 | asserting | - | - | - |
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
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 592 | manual | - | FSCAT (proximity) | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 594 | asserting | - | FSCAT (proximity) | - |
| GAP-FS-DENIED | gap_rows.sh | 460 | manual | - | - | - |
| GAP-FS-DENIED | gap_rows.sh | 467 | asserting | - | FSTERM | - |
| GAP-FS-DENIED-PORT | gap_rows.sh | 470 | manual | - | FSTERM | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 513 | asserting | - | - | - |
| GAP-FS-MANIFEST | gap_rows.sh | 432 | asserting | - | WC1 (proximity) | - |
| GAP-FS-PALETTE | gap_rows.sh | 538 | asserting | - | - | - |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 499 | asserting | - | - | - |
| GAP-FS-PORT-F13 | gap_rows.sh | 532 | asserting | - | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 506 | asserting | - | - | - |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 522 | asserting | - | - | - |
| GAP-FS-PROMPT | gap_rows.sh | 448 | asserting | - | - | - |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 452 | asserting | - | - | - |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 446 | manual | - | - | - |
| GAP-FS-READ | gap_rows.sh | 578 | asserting | - | FSCAT | - |
| GAP-FS-READ | gap_rows.sh | 583 | manual | - | FSCAT (proximity) | - |
| GAP-FS-REVOKE | gap_rows.sh | 639 | manual | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 687 | asserting | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 689 | manual | - | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 691 | asserting | - | FSREVH | - |
| GAP-FS-REVOKE | gap_rows.sh | 693 | asserting | - | FSREVZ | - |
| GAP-FS-REVOKE | gap_rows.sh | 697 | manual | - | FSREVZ (proximity) | - |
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
| GIT-SCROLL | split_rows.sh | 258 | manual | - | - | - |
| GIT-WRAP | split_rows.sh | 263 | manual | - | - | - |
| GIT-WRAP-CLIP | split_rows.sh | 326 | manual | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 293 | asserting | - | - | - |
| GIT-WRAP-PERF | split_rows.sh | 295 | manual | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 310 | asserting | - | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 312 | manual | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 320 | asserting | - | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 322 | manual | - | - | - |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 280 | control | - | - | - |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 290 | asserting | - | - | - |
| GITCMD-AMEND | gitcmd_rows.sh | 283 | manual | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 292 | asserting | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 304 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 312 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 321 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 353 | manual | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 360 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-FORCE | gitcmd_rows.sh | 379 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UNMERGED | gitcmd_rows.sh | 369 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UPSTREAM | gitcmd_rows.sh | 388 | asserting | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 260 | manual | - | - | - |
| GITCMD-COMMIT | gitcmd_rows.sh | 268 | asserting | - | - | - |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 488 | asserting | - | - | - |
| GITCMD-FIXTURE | gitcmd_rows.sh | 175 | asserting | - | - | - |
| GITCMD-FIXTURE | gitcmd_rows.sh | 178 | asserting | - | - | - |
| GITCMD-KEY | gitcmd_rows.sh | 194 | asserting | - | - | - |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 216 | manual | - | - | - |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 222 | asserting | - | - | - |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 217 | manual | - | - | - |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 232 | asserting | - | - | - |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 240 | manual | - | - | - |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 245 | asserting | - | - | - |
| GITCMD-SSH | gitcmd_rows.sh | 197 | asserting | - | - | - |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 448 | manual | - | - | - |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 457 | asserting | - | - | - |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 450 | manual | - | - | - |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 471 | asserting | - | MARK | - |
| GITCMD-UNDO-COMMIT | gitcmd_rows.sh | 412 | asserting | - | - | - |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 422 | manual | - | - | - |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 435 | asserting | - | - | - |
| GT1 | qa_touch.sh | 656 | asserting | - | B6 | - |
| GT2 | qa_touch.sh | 665 | manual | - | CE2 | - |
| GT2 | qa_touch.sh | 667 | manual | - | CE2 (proximity) | - |
| GT2 | qa_touch.sh | 669 | asserting | - | CE2 | - |
| GT3 | qa_touch.sh | 687 | asserting | - | CE2 (proximity) | - |
| GT4 | qa_touch.sh | 691 | asserting | - | - | - |
| GT5 | pty_rows.sh | 259 | asserting | - | - | F06 |
| GT5 | pty_rows.sh | 260 | manual | - | - | F06 |
| GT5 | qa_touch.sh | 703 | asserting | - | C1B | F06 |
| GT5 | maestro/run_maestro.sh | 199 | asserting | - | - | F06 |
| GT5b | maestro/run_maestro.sh | 201 | asserting | - | - | - |
| GT5c | qa_touch.sh | 696 | asserting | - | C1B | - |
| GT5d | qa_touch.sh | 697 | asserting | - | C1B | - |
| GT6 | qa_touch.sh | 712 | manual | - | TP6 | F06 |
| GT6 | qa_touch.sh | 714 | manual | - | TP6 (proximity) | F06 |
| GT6 | qa_touch.sh | 716 | asserting | - | TP6 | F06 |
| GT7 | qa_touch.sh | 720 | asserting | - | B7 | F06 |
| GT8 | qa_touch.sh | 722 | manual | - | B7 | F06b |
| GT8 | maestro/run_maestro.sh | 205 | manual | - | - | F06b |
| GUEST0 | qa_touch.sh | 511 | asserting | - | - | - |
| GUEST1 | qa_touch.sh | 519 | asserting | - | - | - |
| HF0 | qa_touch.sh | 726 | asserting | - | B7 | - |
| HF1 | qa_touch.sh | 728 | asserting | - | B7 | - |
| HF2 | qa_touch.sh | 731 | asserting | - | B7 | - |
| HF3 | qa_touch.sh | 733 | asserting | - | B7 | - |
| HF4 | pty_rows.sh | 266 | asserting | - | - | F06 |
| HF4 | pty_rows.sh | 267 | manual | - | - | F06 |
| HF4 | qa_touch.sh | 740 | asserting | - | LB | F06 |
| HF4 | maestro/run_maestro.sh | 200 | asserting | - | - | F06 |
| HF5 | qa_touch.sh | 742 | manual | - | LB | - |
| HF6 | qa_touch.sh | 744 | asserting | - | LB | - |
| IDENTITY | preview_scale.sh | 182 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 77 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 81 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 82 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 109 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 116 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 119 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 126 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 183 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 185 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 162 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 165 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 202 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 204 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 207 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 248 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 241 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 244 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 227 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 190 | manual | - | - | - |
| INDENT-SEL-CONTROL | indent_sel_rows.sh | 50 | asserting | - | - | - |
| INDENT-SEL-NOSEL | indent_sel_rows.sh | 65 | asserting | - | - | - |
| INDENT-SEL-SHIFTTAB | indent_sel_rows.sh | 59 | asserting | - | - | - |
| INDENT-SEL-TAB | indent_sel_rows.sh | 55 | asserting | - | - | - |
| INSTALL | preview_scale.sh | 178 | asserting | - | - | - |
| JOBS-BG | term_jobs_rows.sh | 67 | asserting | - | - | F06 |
| JOBS-BG-RESUME | term_jobs_rows.sh | 78 | asserting | - | - | F06 |
| JOBS-CTRL-Z | term_jobs_rows.sh | 75 | control | - | - | F06 |
| KB | diff_frames.sh | 486 | asserting | - | - | - |
| KFLOW-GRANT | land_keyboard_flow.sh | 670 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 602 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 648 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 613 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 633 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 295 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 297 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 299 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 304 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 306 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 359 | manual | - | - | - |
| L1 | landscape_rows.sh | 361 | asserting | - | - | - |
| L2 | landscape_rows.sh | 369 | manual | - | - | - |
| L2 | landscape_rows.sh | 371 | asserting | - | - | - |
| L3 | landscape_rows.sh | 377 | asserting | - | - | - |
| L3-BAND | landscape_rows.sh | 392 | manual | - | - | R15 |
| L3-BAND | landscape_rows.sh | 394 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 397 | manual | - | - | R15 |
| L3b | landscape_rows.sh | 408 | manual | - | - | - |
| L3b | landscape_rows.sh | 410 | manual | - | - | - |
| L3b | landscape_rows.sh | 412 | asserting | - | - | - |
| L4 | landscape_rows.sh | 417 | manual | - | - | - |
| L5 | landscape_rows.sh | 424 | manual | - | - | R13 |
| L5 | landscape_rows.sh | 426 | asserting | - | - | R13 |
| L6 | landscape_rows.sh | 261 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 266 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 271 | manual | - | LAND_H (proximity) | - |
| L6 | landscape_rows.sh | 289 | asserting | - | - | - |
| L6C | landscape_rows.sh | 536 | manual | - | - | - |
| L6C | landscape_rows.sh | 538 | manual | - | - | - |
| L7 | landscape_rows.sh | 432 | asserting | - | - | - |
| L8 | landscape_rows.sh | 487 | manual | - | WINLEFT (proximity) | - |
| L8 | landscape_rows.sh | 489 | manual | - | TR_EDGE | - |
| L8 | landscape_rows.sh | 491 | manual | - | TR_EDGE (proximity) | - |
| L8 | landscape_rows.sh | 495 | asserting | - | LANDLOG | - |
| L8CTL | landscape_rows.sh | 552 | control | - | - | - |
| L9 | landscape_rows.sh | 510 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 512 | manual | - | LANDLOG (proximity) | - |
| L9 | landscape_rows.sh | 514 | asserting | - | LANDLOG (proximity) | - |
| LINK0 | qa_touch.sh | 877 | asserting | - | - | - |
| LINK0b | qa_touch.sh | 881 | asserting | - | - | - |
| LINK0c | qa_touch.sh | 885 | asserting | - | - | - |
| LINK1 | qa_touch.sh | 945 | asserting | - | - | - |
| LINK10 | qa_touch.sh | 952 | asserting | - | - | - |
| LINK2 | qa_touch.sh | 946 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 947 | asserting | - | - | - |
| LINK4 | qa_touch.sh | 948 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 949 | asserting | - | - | - |
| LINK6 | qa_touch.sh | 950 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 953 | asserting | - | - | - |
| LINK8 | qa_touch.sh | 886 | asserting | - | - | - |
| LINK9 | qa_touch.sh | 892 | asserting | - | - | - |
| LS-SHOWN | term_pane_facts.sh | 238 | asserting | - | - | F06 |
| MA01 | maestro/run_maestro.sh | 107 | asserting | - | - | - |
| MA02 | maestro/run_maestro.sh | 115 | asserting | - | - | F06 |
| MA03 | maestro/run_maestro.sh | 122 | asserting | - | - | F06 |
| MA04 | maestro/run_maestro.sh | 130 | asserting | - | - | F06 |
| MA04b | maestro/run_maestro.sh | 131 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 148 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 155 | asserting | - | - | - |
| MA06b | maestro/run_maestro.sh | 156 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 163 | asserting | - | - | - |
| MA08 | maestro/run_maestro.sh | 177 | asserting | - | - | - |
| MA09 | maestro/run_maestro.sh | 183 | asserting | - | - | - |
| MA10 | maestro/run_maestro.sh | 189 | asserting | - | - | - |
| MB1 | qa_touch.sh | 764 | asserting | - | LB (proximity) | - |
| MB2 | qa_touch.sh | 772 | asserting | - | - | - |
| MB3-CLOSE | qa_touch.sh | 786 | asserting | - | - | - |
| MB3-OPEN | qa_touch.sh | 781 | asserting | - | - | - |
| MC-SCROLL | fold_mc_rows.sh | 256 | asserting | - | - | - |
| MD-IMG-CONTROL | md_image_rows.sh | 176 | asserting | - | - | - |
| MD-IMG-DRAWN | md_image_rows.sh | 180 | asserting | - | - | - |
| MD-IMG-ESC | md_image_rows.sh | 202 | asserting | - | - | - |
| MD-IMG-FIXTURE | md_image_rows.sh | 118 | asserting | - | MD_B | - |
| MD-IMG-MISSING | md_image_rows.sh | 192 | asserting | - | - | - |
| MD-LINK-CONTROL | md_link_rows.sh | 85 | asserting | - | DEV_MD (proximity) | - |
| MD-LINK-FIXTURE | md_link_rows.sh | 67 | asserting | - | DEV_MD | - |
| MD-LINK-OPENS | md_link_rows.sh | 93 | asserting | - | - | - |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 100 | asserting | - | - | - |
| MD-TASK-BOX | md_task_rows.sh | 89 | asserting | - | DEV_MD (proximity) | - |
| MD-TASK-FIXTURE | md_task_rows.sh | 67 | asserting | - | DEV_MD | - |
| MD-TASK-NEST | md_task_rows.sh | 96 | asserting | - | - | - |
| MD-TASK-NEST | md_task_rows.sh | 99 | asserting | - | - | - |
| NAV1 | qa_touch.sh | 796 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 826 | asserting | - | - | - |
| NAV2 | qa_touch.sh | 828 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 830 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 833 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 843 | asserting | - | NAV2NODES (proximity) | - |
| OPEN | preview_scale.sh | 206 | asserting | - | - | - |
| OPEN | preview_scale.sh | 208 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 289 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 292 | manual | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 295 | asserting | - | - | - |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 273 | asserting | - | - | - |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 276 | asserting | - | - | - |
| PALETTE-STAGE | r11a_hunk_rows.sh | 280 | asserting | - | - | - |
| PALRAIL-CTRL | pal_rail_rows.sh | 166 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 196 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 207 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 237 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 239 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 243 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 246 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 230 | asserting | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 233 | manual | - | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 236 | asserting | - | - | - |
| PANEL-ENTRY | r11a_hunk_rows.sh | 181 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 197 | asserting | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 199 | manual | - | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 201 | asserting | - | - | - |
| PANEL-STAGE | r11a_hunk_rows.sh | 207 | asserting | - | - | - |
| PERSIST-KILL-KIND | persist_rows.sh | 279 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 284 | manual | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 316 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 348 | asserting | - | - | F20 |
| PICKER-CANCEL-RELEASE | picker_guard_rows.sh | 86 | asserting | - | - | F03 |
| PICKER-FILE-CANCEL-RELEASE | picker_guard_rows.sh | 101 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 69 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 72 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 75 | asserting | - | - | F03 |
| PICKER-RESTORE-STRANDED | picker_guard_rows.sh | 139 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 101 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 118 | manual | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 120 | asserting | - | - | - |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 124 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 92 | manual | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 97 | asserting | - | - | - |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 99 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 100 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 107 | manual | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 114 | asserting | - | - | - |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 123 | manual | - | - | - |
| PREFLIGHT | preview_scale.sh | 63 | asserting | - | - | - |
| PREFLIGHT | preview_scale.sh | 65 | asserting | - | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1602 | asserting | - | - | - |
| PTY0 | pty_rows.sh | 195 | asserting | - | - | - |
| PTY0a | pty_rows.sh | 216 | manual | - | HN | - |
| PTY0a-hw | pty_rows.sh | 219 | manual | - | HN | - |
| PTY0b | pty_rows.sh | 236 | asserting | - | - | - |
| PTY0b | pty_rows.sh | 238 | manual | - | - | - |
| PTY0f | pty_rows.sh | 212 | asserting | - | HN | - |
| PTY1 | pty_rows.sh | 244 | asserting | - | - | - |
| PTY1 | pty_rows.sh | 245 | manual | - | - | - |
| PTY10 | pty_rows.sh | 330 | manual | - | - | - |
| PTY11-CLOSE | pty_rows.sh | 337 | asserting | - | - | - |
| PTY11-REOPEN | pty_rows.sh | 340 | asserting | - | - | - |
| PTY12-EXPLORER | pty_rows.sh | 437 | manual | - | - | - |
| PTY12-GIT | pty_rows.sh | 389 | asserting | - | - | - |
| PTY12-GIT | pty_rows.sh | 391 | manual | - | - | - |
| PTY12-GIT | pty_rows.sh | 393 | manual | - | - | - |
| PTY12-GIT | pty_rows.sh | 395 | asserting | - | - | - |
| PTY12-GIT | pty_rows.sh | 420 | manual | - | - | - |
| PTY12-KEEP | pty_rows.sh | 441 | manual | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 373 | asserting | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 375 | manual | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 377 | manual | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 379 | asserting | - | - | - |
| PTY12-PALETTE | pty_rows.sh | 419 | manual | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 407 | asserting | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 409 | manual | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 411 | manual | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 413 | asserting | - | - | - |
| PTY12-SETTINGS | pty_rows.sh | 421 | manual | - | - | - |
| PTY2 | pty_rows.sh | 252 | asserting | - | - | - |
| PTY2 | pty_rows.sh | 253 | manual | - | - | - |
| PTY5 | pty_rows.sh | 273 | asserting | - | - | - |
| PTY5 | pty_rows.sh | 274 | manual | - | - | - |
| PTY6 | pty_rows.sh | 286 | manual | - | - | - |
| PTY6 | pty_rows.sh | 289 | asserting | - | - | - |
| PTY6 | pty_rows.sh | 290 | manual | - | - | - |
| PTY6 | pty_rows.sh | 292 | manual | - | - | - |
| PTY6 | pty_rows.sh | 294 | manual | - | - | - |
| PTY8 | pty_rows.sh | 317 | manual | - | - | - |
| PTY8 | pty_rows.sh | 319 | asserting | - | - | - |
| PTY8 | pty_rows.sh | 321 | manual | - | - | - |
| PTY8 | pty_rows.sh | 323 | manual | - | - | - |
| PTY9 | pty_rows.sh | 329 | asserting | - | - | - |
| PWD-SHOWN | term_pane_facts.sh | 226 | asserting | - | - | F06 |
| PY0 | python_lsp_rows.sh | 461 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 470 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 487 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 490 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 493 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 531 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 534 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 538 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 558 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 561 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 564 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 575 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 586 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 598 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 601 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 612 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 629 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 638 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 648 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 961 | asserting | - | - | - |
| R-ARM | qa_release.sh | 95 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 255 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 257 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 259 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 280 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 282 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 284 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 286 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 294 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 296 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 454 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 459 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 465 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 468 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 487 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 490 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 493 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 496 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 520 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 524 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 526 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 386 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 389 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 392 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 395 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 398 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 401 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 404 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 407 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 411 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 340 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 349 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 352 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 355 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 423 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 430 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 433 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 311 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 313 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 315 | asserting | - | RS (proximity) | - |
| R-FRESH | qa_release.sh | 45 | asserting | - | FRESH_OK | - |
| R-FRESH | qa_release.sh | 50 | asserting | - | FRESH_OK (proximity) | - |
| R-REL1 | qa_release.sh | 79 | asserting | - | - | - |
| R-REL1 | qa_release.sh | 83 | asserting | - | - | - |
| R-REL2 | qa_release.sh | 80 | asserting | - | - | - |
| R-REL3 | qa_release.sh | 81 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG1 | qa_release.sh | 72 | asserting | - | - | - |
| R-UPG1 | qa_release.sh | 74 | asserting | - | - | - |
| R-UPG2 | qa_release.sh | 69 | asserting | - | FRESH_OK (proximity) | - |
| R-UPG3 | qa_release.sh | 70 | asserting | - | - | - |
| R01-SAF-12MB | run_f01_f22.sh | 1578 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1584 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1586 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1556 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1491 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1493 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1495 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2082 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2084 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2038 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2053 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2058 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2039 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2056 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2063 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 1977 | manual | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 1979 | asserting | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 1981 | manual | - | - | R01b |
| R01B-MODE | run_f01_f22.sh | 1986 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2126 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2128 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2130 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2014 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2016 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2018 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2020 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2094 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2096 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1991 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 1993 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1615 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 274 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 282 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 239 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 228 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1640 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1215 | asserting | - | - | R05 |
| R05-COPYMODE | run_f01_f22.sh | 1213 | asserting | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1233 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1235 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1255 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1257 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1259 | control | - | - | R05 |
| R05-SECOND | run_f01_f22.sh | 1209 | asserting | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 122 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 132 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1211 | asserting | - | - | R05 |
| R06-CARET | caret_rows.sh | 1166 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1169 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1172 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1199 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 929 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 952 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 954 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 956 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 959 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 983 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 985 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 987 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 898 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 905 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 907 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 909 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 163 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 166 | asserting | - | - | - |
| R06-RESET-CTL | caret_rows.sh | 870 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-ROTATE | caret_rows.sh | 1012 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1014 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1016 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1018 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1020 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 1022 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 853 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 855 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 857 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 859 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 861 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 863 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 865 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 867 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 869 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1195 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1197 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1199 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1201 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1203 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1052 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1067 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1069 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1071 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1077 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1030 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1032 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1034 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1036 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1222 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1167 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1170 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1173 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1194 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1212 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1214 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1216 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1218 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1220 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1202 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1204 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1206 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1208 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 871 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-UNDO | caret_rows.sh | 970 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 972 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 974 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 976 | control | - | - | R06 |
| R07-BACKSPACE | r07_rows.sh | 89 | asserting | - | - | R07 |
| R07-CTRL-D | r07_rows.sh | 99 | control | - | - | R07 |
| R07-CTRL-D-UNDO | r07_rows.sh | 101 | control | - | - | R07 |
| R07-ESC | r07_rows.sh | 96 | asserting | - | - | R07 |
| R07-MULTI-TYPE | r07_rows.sh | 84 | asserting | - | - | R07 |
| R07-MULTI-UNDO | r07_rows.sh | 86 | asserting | - | - | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2320 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2324 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2329 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2342 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2344 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2353 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2355 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2331 | asserting | - | - | R08 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 115 | manual | - | - | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 182 | asserting | - | A0 | R09 |
| R09-CASE | replace_bytes_rows.sh | 118 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 223 | asserting | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 117 | manual | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 205 | asserting | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 116 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 192 | asserting | - | A0 | R09 |
| R09-REPLACE | run_f01_f22.sh | 2311 | asserting | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 121 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 314 | asserting | - | B0 | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 122 | manual | - | - | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 170 | asserting | - | A0 | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 119 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 149 | asserting | - | C0 | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 120 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 158 | asserting | - | C2 | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 123 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 289 | asserting | - | K0 | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 124 | manual | - | - | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 290 | asserting | - | K0 | R09 |
| R09-UNDO | run_f01_f22.sh | 2313 | asserting | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 125 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 245 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 254 | asserting | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 126 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 246 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 263 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 305 | control | - | - | - |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 246 | control | - | - | - |
| R11A-DISCARD | r11a_hunk_rows.sh | 263 | asserting | - | - | - |
| R11A-KEY | r11a_hunk_rows.sh | 158 | asserting | - | - | - |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 205 | control | - | - | - |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 186 | asserting | - | - | - |
| R11A-NEW-KEY | r11a_newfile_rows.sh | 123 | asserting | - | - | - |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 166 | asserting | - | - | - |
| R11A-NEW-SSH | r11a_newfile_rows.sh | 126 | asserting | - | - | - |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 153 | asserting | - | - | - |
| R11A-PALETTE | r11a_hunk_rows.sh | 303 | asserting | - | - | - |
| R11A-PANEL | r11a_hunk_rows.sh | 244 | asserting | - | - | - |
| R11A-PART-CTL | r11a_partial_rows.sh | 188 | control | - | - | - |
| R11A-PART-KEY | r11a_partial_rows.sh | 113 | asserting | - | - | - |
| R11A-PART-MODE | r11a_partial_rows.sh | 156 | asserting | - | - | - |
| R11A-PART-NEW | r11a_partial_rows.sh | 171 | asserting | - | - | - |
| R11A-PART-SSH | r11a_partial_rows.sh | 116 | asserting | - | - | - |
| R11A-PART-STAGE | r11a_partial_rows.sh | 141 | asserting | - | - | - |
| R11A-SSH | r11a_hunk_rows.sh | 163 | asserting | - | - | - |
| R12-COMP | r12_rows.sh | 390 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 363 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 343 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 377 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 413 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 405 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 355 | asserting | - | R_CALL (proximity) | R12 |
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
| R12-OUTLINE | r12_rows.sh | 315 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 331 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 297 | asserting | - | - | - |
| R12PRE | r12_rows.sh | 296 | asserting | - | - | - |
| R15-FIXTURE | tablet_rows.sh | 118 | asserting | - | - | - |
| R15-LAYOUT-LINE | tablet_rows.sh | 140 | asserting | - | ANY | - |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 211 | asserting | - | OFF | - |
| R15MENU-411-VIS | tablet_rows.sh | 212 | manual | - | OFF | - |
| R15MENU-LAND-ROW | tablet_rows.sh | 194 | asserting | - | CW | - |
| R15MENU-LAND-VIS | tablet_rows.sh | 195 | manual | - | CW | - |
| R15SHORT-ALIVE | tablet_rows.sh | 166 | asserting | - | - | - |
| R15SHORT-LAYOUT | tablet_rows.sh | 167 | manual | - | - | - |
| R15SHORT-LINE | tablet_rows.sh | 164 | asserting | - | ANY | - |
| R15SHORT-SPLIT | tablet_rows.sh | 165 | asserting | - | - | - |
| R15TAB-ALIVE | tablet_rows.sh | 143 | asserting | - | ANY | - |
| R15TAB-DOCK | tablet_rows.sh | 141 | asserting | - | ANY | - |
| R15TAB-LAYOUT | tablet_rows.sh | 144 | manual | - | ANY | - |
| R15TAB-RESTORE | tablet_rows.sh | 202 | asserting | - | CW | - |
| R15TAB-SPLIT | tablet_rows.sh | 142 | asserting | - | ANY | - |
| R15a-ARABIC-CARET | r15a_rows.sh | 134 | asserting | - | - | - |
| R15a-ARABIC-WRAP | r15a_rows.sh | 131 | asserting | - | - | - |
| R15a-BACK | r15a_rows.sh | 124 | manual | - | - | - |
| R15a-COLD | r15a_rows.sh | 109 | asserting | - | - | - |
| R15a-PYSTATUS | r15a_rows.sh | 121 | asserting | - | - | - |
| R15a-REOPEN | r15a_rows.sh | 117 | asserting | - | - | - |
| R15a-SPLIT | r15a_rows.sh | 154 | asserting | - | - | - |
| R15a-VIEW-FILE | r15a_rows.sh | 103 | asserting | - | - | - |
| R15a-VIEW-TEXT | r15a_rows.sh | 101 | asserting | - | - | - |
| R15a-WARM | r15a_rows.sh | 113 | asserting | - | - | - |
| R15a-WIDTH | r15a_rows.sh | 142 | asserting | - | - | - |
| R16a-COLD-MEDIAN | r16_rows.sh | 119 | asserting | - | - | - |
| R16a-COLD-STATUSBAR | r16_rows.sh | 123 | asserting | - | - | - |
| R16a-QUICKOPEN | r16_rows.sh | 191 | asserting | - | HIT | - |
| R16a-QUICKOPEN-100 | r16_rows.sh | 195 | manual | - | HIT | - |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 192 | control | - | HIT | - |
| R16a-SOAK | r16_rows.sh | 291 | asserting | - | P0 | - |
| R16a-THEME-CYCLE | r16_rows.sh | 262 | manual | - | - | - |
| R16a-THEME-CYCLE | r16_rows.sh | 264 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 271 | manual | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 273 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 275 | asserting | - | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 277 | asserting | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 163 | manual | - | - | - |
| R16a-TREE-5000 | r16_rows.sh | 165 | asserting | - | - | - |
| R16a-TREE-5000-CTL | r16_rows.sh | 167 | control | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 241 | manual | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 243 | asserting | - | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 246 | asserting | - | - | - |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 248 | control | - | - | - |
| RCLOSE-ARM | reopen_rows.sh | 145 | manual | - | - | F01 |
| RCLOSE-ARM | reopen_rows.sh | 165 | asserting | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 208 | manual | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 218 | asserting | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 180 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 183 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 198 | asserting | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 229 | manual | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 237 | asserting | - | - | F01 |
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
| REMOTE-OPEN | remote_open_probe.sh | 267 | asserting | - | - | F06 |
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
| REVERT-ARM | revert_rows.sh | 205 | asserting | - | - | F01 |
| REVERT-DONE | revert_rows.sh | 186 | asserting | - | - | F01 |
| REVERT-OPEN | revert_rows.sh | 157 | manual | - | - | F01 |
| REVERT-OPEN | revert_rows.sh | 168 | asserting | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 220 | manual | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 226 | asserting | - | - | F01 |
| ROWHEIGHT | diff_frames.sh | 318 | asserting | - | - | - |
| RT-MC | split_rows.sh | 217 | asserting | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 227 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 165 | asserting | - | - | - |
| RT6 | qa_features.sh | 168 | asserting | - | - | - |
| SA2-NOOP | save_all_rows.sh | 179 | asserting | - | NAMED (proximity) | - |
| SA2-OPEN | save_all_rows.sh | 131 | manual | - | - | - |
| SA2-OPEN | save_all_rows.sh | 136 | manual | - | - | - |
| SA2-OPEN | save_all_rows.sh | 142 | asserting | - | - | - |
| SA2-SAVES-ALL | save_all_rows.sh | 155 | asserting | - | - | - |
| SA2-SKIPS-UNTITLED | save_all_rows.sh | 169 | asserting | - | - | - |
| SB1 | qa_touch.sh | 995 | asserting | - | AB3R | - |
| SB2 | qa_touch.sh | 999 | asserting | - | SB1H | - |
| SESSION-SAME | term_cwd_identity.sh | 231 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 850 | asserting | - | NAV2NODES (proximity) | - |
| SET2 | qa_touch.sh | 855 | asserting | - | - | - |
| SET3 | qa_touch.sh | 862 | asserting | - | - | - |
| SET3 | qa_touch.sh | 864 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 680 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 682 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 684 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 686 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 688 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 690 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 692 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 698 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 546 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 548 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 553 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 498 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 500 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 408 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 410 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 412 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 414 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 418 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 420 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 739 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 741 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 350 | manual | - | - | - |
| SH-1-ssh | split_rows.sh | 347 | asserting | - | - | - |
| SH-2 | split_rows.sh | 344 | asserting | - | - | - |
| SHIM | split_rows.sh | 337 | asserting | - | - | - |
| SP1 | split_rows.sh | 145 | asserting | - | - | - |
| SP10 | split_rows.sh | 253 | manual | - | - | - |
| SP11 | split_rows.sh | 181 | asserting | - | - | - |
| SP12 | split_rows.sh | 247 | asserting | - | - | - |
| SP12pre | split_rows.sh | 240 | asserting | - | - | - |
| SP13 | split_rows.sh | 177 | asserting | - | - | - |
| SP14 | fold_mc_rows.sh | 149 | asserting | - | - | - |
| SP15 | fold_mc_rows.sh | 153 | asserting | - | - | - |
| SP16 | split_rows.sh | 330 | manual | - | - | - |
| SP2 | split_rows.sh | 149 | asserting | - | - | - |
| SP3 | split_rows.sh | 153 | manual | - | - | - |
| SP4 | split_rows.sh | 155 | manual | - | - | - |
| SP4b | split_rows.sh | 169 | manual | - | - | - |
| SP5 | split_rows.sh | 158 | asserting | - | - | - |
| SP6 | split_rows.sh | 162 | asserting | - | - | - |
| SP8 | split_rows.sh | 173 | asserting | - | - | - |
| SP9 | split_rows.sh | 185 | manual | - | - | - |
| SPISO | split_rows.sh | 166 | asserting | - | - | - |
| SPLIT-FOLD-14 | split_rows.sh | 193 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 197 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 249 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 232 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 254 | asserting | - | - | R18 |
| T03-COLLIDE | tree_rows.sh | 129 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 156 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 172 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 188 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 180 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 120 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 137 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 102 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 107 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 197 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 163 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 146 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 198 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 155 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 190 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 214 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 198 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 169 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 145 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 163 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 130 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 133 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 206 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 178 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 188 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 217 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 528 | asserting | - | - | - |
| TA2 | qa_touch.sh | 532 | asserting | - | - | - |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2406 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2372 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2402 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2402 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 507 | asserting | - | N1D | - |
| TEP-ACCESS | terminal_exec_probe.sh | 236 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 249 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 295 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 225 | asserting | - | - | F06 |
| TERM-CONTINUES | term_newroot_explicit.sh | 439 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 440 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 165 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 167 | control | - | - | - |
| TERM-DEATH-CTL | pty_rows.sh | 643 | control | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 614 | manual | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 617 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 558 | manual | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 560 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 571 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 550 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 552 | asserting | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 576 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 583 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 586 | asserting | - | DMARK | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 595 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 604 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 606 | asserting | - | DMARK (proximity) | F06 |
| TERM-EXPLICIT | term_newroot_explicit.sh | 407 | asserting | - | KEY_MARK (proximity) | R18 |
| TERM-FS-READ | term_probe_rows.sh | 149 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 490 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 187 | asserting | - | LSP_N (proximity) | F06 |
| TERM-RUN-LOCAL | term_run_local_rows.sh | 69 | asserting | - | - | R10 |
| TERM-SHELL-TOY | pty_rows.sh | 661 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 679 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 703 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 705 | asserting | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 662 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 680 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 714 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 728 | control | - | CTLMARK (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 156 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 157 | asserting | - | - | - |
| TERM-ZOOM | term_zoom_rows.sh | 72 | asserting | - | - | F06 |
| TERMCHORD-CTRL | term_chords_rows.sh | 74 | control | - | - | F06 |
| TERMCHORD-E | term_chords_rows.sh | 103 | manual | - | SZ | F06 |
| TERMCHORD-G | term_chords_rows.sh | 91 | asserting | - | SZ | F06 |
| TERMCHORD-P | term_chords_rows.sh | 83 | asserting | - | SZ | F06 |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 97 | asserting | - | SZ | F06 |
| TERMRESIZE1 | qa_touch.sh | 552 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 554 | asserting | - | - | F06 |
| TERMRESIZE1-CTL | qa_touch.sh | 556 | control | - | - | F06 |
| TERMSCROLL-DOWN | term_scroll_rows.sh | 89 | asserting | - | - | F06 |
| TERMSCROLL-UP | term_scroll_rows.sh | 94 | asserting | - | - | F06 |
| TREE | run_f01_f22.sh | 2373 | manual | - | TREE_ROW | - |
| TREE | run_f01_f22.sh | 2403 | asserting | - | P5 | - |
| TS-COMPLETE | ts_rows.sh | 199 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 201 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 203 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 166 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 137 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 144 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 142 | asserting | - | - | - |
| TS-INSTALL | ts_rows.sh | 128 | asserting | - | - | - |
| TS-RESTART | ts_rows.sh | 214 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 219 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 134 | asserting | - | - | - |
| TSPRE | ts_rows.sh | 120 | asserting | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 162 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 168 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 124 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 116 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 131 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 170 | asserting | - | - | - |
| TSW-AFTER | terminal_switch_control.sh | 164 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 135 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 151 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 561 | asserting | - | - | F06 |
| TT1 | qa_touch.sh | 564 | asserting | - | B1 | F06 |
| TT1b | qa_touch.sh | 576 | manual | - | B1 (proximity) | - |
| TT1b | qa_touch.sh | 578 | asserting | - | B1 (proximity) | - |
| TT2 | qa_touch.sh | 594 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 595 | asserting | - | B2 | F06 |
| TT3 | qa_touch.sh | 598 | asserting | - | B2 | F06 |
| TT4 | qa_touch.sh | 615 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 617 | asserting | - | T4W | F06 |
| TT5 | qa_touch.sh | 640 | manual | - | T4W (proximity) | F06 |
| TT5 | qa_touch.sh | 642 | asserting | - | T4W (proximity) | F06 |
| TT6 | qa_touch.sh | 647 | asserting | - | B6 | F06 |
| TV0 | qa_touch.sh | 417 | asserting | - | - | - |
| TV1 | qa_touch.sh | 422 | asserting | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 423 | asserting | - | LAUNCHED | - |
| TV1 | qa_touch.sh | 424 | asserting | - | TAP_SENT | - |
| TV1d | qa_touch.sh | 478 | asserting | - | TAP_SENT (proximity) | - |
| TV2 | qa_touch.sh | 445 | asserting | - | CHOOSER_STUCK | - |
| TV2 | qa_touch.sh | 446 | asserting | - | LAUNCHED | - |
| TV2 | qa_touch.sh | 447 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 452 | asserting | - | TAP_SENT | - |
| TV3 | qa_touch.sh | 453 | asserting | - | LAUNCHED | - |
| TV3 | qa_touch.sh | 454 | asserting | - | TAP_SENT | - |
| TV3d | qa_touch.sh | 488 | asserting | - | N1D | - |
| TV4 | qa_touch.sh | 470 | manual | - | TAP_SENT (proximity) | - |
| TV4 | qa_touch.sh | 471 | manual | - | TAP_SENT (proximity) | - |
| TV5 | qa_touch.sh | 437 | asserting | - | LAUNCHED | - |
| TV5 | qa_touch.sh | 438 | asserting | - | CHOOSER_STUCK | - |
| TV5 | qa_touch.sh | 439 | asserting | - | CHOOSER_STUCK | - |
| TV5d | qa_touch.sh | 484 | manual | - | N1D | - |
| TV5d | qa_touch.sh | 485 | asserting | - | N1D | - |
| TXT-OPEN | term_text_rows.sh | 240 | asserting | - | - | F06 |
| TXT-OPEN | term_text_rows.sh | 241 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 261 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 262 | manual | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 263 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 109 | asserting | - | - | F06 |
| TXT0 | term_text_rows.sh | 272 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 123 | asserting | - | - | F06 |
| TXT1 | term_text_rows.sh | 280 | asserting | - | - | F06 |
| TXT2 | term_text_rows.sh | 287 | asserting | - | - | F06 |
| TXT3 | term_text_rows.sh | 300 | asserting | - | - | F06 |
| TXT3 | term_text_selftest.sh | 106 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 364 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 370 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 101 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 121 | asserting | - | - | F06 |
| TXT5 | term_text_rows.sh | 313 | manual | - | - | F06 |
| TXT5 | term_text_rows.sh | 314 | asserting | - | - | F06 |
| UX1-BINARY | ux1_rows.sh | 189 | manual | - | U2 (proximity) | - |
| UX1-LINK | ux1_rows.sh | 192 | manual | - | U2 (proximity) | - |
| UX1-MENU | ux1_rows.sh | 146 | asserting | - | UX1_N | - |
| UX1-MENU | ux1_rows.sh | 148 | manual | - | UX1_N (proximity) | - |
| UX1-MENU-BAR | ux1_rows.sh | 119 | asserting | - | MG | - |
| UX1-SETTINGS | ux1_rows.sh | 153 | manual | - | UX1_N (proximity) | - |
| UX1-WELCOME | ux1_rows.sh | 168 | asserting | - | T3 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 175 | asserting | - | U2 | - |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 177 | manual | - | U2 | - |
| UX1-WELCOME2 | ux1_rows.sh | 182 | manual | - | U2 (proximity) | - |
| UX2-CHROME | ux2_rows.sh | 198 | asserting | - | - | - |
| UX2-CLIPARROW | ux2_rows.sh | 250 | manual | - | - | - |
| UX2-EXITS | ux2_rows.sh | 145 | asserting | - | - | - |
| UX2-KBSHIFT | ux2_rows.sh | 185 | asserting | - | MOPEN (proximity) | - |
| UX2-MENUSCROLL | ux2_rows.sh | 161 | asserting | - | MOPEN | - |
| UX2-MENUSCROLL | ux2_rows.sh | 163 | manual | - | MOPEN | - |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 159 | asserting | - | MOPEN | - |
| UX2-SETTINGS | ux2_rows.sh | 255 | manual | - | - | - |
| W01 | gate_walk.sh | 148 | asserting | - | - | - |
| W01-NODES | gate_walk.sh | 150 | asserting | - | - | R20 |
| W02 | gate_walk.sh | 151 | asserting | - | - | - |
| W02-NODES | gate_walk.sh | 153 | asserting | - | - | R20 |
| W03 | gate_walk.sh | 154 | asserting | - | - | - |
| W03-NODES | gate_walk.sh | 156 | asserting | - | - | R20 |
| W04 | gate_walk.sh | 157 | asserting | - | - | - |
| W04-NODES | gate_walk.sh | 159 | asserting | - | - | R20 |
| W05 | gate_walk.sh | 169 | asserting | - | - | - |
| W05-NODES | gate_walk.sh | 171 | asserting | - | - | R20 |
| W06 | gate_walk.sh | 172 | asserting | - | - | - |
| W06-NODES | gate_walk.sh | 175 | asserting | - | - | R20 |
| W07 | gate_walk.sh | 176 | asserting | - | - | - |
| W07-NODES | gate_walk.sh | 178 | asserting | - | - | R20 |
| W08 | gate_walk.sh | 180 | asserting | - | - | - |
| W08-SETTINGS-CLOSED | gate_walk.sh | 184 | asserting | - | - | - |
| W08-THEME-PIXELS | gate_walk.sh | 182 | asserting | - | - | - |
| W10 | gate_walk.sh | 193 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 195 | asserting | - | - | - |
| W10-BANNER-IME | gate_walk.sh | 213 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 203 | manual | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 206 | asserting | - | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 214 | manual | - | - | - |
| W11 | gate_walk.sh | 219 | asserting | - | - | - |
| W11-NODES | gate_walk.sh | 221 | asserting | - | - | R20 |
| W11-TERMINAL-CLOSED | gate_walk.sh | 217 | asserting | - | - | - |
| W12 | gate_walk.sh | 228 | asserting | - | - | - |
| W12-ARABIC-SAVED | gate_walk.sh | 237 | asserting | - | ARN | - |
| W12-EDITOR-FOCUS | gate_walk.sh | 224 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 323 | asserting | - | - | - |
| W13-GAP-ROWS | gate_walk.sh | 325 | asserting | - | - | - |
| W14-REGRESSION | gate_walk.sh | 311 | asserting | - | - | - |
| WEL1 | qa_touch.sh | 494 | asserting | - | N1D | - |
| WELCOME-TAB | r12_rows.sh | 110 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 137 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 139 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 141 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 1004 | asserting | - | SB1H | - |
