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

Counts, computed from the rows below: 423 carry a guard, 222 derived, 201 proximity (48%), and 0 of the proximity rows name the default the row does read. Of the derived rows, 65 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.

| Row | Script | Line | Kind | Mutation | Guard |
| --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 749 | asserting | - | - |
| AB2 | qa_touch.sh | 752 | asserting | - | - |
| AB3 | qa_touch.sh | 756 | asserting | - | - |
| AB4 | qa_touch.sh | 760 | asserting | - | AB3R |
| AB5 | qa_touch.sh | 763 | asserting | - | AB3R |
| ACCEPT-AL | accept_rows.sh | 198 | asserting | - | - |
| ACCEPT-CLEAN | accept_rows.sh | 148 | asserting | - | - |
| ACCEPT-ESC | accept_rows.sh | 170 | asserting | - | - |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 179 | asserting | - | - |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 112 | asserting | - | - |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 262 | asserting | - | FM1 |
| ACCEPT-FILE | accept_rows.sh | 264 | asserting | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 270 | asserting | - | - |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 272 | manual | - | - |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 290 | manual | - | - |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 115 | asserting | - | - |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 131 | asserting | - | - |
| ACCEPT-FUZZY | accept_rows.sh | 208 | asserting | - | - |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 101 | asserting | - | - |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 145 | asserting | - | - |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 148 | manual | - | - |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 154 | asserting | - | G3 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 138 | manual | - | - |
| ACCEPT-IME-MID | completion_ime_rows.sh | 96 | asserting | - | - |
| ACCEPT-MID | accept_rows.sh | 237 | asserting | - | - |
| ACCEPT-MID-OTHER | accept_rows.sh | 253 | asserting | - | - |
| ACCEPT-NEG | completion_ime_rows.sh | 106 | asserting | - | - |
| ACCEPT-PY | accept_rows.sh | 331 | manual | - | AFG (proximity) |
| ACCEPT-PY | accept_rows.sh | 347 | manual | - | PYL2 (proximity) |
| ACCEPT-PY | accept_rows.sh | 349 | asserting | - | PYL2 (proximity) |
| ACCEPT-PY-OK | accept_rows.sh | 332 | manual | - | AFG (proximity) |
| ACCEPT-PY-OK | accept_rows.sh | 364 | manual | - | PYK2 (proximity) |
| ACCEPT-PY-OK | accept_rows.sh | 366 | asserting | - | PYK2 (proximity) |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 131 | manual | - | PF3 (proximity) |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 133 | asserting | - | PF3 (proximity) |
| ACCEPT-PY-Z | accept_rows.sh | 333 | manual | - | AFG (proximity) |
| ACCEPT-PY-Z | accept_rows.sh | 377 | manual | - | PYK2 (proximity) |
| ACCEPT-PY-Z | accept_rows.sh | 379 | asserting | - | PYK2 (proximity) |
| ACCEPT-RESTART | accept_rows.sh | 161 | asserting | - | - |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 206 | manual | - | - |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 254 | asserting | - | FM1 |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 267 | manual | - | - |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 269 | asserting | - | - |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 242 | manual | - | - |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 244 | asserting | - | - |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 255 | manual | - | - |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 257 | asserting | - | - |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 126 | asserting | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 159 | asserting | - | - |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 179 | asserting | - | - |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 202 | asserting | - | - |
| ACCEPT-TAB | accept_rows.sh | 225 | asserting | - | - |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 118 | asserting | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 122 | asserting | - | - |
| ACCEPT-Z | accept_rows.sh | 189 | asserting | - | - |
| ACCEPT-ZZ | accept_rows.sh | 217 | asserting | - | - |
| AF-FIRSTOPEN | r03_tab_rows.sh | 150 | asserting | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 196 | asserting | - | - |
| ALL | run_f01_f22.sh | 2409 | asserting | - | ANRN |
| ALL | run_f01_f22.sh | 2411 | asserting | - | ANRN (proximity) |
| ALL | run_f01_f22.sh | 2413 | asserting | - | ANRN (proximity) |
| ALL | run_f01_f22.sh | 2415 | asserting | - | ANRN (proximity) |
| ALL | run_f01_f22.sh | 2417 | asserting | - | ANRN (proximity) |
| ANR-INDUCE | run_f01_f22.sh | 534 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 536 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 552 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 559 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 563 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 674 | asserting | - | - |
| ANR-INDUCE | run_f01_f22.sh | 676 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 678 | manual | - | - |
| ANR-INDUCE | run_f01_f22.sh | 687 | manual | - | - |
| ANR-REPLAY | run_f01_f22.sh | 2586 | asserting | - | ANR_C |
| ANR-REPLAY | run_f01_f22.sh | 2588 | asserting | - | INJS |
| ANR-REPLAY | run_f01_f22.sh | 2590 | manual | - | INJS |
| ANR-SAMPLE | run_f01_f22.sh | 2600 | manual | - | INJS |
| ANR-SAMPLE | run_f01_f22.sh | 2602 | asserting | - | ANR_C |
| ANR-STALL | run_f01_f22.sh | 2840 | manual | - | INJ (proximity) |
| ANR-STALL | run_f01_f22.sh | 2844 | asserting | - | INJ (proximity) |
| ANR-STALL | run_f01_f22.sh | 2846 | manual | - | INJ (proximity) |
| ANR-TRACE | run_f01_f22.sh | 301 | manual | - | - |
| ANR-TRACE | run_f01_f22.sh | 322 | asserting | - | ANR_TRACE_OLDER (proximity) |
| ANR-TRACE | run_f01_f22.sh | 323 | manual | - | ANR_TRACE_OLDER (proximity) |
| ANR-TRACE | run_f01_f22.sh | 324 | asserting | - | ANR_TRACE_OLDER (proximity) |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 160 | asserting | - | BD3 |
| AR-CARET-LAND | arabic_ime_rows.sh | 146 | asserting | - | ARX |
| AR-FIXTURE | arabic_ime_rows.sh | 134 | asserting | - | ARDEV |
| AR-LAND-VIS | arabic_ime_rows.sh | 169 | manual | - | ARS |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 166 | asserting | - | ARS |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 170 | manual | - | ARS |
| ASP-ESC-GUARD | stack_restore_rows.sh | 315 | manual | - | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 317 | asserting | - | - |
| ASP-FILE | stack_restore_rows.sh | 335 | manual | - | PYN2 (proximity) |
| ASP-FILE | stack_restore_rows.sh | 337 | manual | - | PYN2 (proximity) |
| ASP-FILE | stack_restore_rows.sh | 339 | asserting | - | PYN2 (proximity) |
| ASP-TAB-GUARD | stack_restore_rows.sh | 324 | manual | - | - |
| ASP-TAB-GUARD | stack_restore_rows.sh | 326 | asserting | - | - |
| ASP-WARMUP | stack_restore_rows.sh | 229 | manual | - | - |
| ASP-WARMUP | stack_restore_rows.sh | 231 | asserting | - | - |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 242 | asserting | - | CC2 |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 251 | asserting | - | CC2 |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 299 | asserting | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 270 | control | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 259 | asserting | - | CC2 |
| BAR-FIXTURE | bar_clipboard_rows.sh | 181 | asserting | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 289 | asserting | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 330 | asserting | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 211 | control | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 200 | control | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 217 | manual | - | - |
| BC0 | breadcrumb_rows.sh | 149 | asserting | - | - |
| BC1 | breadcrumb_rows.sh | 124 | asserting | - | - |
| BC2 | breadcrumb_rows.sh | 129 | asserting | - | - |
| BC3 | breadcrumb_rows.sh | 134 | asserting | - | - |
| BC4 | breadcrumb_rows.sh | 139 | asserting | - | - |
| BC5 | breadcrumb_rows.sh | 154 | asserting | - | - |
| BCPRE | breadcrumb_rows.sh | 119 | asserting | - | - |
| BOOT | r12_rows.sh | 101 | asserting | - | - |
| BOOT | r12_rows.sh | 129 | asserting | - | BOOT_ROWS (proximity) |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 249 | asserting | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 282 | asserting | - | - |
| BRACKET-ENTER | bracket_rows.sh | 263 | asserting | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 203 | asserting | - | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 217 | manual | - | CH |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 219 | manual | - | CH |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 236 | asserting | - | CH (proximity) |
| BRACKET-JUMP-NONE | bracket_rows.sh | 240 | asserting | - | CH (proximity) |
| BRACKET-JUMP-SAME | bracket_rows.sh | 228 | asserting | - | CH (proximity) |
| BRACKET-JUMP-STRING | bracket_rows.sh | 232 | asserting | - | CH (proximity) |
| BRACKET-NOSTRING | bracket_rows.sh | 291 | asserting | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 298 | asserting | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 304 | asserting | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 306 | manual | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 271 | asserting | - | - |
| CARET-READY | caret_rows.sh | 475 | asserting | - | ED00 (proximity) |
| CLOSE1 | qa_touch.sh | 379 | asserting | - | N1D |
| COLD-TYPE-CTL | caret_rows.sh | 1090 | control | - | - |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1098 | manual | - | - |
| COLD-TYPE-WAIT | caret_rows.sh | 1092 | asserting | - | - |
| COLD-TYPE-WAIT | caret_rows.sh | 1094 | manual | - | - |
| COLD-TYPE-WAIT | caret_rows.sh | 1096 | asserting | - | - |
| COPYCTL | r05_copy_rows.sh | 132 | control | - | COPY_OFF (proximity) |
| COPYCTL | r05_copy_rows.sh | 135 | manual | - | COPY_OFF (proximity) |
| D00 | diff_frames.sh | 182 | asserting | - | - |
| D01 | diff_frames.sh | 184 | asserting | - | - |
| D02 | diff_frames.sh | 188 | asserting | - | - |
| D03 | diff_frames.sh | 190 | asserting | - | - |
| D04 | diff_frames.sh | 201 | asserting | - | - |
| D05 | diff_frames.sh | 357 | asserting | - | - |
| D06 | diff_frames.sh | 362 | asserting | - | - |
| D06P | diff_frames.sh | 365 | asserting | - | - |
| D08 | diff_frames.sh | 373 | asserting | - | - |
| D09 | diff_frames.sh | 375 | asserting | - | - |
| D10 | diff_frames.sh | 377 | asserting | - | - |
| D11 | diff_frames.sh | 379 | asserting | - | - |
| D13 | diff_frames.sh | 381 | asserting | - | - |
| D14 | diff_frames.sh | 415 | asserting | - | DJFULL (proximity) |
| D15 | diff_frames.sh | 417 | asserting | - | DJFULL (proximity) |
| DBG-IMEUP | ime_dbg.sh | 108 | asserting | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 118 | asserting | - | - |
| DBG-TOGGLE | ime_dbg.sh | 113 | asserting | - | - |
| DBG0 | debug_rows.sh | 108 | manual | - | L1 (proximity) |
| DBG0 | debug_rows.sh | 150 | asserting | - | - |
| DBG1 | debug_rows.sh | 109 | manual | - | L1 (proximity) |
| DBG1 | debug_rows.sh | 196 | manual | - | DBG_EXPECT_RED (proximity) |
| DBG1 | debug_rows.sh | 199 | asserting | - | DBG_EXPECT_RED (proximity) |
| DBG1 | debug_rows.sh | 204 | manual | - | DBG_EXPECT_RED (proximity) |
| DBG1 | debug_rows.sh | 205 | asserting | - | DBG_EXPECT_RED (proximity) |
| DBG1-CONTROL | debug_rows.sh | 110 | manual | - | DBG_EXPECT_RED |
| DBG1-CONTROL | debug_rows.sh | 197 | manual | - | DBG_EXPECT_RED (proximity) |
| DBG1-CONTROL | debug_rows.sh | 200 | asserting | - | DBG_EXPECT_RED (proximity) |
| DBG2 | debug_rows.sh | 111 | manual | - | DBG_EXPECT_RED |
| DBG2 | debug_rows.sh | 207 | manual | - | DBG_EXPECT_RED (proximity) |
| DBG2 | debug_rows.sh | 208 | asserting | - | DBG_EXPECT_RED (proximity) |
| DEND | diff_frames.sh | 439 | asserting | - | - |
| DF-KEY | diff_frames.sh | 123 | asserting | - | - |
| DF-SSH | diff_frames.sh | 128 | asserting | - | - |
| DFIT | diff_frames.sh | 305 | asserting | - | - |
| DFS13A | diff_frames.sh | 351 | asserting | - | - |
| DFS13B | diff_frames.sh | 346 | asserting | - | - |
| DIMS | diff_frames.sh | 178 | asserting | - | - |
| DIRTY1 | qa_touch.sh | 744 | asserting | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 244 | asserting | - | - |
| DJSTEP | diff_frames.sh | 412 | asserting | - | DJFULL |
| DLAND | diff_frames.sh | 338 | asserting | - | - |
| DMENU | diff_frames.sh | 196 | asserting | - | - |
| DOC | preview_scale.sh | 108 | asserting | - | - |
| DPAGE | diff_frames.sh | 432 | asserting | - | - |
| DSTATE1 | diff_frames.sh | 447 | asserting | - | - |
| DSTATE2 | diff_frames.sh | 449 | asserting | - | - |
| DSTATE3 | diff_frames.sh | 455 | asserting | - | - |
| DSTATE4 | diff_frames.sh | 458 | asserting | - | - |
| DTERM | diff_frames.sh | 155 | asserting | - | - |
| DTERM | diff_frames.sh | 156 | asserting | - | - |
| EF01 | qa_features.sh | 74 | asserting | - | - |
| EF02 | qa_features.sh | 76 | asserting | - | - |
| EF03 | qa_features.sh | 78 | asserting | - | - |
| EF03b | qa_features.sh | 80 | asserting | - | - |
| EF04 | qa_features.sh | 82 | asserting | - | - |
| EF05 | qa_features.sh | 84 | asserting | - | - |
| EF06 | qa_features.sh | 86 | asserting | - | - |
| EF07 | qa_features.sh | 88 | asserting | - | - |
| EF08 | qa_features.sh | 90 | manual | - | - |
| EF08c | qa_features.sh | 94 | asserting | - | - |
| EF08e | qa_features.sh | 98 | asserting | - | - |
| EF08s | qa_features.sh | 100 | asserting | - | - |
| EF08t | qa_features.sh | 102 | asserting | - | - |
| EF08u | qa_features.sh | 92 | asserting | - | - |
| EF08x | qa_features.sh | 96 | asserting | - | - |
| EF09 | qa_features.sh | 186 | manual | - | - |
| EF09 | qa_features.sh | 188 | asserting | - | - |
| EF09 | qa_features.sh | 190 | asserting | - | - |
| EF09-CTL | qa_features.sh | 192 | control | - | - |
| EF10 | qa_features.sh | 195 | manual | - | - |
| EF11 | qa_features.sh | 197 | asserting | - | - |
| EF12 | qa_features.sh | 200 | asserting | - | - |
| EF13 | qa_features.sh | 202 | asserting | - | - |
| EF14 | qa_features.sh | 204 | asserting | - | - |
| EF15 | qa_features.sh | 206 | manual | - | - |
| EF16 | qa_features.sh | 208 | asserting | - | - |
| EF17 | qa_features.sh | 210 | asserting | - | - |
| EF18 | qa_features.sh | 212 | asserting | - | - |
| EF19 | qa_features.sh | 215 | asserting | - | - |
| EF20 | qa_features.sh | 217 | asserting | - | - |
| EF24 | qa_features.sh | 106 | asserting | - | - |
| EF24-CTL | qa_features.sh | 116 | control | - | - |
| EF24-hot | qa_features.sh | 118 | asserting | - | - |
| EF24-pre | qa_features.sh | 113 | asserting | - | - |
| EF25 | qa_features.sh | 125 | asserting | - | - |
| EF26 | qa_features.sh | 127 | asserting | - | - |
| ENV-ADB | lib/env_precondition.inc.sh | 65 | asserting | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 83 | asserting | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 49 | asserting | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 96 | asserting | - | - |
| F01-CLEAN-START | run_f01_f22.sh | 785 | manual | - | FRESH_RC |
| F01-CLEAN-START | run_f01_f22.sh | 787 | asserting | - | FRESH_RC (proximity) |
| F01-CLOSETAB | run_f01_f22.sh | 822 | asserting | - | - |
| F01-LASTTAB-EMPTY | paste_rows.sh | 251 | manual | - | - |
| F01-LASTTAB-EMPTY | paste_rows.sh | 253 | manual | - | - |
| F01-LASTTAB-EMPTY | paste_rows.sh | 259 | manual | - | NE |
| F01-LASTTAB-EMPTY | paste_rows.sh | 263 | manual | - | NE (proximity) |
| F01-LASTTAB-EMPTY | paste_rows.sh | 271 | manual | - | NE (proximity) |
| F01-LASTTAB-EMPTY | paste_rows.sh | 273 | manual | - | NE (proximity) |
| F01-LASTTAB-EMPTY | paste_rows.sh | 283 | manual | - | NEC |
| F01-LASTTAB-EMPTY | paste_rows.sh | 285 | asserting | - | NEC |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 291 | control | - | NEC (proximity) |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 877 | manual | - | NT1 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 879 | asserting | - | NT1 (proximity) |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 881 | manual | - | NT1 (proximity) |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 883 | control | - | NT1 (proximity) |
| F01-LASTTAB-PASTE | paste_rows.sh | 182 | manual | - | - |
| F01-LASTTAB-PASTE | paste_rows.sh | 190 | manual | - | NT9 |
| F01-LASTTAB-PASTE | paste_rows.sh | 196 | manual | - | NT9 (proximity) |
| F01-LASTTAB-PASTE | paste_rows.sh | 198 | manual | - | NT9 (proximity) |
| F01-LASTTAB-PASTE | paste_rows.sh | 200 | manual | - | NT9 (proximity) |
| F01-LASTTAB-PASTE | paste_rows.sh | 204 | manual | - | NTP |
| F01-LASTTAB-PASTE | paste_rows.sh | 216 | manual | - | NTF |
| F01-LASTTAB-PASTE | paste_rows.sh | 221 | asserting | - | NTF (proximity) |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 227 | control | - | NTF (proximity) |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 839 | manual | - | FRESH_RC |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 841 | manual | - | FRESH_RC (proximity) |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 843 | manual | - | NT1 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 845 | asserting | - | NT1 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 847 | control | - | NT1 (proximity) |
| F01-NEWTAB | run_f01_f22.sh | 820 | asserting | - | - |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2289 | asserting | - | - |
| F01-TYPING | run_f01_f22.sh | 813 | manual | - | - |
| F01-TYPING | run_f01_f22.sh | 815 | asserting | - | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 796 | manual | - | FRESH_RC (proximity) |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 798 | asserting | - | FRESH_RC (proximity) |
| F03 | run_f01_f22.sh | 2259 | asserting | - | - |
| F04-FIND | run_f01_f22.sh | 1891 | asserting | - | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 902 | manual | - | RQB1 |
| F04-FIND-REQUERY | run_f01_f22.sh | 904 | asserting | - | RQB2 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 918 | manual | - | TQB1 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 920 | asserting | - | TQB1 (proximity) |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 922 | control | - | TQB1 (proximity) |
| F04-GOTO | caret_rows.sh | 696 | manual | - | - |
| F04-GOTO | caret_rows.sh | 698 | manual | - | TY |
| F04-GOTO | caret_rows.sh | 743 | manual | - | - |
| F04-GOTO | caret_rows.sh | 745 | asserting | - | - |
| F04-GOTO-TAB | caret_rows.sh | 757 | manual | - | - |
| F04-GOTO-TAB | caret_rows.sh | 770 | manual | - | TFB |
| F04-GOTO-TAB | caret_rows.sh | 772 | manual | - | TFB (proximity) |
| F04-GOTO-TAB | caret_rows.sh | 774 | asserting | - | TFB (proximity) |
| F04-GOTO-TAB-CTL | caret_rows.sh | 777 | control | - | TFB (proximity) |
| F04-REPLACE-ALL | run_f01_f22.sh | 1886 | asserting | - | - |
| F05 | run_f01_f22.sh | 1707 | asserting | - | - |
| F06-FOCUS | run_f01_f22.sh | 964 | asserting | - | - |
| F06-KEYGEN | run_f01_f22.sh | 976 | asserting | - | - |
| F06-SSH | run_f01_f22.sh | 995 | manual | - | - |
| F06-SSH | run_f01_f22.sh | 998 | manual | - | - |
| F06-SSH | run_f01_f22.sh | 1031 | asserting | - | SSHREC |
| F06-SSH | run_f01_f22.sh | 1033 | asserting | - | SSHREC |
| F06-SSH | run_f01_f22.sh | 1035 | manual | - | SSHREC |
| F06-SSH | run_f01_f22.sh | 1037 | manual | - | SSHREC (proximity) |
| F06-SSH | run_f01_f22.sh | 1039 | asserting | - | SSHREC (proximity) |
| F07-SFTP-LIST | run_f01_f22.sh | 1584 | asserting | - | - |
| F07-SFTP-SAVE | run_f01_f22.sh | 1596 | asserting | - | - |
| F08-PALETTE | caret_rows.sh | 502 | manual | - | CR0 |
| F08-PALETTE | caret_rows.sh | 504 | asserting | - | CR0 |
| F08-RUN | caret_rows.sh | 579 | manual | - | - |
| F08-RUN | caret_rows.sh | 581 | asserting | - | - |
| F08-RUN | caret_rows.sh | 612 | asserting | - | ROWS0 (proximity) |
| F08-RUN | caret_rows.sh | 627 | manual | - | QF |
| F08-RUN | caret_rows.sh | 637 | asserting | - | QF (proximity) |
| F08-RUN | caret_rows.sh | 639 | asserting | - | QF (proximity) |
| F08-RUN | caret_rows.sh | 644 | asserting | - | QF (proximity) |
| F08-RUN | caret_rows.sh | 646 | asserting | - | QF (proximity) |
| F08-RUN | caret_rows.sh | 648 | asserting | - | QF (proximity) |
| F08-RUN-CTL | caret_rows.sh | 654 | control | - | - |
| F09-FIND-FILES | run_f01_f22.sh | 2263 | asserting | - | - |
| F09-FROM-TREE | run_f01_f22.sh | 1657 | manual | - | GT (proximity) |
| F09-FROM-TREE | run_f01_f22.sh | 1659 | asserting | - | TR |
| F09-GREP-ROW | run_f01_f22.sh | 1641 | manual | - | - |
| F09-GREP-ROW | run_f01_f22.sh | 1643 | asserting | - | GT |
| F09-SERVER-GREP | run_f01_f22.sh | 1632 | asserting | - | - |
| F09-TREE-RESTORE | run_f01_f22.sh | 1665 | asserting | - | PG |
| F10-DELETE-LINE | run_f01_f22.sh | 1826 | asserting | - | FB (proximity) |
| F10-DUPLICATE | run_f01_f22.sh | 1825 | asserting | - | FB (proximity) |
| F10-FONT | run_f01_f22.sh | 1872 | manual | - | - |
| F10-FONT | run_f01_f22.sh | 1874 | asserting | - | - |
| F10-FONT | run_f01_f22.sh | 1876 | asserting | - | - |
| F10-FONT-CTL | run_f01_f22.sh | 1878 | control | - | - |
| F10-INDENT | run_f01_f22.sh | 1881 | asserting | - | - |
| F10-MOVE-DOWN | run_f01_f22.sh | 1823 | asserting | - | FB (proximity) |
| F10-MOVE-UNDO | run_f01_f22.sh | 1824 | asserting | - | FB (proximity) |
| F10-OUTDENT | run_f01_f22.sh | 1883 | asserting | - | - |
| F10-SAF-PICKER | run_f01_f22.sh | 1698 | asserting | - | - |
| F10-WRAP | run_f01_f22.sh | 1848 | manual | - | - |
| F10-WRAP | run_f01_f22.sh | 1850 | asserting | - | - |
| F10-WRAP | run_f01_f22.sh | 1852 | asserting | - | - |
| F10-WRAP-CTL | run_f01_f22.sh | 1854 | control | - | - |
| F11-BRACKET | run_f01_f22.sh | 1747 | asserting | - | PRE |
| F11-JSON | run_f01_f22.sh | 1743 | asserting | - | PRE |
| F11-UNDEFINED | run_f01_f22.sh | 1729 | manual | - | PANEL |
| F11-UNDEFINED | run_f01_f22.sh | 1731 | manual | - | PRE |
| F11-UNDEFINED | run_f01_f22.sh | 1733 | asserting | - | PRE (proximity) |
| F11-UNDEFINED | run_f01_f22.sh | 1735 | asserting | - | PRE (proximity) |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1613 | asserting | - | - |
| F12-REMOTE-END | run_f01_f22.sh | 1603 | asserting | - | - |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1609 | asserting | - | - |
| F13-GIT-LIST | run_f01_f22.sh | 1618 | asserting | - | - |
| F13-NOGRAMMAR | run_f01_f22.sh | 1755 | asserting | - | PRE |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 191 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 187 | asserting | grammars-absent.patch | GRAMMARS_MISSING |
| F13BROKEN | f13_grammar_rows.sh | 171 | asserting | - | GRAMMARS_BROKEN |
| F13BROKEN | f13_grammar_rows.sh | 176 | asserting | - | GRAMMARS_BROKEN (proximity) |
| F13CTL | f13_grammar_rows.sh | 197 | control | grammars-absent.patch | GRAMMAR_OFF |
| F14-DEFINITION | run_f01_f22.sh | 1782 | manual | - | SAF_NAMED (proximity) |
| F14-DEFINITION | run_f01_f22.sh | 1784 | asserting | - | SAF_NAMED (proximity) |
| F14-FORMAT | run_f01_f22.sh | 1814 | manual | - | FM (proximity) |
| F14-FORMAT | run_f01_f22.sh | 1816 | manual | - | FB |
| F14-FORMAT | run_f01_f22.sh | 1818 | asserting | - | FB |
| F14-HOVER | run_f01_f22.sh | 1774 | manual | - | SAF_NAMED (proximity) |
| F14-HOVER | run_f01_f22.sh | 1776 | asserting | - | SAF_NAMED (proximity) |
| F14-RENAME | run_f01_f22.sh | 1788 | manual | - | SAF_NAMED (proximity) |
| F14-RENAME | run_f01_f22.sh | 1792 | manual | - | RDLG |
| F14-RENAME | run_f01_f22.sh | 1795 | asserting | - | RDLG |
| F15-PREVIEW | run_f01_f22.sh | 1572 | asserting | - | - |
| F15-SNIPPET | run_f01_f22.sh | 1800 | asserting | - | RDLG (proximity) |
| F15-SNIPPET-B | run_f01_f22.sh | 1803 | asserting | - | RDLG (proximity) |
| F16 | run_f01_f22.sh | 1577 | asserting | - | - |
| F17-SETTINGS | run_f01_f22.sh | 927 | asserting | - | TQB1 (proximity) |
| F17-THEME | run_f01_f22.sh | 940 | manual | - | TQB1 (proximity) |
| F17-THEME | run_f01_f22.sh | 942 | asserting | - | TQB1 (proximity) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 950 | manual | - | - |
| F17-WRAP-ZOOM | run_f01_f22.sh | 952 | asserting | - | - |
| F17-WRAP-ZOOM | run_f01_f22.sh | 954 | asserting | - | - |
| F17-WRAP-ZOOM | run_f01_f22.sh | 956 | asserting | - | - |
| F18-BRACKET | run_f01_f22.sh | 1904 | manual | - | BJ |
| F18-BRACKET | run_f01_f22.sh | 1906 | asserting | - | BJ (proximity) |
| F18-OUTLINE | run_f01_f22.sh | 1923 | manual | - | BJ (proximity) |
| F18-OUTLINE | run_f01_f22.sh | 1925 | manual | - | OFP |
| F18-OUTLINE | run_f01_f22.sh | 1929 | asserting | - | OFP |
| F19-CRLF | f19_pair.inc.sh | 156 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 158 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 160 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 162 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 164 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 166 | manual | - | - |
| F19-CRLF | f19_pair.inc.sh | 168 | asserting | - | - |
| F19-LF | f19_pair.inc.sh | 131 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 133 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 135 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 137 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 139 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 141 | manual | - | - |
| F19-LF | f19_pair.inc.sh | 143 | asserting | - | - |
| F19-LOCAL-CRLF | run_f01_f22.sh | 1934 | asserting | - | OFP (proximity) |
| F19-WIN1252 | run_f01_f22.sh | 1940 | asserting | - | OFP (proximity) |
| F20-HOTEXIT | run_f01_f22.sh | 1089 | manual | - | FRESH_RC |
| F20-HOTEXIT | run_f01_f22.sh | 1091 | manual | - | HT |
| F20-HOTEXIT | run_f01_f22.sh | 1093 | asserting | - | HT (proximity) |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1128 | manual | - | FRESH_RC |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1130 | manual | - | FRESH_RC (proximity) |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1132 | asserting | - | FRESH_RC (proximity) |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1134 | control | - | FRESH_RC (proximity) |
| F20-ROTATE-RESUME | run_f01_f22.sh | 1070 | manual | - | FRESH_RC |
| F20-ROTATE-RESUME | run_f01_f22.sh | 1072 | manual | - | KP |
| F20-ROTATE-RESUME | run_f01_f22.sh | 1074 | asserting | - | KP (proximity) |
| F20-ROTATE-RESUME-TAB | run_f01_f22.sh | 1113 | manual | - | FRESH_RC |
| F20-ROTATE-RESUME-TAB | run_f01_f22.sh | 1115 | manual | - | FRESH_RC (proximity) |
| F20-ROTATE-RESUME-TAB | run_f01_f22.sh | 1117 | asserting | - | FRESH_RC (proximity) |
| F20-ROTATE-RESUME-TAB-CTL | run_f01_f22.sh | 1119 | control | - | FRESH_RC (proximity) |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 930 | asserting | - | TQB1 (proximity) |
| F21-ABI | run_f01_f22.sh | 804 | asserting | - | FRESH_RC (proximity) |
| F21-LOGTAG | run_f01_f22.sh | 802 | asserting | - | FRESH_RC (proximity) |
| FIXTURE | r11a_hunk_rows.sh | 123 | asserting | - | - |
| FIXTURE | r11a_hunk_rows.sh | 125 | asserting | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 257 | asserting | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 240 | asserting | - | - |
| FOCUSCTL | r06_focus_rows.sh | 147 | control | - | FOCUS_OFF |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 78 | manual | - | AFG |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 84 | asserting | - | AFG |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 85 | asserting | - | AFG |
| FOLD-SCROLL | fold_mc_rows.sh | 258 | manual | - | - |
| FOLD0 | fold_rows.sh | 232 | asserting | - | AFG (proximity) |
| FOLD1 | fold_rows.sh | 239 | asserting | - | AFG (proximity) |
| FOLD10 | fold_rows.sh | 293 | asserting | - | - |
| FOLD11 | fold_rows.sh | 298 | asserting | - | - |
| FOLD12-CARET | fold_rows.sh | 333 | asserting | - | - |
| FOLD12-DOWN | fold_rows.sh | 327 | asserting | - | FIXTAB |
| FOLD12-FOLD | fold_rows.sh | 322 | asserting | - | FIXTAB |
| FOLD12-MARKER | fold_rows.sh | 329 | asserting | - | FIXTAB |
| FOLD12-UNFOLD | fold_rows.sh | 324 | asserting | - | FIXTAB |
| FOLD13 | fold_rows.sh | 339 | asserting | - | - |
| FOLD14 | fold_rows.sh | 345 | asserting | - | - |
| FOLD2 | fold_rows.sh | 244 | asserting | - | AFG (proximity) |
| FOLD3-REPLACE | fold_rows.sh | 251 | asserting | - | - |
| FOLD3-TYPE | fold_rows.sh | 249 | asserting | - | - |
| FOLD4 | fold_rows.sh | 256 | asserting | - | - |
| FOLD5 | fold_rows.sh | 263 | asserting | - | - |
| FOLD6 | fold_rows.sh | 268 | asserting | - | - |
| FOLD7 | fold_rows.sh | 273 | asserting | - | - |
| FOLD8 | fold_rows.sh | 279 | asserting | - | - |
| FOLD9 | fold_rows.sh | 284 | asserting | - | - |
| FR-MC | fold_mc_rows.sh | 265 | manual | - | - |
| G0 | qa_guest2.sh | 78 | asserting | - | - |
| G0 | qa_guest2.sh | 79 | asserting | - | - |
| G0b | qa_guest2.sh | 83 | asserting | - | - |
| G1 | qa_guest2.sh | 102 | asserting | - | - |
| G1b | qa_guest2.sh | 107 | asserting | - | - |
| G2 | qa_guest2.sh | 113 | asserting | - | - |
| G2 | qa_guest2.sh | 115 | asserting | - | - |
| G3 | qa_guest2.sh | 123 | asserting | - | - |
| G4 | qa_guest2.sh | 134 | asserting | - | - |
| GAP-APK-ABI | gap_rows.sh | 295 | asserting | - | FD2 (proximity) |
| GAP-APK-ABI | gap_rows.sh | 297 | manual | - | FD2 (proximity) |
| GAP-FLING | gap_rows.sh | 172 | manual | - | FL |
| GAP-FLING | gap_rows.sh | 174 | manual | - | MOVED |
| GAP-FLING | gap_rows.sh | 176 | asserting | - | MOVED |
| GAP-FLING-DRAG | gap_rows.sh | 281 | manual | - | FT2 |
| GAP-FLING-DRAG | gap_rows.sh | 283 | manual | - | FT2 (proximity) |
| GAP-FLING-DRAG | gap_rows.sh | 285 | asserting | - | FD2 |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 252 | manual | - | FT2 |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 260 | asserting | - | MGOK |
| GAP-FLING-TWICE | gap_rows.sh | 227 | manual | - | FT2 |
| GAP-FLING-TWICE | gap_rows.sh | 229 | manual | - | FT2 (proximity) |
| GAP-FLING-TWICE | gap_rows.sh | 231 | manual | - | FT2 (proximity) |
| GAP-FLING-TWICE | gap_rows.sh | 233 | asserting | - | LNT |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 531 | manual | - | FSCAT (proximity) |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 532 | manual | - | FSCAT |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 532 | asserting | - | FSCAT |
| GAP-FS-DENIED | gap_rows.sh | 417 | asserting | - | FSTERM |
| GAP-FS-DENIED-PORT | gap_rows.sh | 419 | manual | - | FSTERM |
| GAP-FS-LAND-PANES | gap_rows.sh | 462 | manual | - | - |
| GAP-FS-LAND-PANES | gap_rows.sh | 462 | asserting | - | - |
| GAP-FS-MANIFEST | gap_rows.sh | 395 | asserting | - | WC1 (proximity) |
| GAP-FS-PALETTE | gap_rows.sh | 487 | asserting | - | - |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 448 | asserting | - | - |
| GAP-FS-PORT-F13 | gap_rows.sh | 481 | asserting | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 455 | manual | - | - |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 455 | asserting | - | - |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 471 | asserting | - | - |
| GAP-FS-PROMPT | gap_rows.sh | 408 | asserting | - | - |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 412 | asserting | - | - |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 406 | manual | - | - |
| GAP-FS-READ | gap_rows.sh | 520 | asserting | - | FSCAT |
| GAP-FS-READ | gap_rows.sh | 522 | manual | - | FSCAT (proximity) |
| GAP-FS-REVOKE | gap_rows.sh | 589 | asserting | - | - |
| GAP-FS-REVOKE | gap_rows.sh | 591 | asserting | - | FSREVH |
| GAP-FS-REVOKE | gap_rows.sh | 593 | asserting | - | FSREVZ |
| GAP-FS-REVOKE | gap_rows.sh | 595 | manual | - | FSREVZ (proximity) |
| GAP-LINE-JOIN | gap_rows.sh | 308 | asserting | - | CL1 |
| GAP-PTY-IME | gap_rows.sh | 329 | manual | - | CL1 (proximity) |
| GAP-PTY-IME | gap_rows.sh | 333 | asserting | - | CL1 (proximity) |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 120 | asserting | - | SAME |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 137 | asserting | - | CS |
| GAP-TERM-BASIC | gap_rows.sh | 345 | asserting | - | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 130 | asserting | - | CS |
| GAP-WELCOME-CLOSE | gap_rows.sh | 103 | asserting | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 353 | manual | - | WA0 |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 354 | asserting | - | WA1 |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 357 | asserting | - | WA1 |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 374 | manual | - | PALLEFT |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 376 | asserting | - | WC1 |
| GIT-SCROLL | split_rows.sh | 244 | manual | - | - |
| GIT-WRAP | split_rows.sh | 249 | manual | - | - |
| GIT-WRAP-CLIP | split_rows.sh | 312 | manual | - | - |
| GIT-WRAP-PERF | split_rows.sh | 279 | asserting | - | - |
| GIT-WRAP-PERF | split_rows.sh | 281 | manual | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 296 | asserting | - | - |
| GIT-WRAP-PERF-1000 | split_rows.sh | 298 | manual | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 306 | asserting | - | - |
| GIT-WRAP-PERF-ABS | split_rows.sh | 308 | manual | - | - |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 266 | control | - | - |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 276 | asserting | - | - |
| GT1 | qa_touch.sh | 482 | asserting | - | B6 |
| GT2 | qa_touch.sh | 491 | manual | - | CE2 |
| GT2 | qa_touch.sh | 493 | manual | - | CE2 (proximity) |
| GT2 | qa_touch.sh | 495 | asserting | - | CE2 |
| GT3 | qa_touch.sh | 501 | manual | - | CE2 (proximity) |
| GT4 | qa_touch.sh | 505 | asserting | - | CE2 (proximity) |
| GT5 | pty_rows.sh | 177 | asserting | - | - |
| GT5 | pty_rows.sh | 178 | manual | - | - |
| GT5 | qa_touch.sh | 516 | asserting | - | C1B |
| GT5 | maestro/run_maestro.sh | 177 | asserting | - | - |
| GT5b | maestro/run_maestro.sh | 179 | asserting | - | - |
| GT5c | qa_touch.sh | 509 | asserting | - | C1B |
| GT5d | qa_touch.sh | 510 | asserting | - | C1B |
| GT6 | qa_touch.sh | 525 | manual | - | TP6 |
| GT6 | qa_touch.sh | 527 | manual | - | TP6 (proximity) |
| GT6 | qa_touch.sh | 529 | asserting | - | TP6 |
| GT7 | qa_touch.sh | 533 | asserting | - | B7 |
| GT8 | qa_touch.sh | 535 | manual | - | B7 |
| GT8 | maestro/run_maestro.sh | 183 | manual | - | - |
| GUEST0 | qa_touch.sh | 389 | asserting | - | - |
| GUEST1 | qa_touch.sh | 397 | asserting | - | - |
| HF0 | qa_touch.sh | 539 | asserting | - | B7 |
| HF1 | qa_touch.sh | 541 | asserting | - | B7 |
| HF2 | qa_touch.sh | 544 | asserting | - | B7 |
| HF3 | qa_touch.sh | 546 | asserting | - | B7 |
| HF4 | pty_rows.sh | 184 | asserting | - | - |
| HF4 | pty_rows.sh | 185 | manual | - | - |
| HF4 | qa_touch.sh | 553 | asserting | - | LB |
| HF4 | maestro/run_maestro.sh | 178 | asserting | - | - |
| HF5 | qa_touch.sh | 555 | manual | - | LB |
| HF6 | qa_touch.sh | 557 | asserting | - | LB |
| IM-OVERLAY | ime_overlay_rows.sh | 76 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 80 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 81 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 108 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 115 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 118 | asserting | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 125 | asserting | - | - |
| IME-KEYS | fold_mc_rows.sh | 178 | manual | - | - |
| IME-KEYS | fold_mc_rows.sh | 180 | asserting | - | - |
| IME-MC | fold_mc_rows.sh | 157 | asserting | - | - |
| IME-MC | fold_mc_rows.sh | 160 | asserting | - | - |
| IME-MC2 | fold_mc_rows.sh | 197 | asserting | - | - |
| IME-MC2 | fold_mc_rows.sh | 199 | manual | - | - |
| IME-MC2 | fold_mc_rows.sh | 202 | manual | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 243 | asserting | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 236 | asserting | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 239 | asserting | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 222 | asserting | - | - |
| IME-TAB | fold_mc_rows.sh | 185 | manual | - | - |
| KB | diff_frames.sh | 468 | asserting | - | - |
| KPINSET-IME | stack_restore_rows.sh | 288 | manual | - | - |
| KPINSET-IME | stack_restore_rows.sh | 290 | manual | - | - |
| KPINSET-IME | stack_restore_rows.sh | 292 | asserting | - | - |
| KPINSET-IME-VIS | stack_restore_rows.sh | 297 | manual | - | - |
| KPINSET-IME-VIS | stack_restore_rows.sh | 299 | manual | - | - |
| L1 | landscape_rows.sh | 160 | asserting | - | - |
| L2 | landscape_rows.sh | 166 | asserting | - | - |
| L3 | landscape_rows.sh | 171 | asserting | - | - |
| L3b | landscape_rows.sh | 176 | asserting | - | - |
| L4 | landscape_rows.sh | 180 | manual | - | - |
| L5 | landscape_rows.sh | 186 | asserting | - | - |
| L6 | landscape_rows.sh | 195 | asserting | - | - |
| L7 | landscape_rows.sh | 201 | asserting | - | - |
| L8 | landscape_rows.sh | 212 | asserting | - | - |
| L9 | landscape_rows.sh | 216 | asserting | - | - |
| LINK0 | qa_touch.sh | 682 | asserting | - | - |
| LINK0b | qa_touch.sh | 686 | asserting | - | - |
| LINK0c | qa_touch.sh | 690 | asserting | - | - |
| LINK1 | qa_touch.sh | 714 | asserting | - | - |
| LINK10 | qa_touch.sh | 726 | asserting | - | - |
| LINK2 | qa_touch.sh | 715 | asserting | - | - |
| LINK3 | qa_touch.sh | 716 | asserting | - | - |
| LINK4 | qa_touch.sh | 721 | asserting | - | - |
| LINK5 | qa_touch.sh | 722 | asserting | - | - |
| LINK6 | qa_touch.sh | 723 | asserting | - | - |
| LINK7 | qa_touch.sh | 727 | asserting | - | - |
| LINK8 | qa_touch.sh | 691 | asserting | - | - |
| LINK9 | qa_touch.sh | 697 | asserting | - | - |
| MA01 | maestro/run_maestro.sh | 88 | asserting | - | - |
| MA02 | maestro/run_maestro.sh | 96 | asserting | - | - |
| MA03 | maestro/run_maestro.sh | 103 | asserting | - | - |
| MA04 | maestro/run_maestro.sh | 111 | asserting | - | - |
| MA04b | maestro/run_maestro.sh | 112 | asserting | - | - |
| MA05 | maestro/run_maestro.sh | 126 | asserting | - | - |
| MA06 | maestro/run_maestro.sh | 133 | asserting | - | - |
| MA06b | maestro/run_maestro.sh | 134 | manual | - | - |
| MA07 | maestro/run_maestro.sh | 141 | asserting | - | - |
| MA08 | maestro/run_maestro.sh | 155 | asserting | - | - |
| MA09 | maestro/run_maestro.sh | 161 | asserting | - | - |
| MA10 | maestro/run_maestro.sh | 167 | asserting | - | - |
| MB1 | qa_touch.sh | 577 | asserting | - | LB (proximity) |
| MB2 | qa_touch.sh | 585 | asserting | - | - |
| MB3-CLOSE | qa_touch.sh | 599 | asserting | - | - |
| MB3-OPEN | qa_touch.sh | 594 | asserting | - | - |
| MC-SCROLL | fold_mc_rows.sh | 251 | asserting | - | - |
| NAV1 | qa_touch.sh | 609 | asserting | - | P3 |
| NAV2 | qa_touch.sh | 631 | asserting | - | P3 (proximity) |
| NAV2 | qa_touch.sh | 633 | manual | - | NAV2NODES |
| NAV2 | qa_touch.sh | 635 | asserting | - | NAV2NODES (proximity) |
| NAV2 | qa_touch.sh | 638 | manual | - | NAV2NODES (proximity) |
| NAV3 | qa_touch.sh | 648 | asserting | - | NAV2NODES (proximity) |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 275 | asserting | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 278 | manual | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 281 | asserting | - | - |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 259 | asserting | - | - |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 262 | asserting | - | - |
| PALETTE-STAGE | r11a_hunk_rows.sh | 266 | asserting | - | - |
| PALRAIL-CTRL | pal_rail_rows.sh | 160 | control | - | S1 |
| PALRAIL-ESC | pal_rail_rows.sh | 186 | manual | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 197 | asserting | - | S1 |
| PALRAIL-IME411 | pal_rail_rows.sh | 224 | manual | - | W0 |
| PALRAIL-IME411 | pal_rail_rows.sh | 226 | asserting | - | N0 |
| PALRAIL-IME411 | pal_rail_rows.sh | 230 | asserting | - | N0 |
| PALRAIL-IME411 | pal_rail_rows.sh | 233 | asserting | - | N0 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 216 | asserting | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 219 | manual | - | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 222 | asserting | - | - |
| PANEL-ENTRY | r11a_hunk_rows.sh | 167 | asserting | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 183 | asserting | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 185 | manual | - | - |
| PANEL-ROUTE | r11a_hunk_rows.sh | 187 | asserting | - | - |
| PANEL-STAGE | r11a_hunk_rows.sh | 193 | asserting | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1582 | asserting | - | - |
| PTY0 | pty_rows.sh | 113 | asserting | - | - |
| PTY0a | pty_rows.sh | 134 | manual | - | HN |
| PTY0a-hw | pty_rows.sh | 137 | manual | - | HN |
| PTY0b | pty_rows.sh | 154 | asserting | - | - |
| PTY0b | pty_rows.sh | 156 | manual | - | - |
| PTY0f | pty_rows.sh | 130 | asserting | - | HN |
| PTY1 | pty_rows.sh | 162 | asserting | - | - |
| PTY1 | pty_rows.sh | 163 | manual | - | - |
| PTY10 | pty_rows.sh | 247 | manual | - | - |
| PTY11-CLOSE | pty_rows.sh | 254 | asserting | - | - |
| PTY11-REOPEN | pty_rows.sh | 257 | asserting | - | - |
| PTY12-EXPLORER | pty_rows.sh | 290 | manual | - | - |
| PTY12-GIT | pty_rows.sh | 272 | asserting | - | - |
| PTY12-KEEP | pty_rows.sh | 294 | manual | - | - |
| PTY12-PALETTE | pty_rows.sh | 267 | asserting | - | - |
| PTY12-SETTINGS | pty_rows.sh | 275 | asserting | - | - |
| PTY2 | pty_rows.sh | 170 | asserting | - | - |
| PTY2 | pty_rows.sh | 171 | manual | - | - |
| PTY5 | pty_rows.sh | 191 | asserting | - | - |
| PTY5 | pty_rows.sh | 192 | manual | - | - |
| PTY6 | pty_rows.sh | 204 | manual | - | - |
| PTY6 | pty_rows.sh | 207 | asserting | - | - |
| PTY6 | pty_rows.sh | 208 | manual | - | - |
| PTY6 | pty_rows.sh | 210 | manual | - | - |
| PTY6 | pty_rows.sh | 212 | manual | - | - |
| PTY8 | pty_rows.sh | 235 | manual | - | - |
| PTY8 | pty_rows.sh | 237 | asserting | - | - |
| PTY8 | pty_rows.sh | 239 | manual | - | - |
| PTY8 | pty_rows.sh | 241 | manual | - | - |
| PTY9 | pty_rows.sh | 246 | asserting | - | - |
| PY0 | python_lsp_rows.sh | 408 | asserting | - | - |
| PY1 | python_lsp_rows.sh | 417 | asserting | - | - |
| PY2 | python_lsp_rows.sh | 431 | asserting | - | - |
| PY2 | python_lsp_rows.sh | 434 | asserting | - | - |
| PY2N | python_lsp_rows.sh | 468 | asserting | - | - |
| PY2N | python_lsp_rows.sh | 471 | asserting | - | - |
| PY3 | python_lsp_rows.sh | 487 | asserting | - | - |
| PY3 | python_lsp_rows.sh | 490 | asserting | - | - |
| PY4 | python_lsp_rows.sh | 501 | asserting | - | - |
| PY4C | python_lsp_rows.sh | 512 | asserting | - | - |
| PY5 | python_lsp_rows.sh | 522 | asserting | - | - |
| PY6 | python_lsp_rows.sh | 531 | asserting | - | - |
| PY6C | python_lsp_rows.sh | 548 | asserting | - | - |
| PY6C | python_lsp_selftest.sh | 148 | asserting | - | - |
| PY6C | python_lsp_selftest.sh | 152 | asserting | - | - |
| PY7 | python_lsp_rows.sh | 557 | asserting | - | - |
| PYCTL | python_lsp_rows.sh | 566 | control | - | LSP_OFF |
| QP1 | qa_touch.sh | 735 | asserting | - | - |
| R-ARM | qa_release.sh | 94 | asserting | - | - |
| R-ARM1 | qa_release.sh | 87 | asserting | - | - |
| R-ARM1 | qa_release.sh | 87 | asserting | - | - |
| R-ARM1b | qa_release.sh | 88 | asserting | - | - |
| R-ARM1b | qa_release.sh | 88 | asserting | - | - |
| R-ARM2 | qa_release.sh | 90 | asserting | - | - |
| R-ARM2 | qa_release.sh | 90 | asserting | - | - |
| R-ENC | restore_enc_rows.sh | 223 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 225 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 227 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 248 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 250 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 252 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 254 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 262 | manual | - | - |
| R-ENC | restore_enc_rows.sh | 264 | asserting | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 422 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 427 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 433 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 436 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 455 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 458 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 461 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 464 | manual | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 488 | manual | - | CSMARK (proximity) |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 492 | manual | - | CSMARK (proximity) |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 494 | asserting | - | CSMARK (proximity) |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 354 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 357 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 360 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 363 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 366 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 369 | asserting | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 372 | manual | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 375 | asserting | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 379 | manual | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 308 | manual | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 317 | manual | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 320 | manual | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 323 | asserting | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 391 | manual | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 398 | asserting | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 401 | manual | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 279 | manual | - | RS |
| R-ENC-STATUS | restore_enc_rows.sh | 281 | manual | - | RS (proximity) |
| R-ENC-STATUS | restore_enc_rows.sh | 283 | asserting | - | RS (proximity) |
| R-FRESH | qa_release.sh | 44 | asserting | - | FRESH_OK |
| R-FRESH | qa_release.sh | 49 | asserting | - | FRESH_OK (proximity) |
| R-FRESH | qa_release.sh | 49 | asserting | - | FRESH_OK (proximity) |
| R-REL1 | qa_release.sh | 78 | asserting | - | - |
| R-REL1 | qa_release.sh | 82 | asserting | - | - |
| R-REL2 | qa_release.sh | 79 | asserting | - | - |
| R-REL2 | qa_release.sh | 79 | asserting | - | - |
| R-REL3 | qa_release.sh | 80 | asserting | - | - |
| R-REL3 | qa_release.sh | 80 | asserting | - | - |
| R-UPG1 | qa_release.sh | 67 | asserting | - | FRESH_OK (proximity) |
| R-UPG1 | qa_release.sh | 67 | asserting | - | FRESH_OK (proximity) |
| R-UPG1 | qa_release.sh | 71 | asserting | - | - |
| R-UPG1 | qa_release.sh | 73 | asserting | - | - |
| R-UPG2 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) |
| R-UPG2 | qa_release.sh | 68 | asserting | - | FRESH_OK (proximity) |
| R-UPG3 | qa_release.sh | 69 | asserting | - | - |
| R-UPG3 | qa_release.sh | 69 | asserting | - | - |
| R01-SAF-12MB | run_f01_f22.sh | 1558 | asserting | - | - |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1564 | manual | - | - |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1566 | manual | - | - |
| R01-SAF-2MB | run_f01_f22.sh | 1538 | asserting | - | - |
| R01-SAF-OPEN | run_f01_f22.sh | 1477 | asserting | - | - |
| R01-SAF-OPEN | run_f01_f22.sh | 1479 | asserting | - | - |
| R01-SAF-OPEN | run_f01_f22.sh | 1481 | manual | - | - |
| R01B-FIND | run_f01_f22.sh | 2039 | manual | - | FBF (proximity) |
| R01B-FIND | run_f01_f22.sh | 2041 | asserting | - | VFLN |
| R01B-FIND-ANSWER | run_f01_f22.sh | 1995 | manual | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2010 | manual | - | ANRC0 |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2015 | asserting | - | ANRC0 |
| R01B-FIND-FLOOR | run_f01_f22.sh | 1996 | manual | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2013 | manual | - | ANRC0 |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2020 | asserting | - | FBF |
| R01B-GOTO | run_f01_f22.sh | 1948 | manual | - | OFP (proximity) |
| R01B-GOTO | run_f01_f22.sh | 1950 | manual | - | OFP (proximity) |
| R01B-MODE | run_f01_f22.sh | 1955 | asserting | - | - |
| R01B-REFUSED | run_f01_f22.sh | 2083 | manual | - | - |
| R01B-REFUSED | run_f01_f22.sh | 2085 | manual | - | RO1 |
| R01B-REFUSED | run_f01_f22.sh | 2087 | asserting | - | RFCH |
| R01B-SCROLL | run_f01_f22.sh | 1973 | manual | - | - |
| R01B-SCROLL | run_f01_f22.sh | 1979 | manual | - | - |
| R01B-TAIL | run_f01_f22.sh | 2051 | manual | - | VFLN (proximity) |
| R01B-TAIL | run_f01_f22.sh | 2053 | asserting | - | VFLN (proximity) |
| R01B-TRUNC | run_f01_f22.sh | 1960 | manual | - | - |
| R01B-TRUNC | run_f01_f22.sh | 1962 | asserting | - | - |
| R01a | run_f01_f22.sh | 1595 | asserting | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 269 | asserting | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 277 | asserting | - | - |
| R03-EXPAND | r03_tab_rows.sh | 234 | asserting | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 223 | asserting | - | - |
| R04 | run_f01_f22.sh | 1620 | asserting | - | - |
| R05-CLOSE | run_f01_f22.sh | 1201 | asserting | - | - |
| R05-COPYMODE | run_f01_f22.sh | 1199 | asserting | - | - |
| R05-CTRLC | run_f01_f22.sh | 1219 | control | - | - |
| R05-CTRLC | run_f01_f22.sh | 1221 | manual | - | - |
| R05-CTRLC | run_f01_f22.sh | 1241 | control | - | - |
| R05-CTRLC | run_f01_f22.sh | 1243 | manual | - | - |
| R05-CTRLC | run_f01_f22.sh | 1245 | control | - | - |
| R05-SECOND | run_f01_f22.sh | 1195 | asserting | - | - |
| R05-SEL | r05_copy_rows.sh | 113 | manual | - | - |
| R05-SEL | r05_copy_rows.sh | 123 | asserting | - | - |
| R05-SWITCH | run_f01_f22.sh | 1197 | asserting | - | - |
| R06-CARET | caret_rows.sh | 1131 | manual | - | EP (proximity) |
| R06-CARET | caret_rows.sh | 1134 | manual | - | EP (proximity) |
| R06-CARET | caret_rows.sh | 1137 | manual | - | EP (proximity) |
| R06-CARET | caret_rows.sh | 1157 | asserting | - | - |
| R06-CARET-PANES | caret_rows.sh | 901 | manual | - | - |
| R06-CARET-PANES | caret_rows.sh | 924 | manual | - | - |
| R06-CARET-PANES | caret_rows.sh | 926 | asserting | - | - |
| R06-CARET-PANES | caret_rows.sh | 928 | asserting | - | - |
| R06-CARET-PANES-CTL | caret_rows.sh | 931 | control | - | - |
| R06-CLOSE-PANE | caret_rows.sh | 955 | manual | - | - |
| R06-CLOSE-PANE | caret_rows.sh | 957 | asserting | - | TC1 |
| R06-CLOSE-PANE | caret_rows.sh | 959 | asserting | - | TC1 |
| R06-CURSOR | caret_rows.sh | 870 | manual | - | - |
| R06-CURSOR | caret_rows.sh | 877 | asserting | - | - |
| R06-CURSOR | caret_rows.sh | 879 | asserting | - | - |
| R06-CURSOR-CTL | caret_rows.sh | 881 | control | - | - |
| R06-FOCUS | r06_focus_rows.sh | 139 | manual | - | - |
| R06-FOCUS | r06_focus_rows.sh | 142 | asserting | - | - |
| R06-RESET-CTL | caret_rows.sh | 842 | control | - | EDZ (proximity) |
| R06-ROTATE | caret_rows.sh | 984 | manual | - | - |
| R06-ROTATE | caret_rows.sh | 986 | manual | - | - |
| R06-ROTATE | caret_rows.sh | 988 | asserting | - | - |
| R06-ROTATE | caret_rows.sh | 990 | asserting | - | - |
| R06-ROTATE | caret_rows.sh | 992 | asserting | - | - |
| R06-ROTATE-CTL | caret_rows.sh | 994 | control | - | - |
| R06-SPLIT-MIRROR | caret_rows.sh | 825 | manual | - | - |
| R06-SPLIT-MIRROR | caret_rows.sh | 827 | manual | - | - |
| R06-SPLIT-MIRROR | caret_rows.sh | 829 | manual | - | EDZ |
| R06-SPLIT-MIRROR | caret_rows.sh | 831 | manual | - | EDZ (proximity) |
| R06-SPLIT-MIRROR | caret_rows.sh | 833 | manual | - | EDZ (proximity) |
| R06-SPLIT-MIRROR | caret_rows.sh | 835 | manual | - | EDZ (proximity) |
| R06-SPLIT-MIRROR | caret_rows.sh | 837 | asserting | - | EDZ (proximity) |
| R06-SPLIT-MIRROR | caret_rows.sh | 839 | asserting | - | EDZ (proximity) |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 841 | control | - | EDZ (proximity) |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1181 | manual | - | - |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1183 | manual | - | - |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1185 | manual | - | - |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1187 | asserting | - | - |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1189 | asserting | - | - |
| R06-TERMINAL | caret_rows.sh | 1022 | asserting | - | - |
| R06-TERMINAL | caret_rows.sh | 1037 | asserting | - | - |
| R06-TERMINAL | caret_rows.sh | 1039 | manual | - | - |
| R06-TERMINAL | caret_rows.sh | 1041 | asserting | - | - |
| R06-TOGGLE-RAPID | caret_rows.sh | 1002 | manual | - | - |
| R06-TOGGLE-RAPID | caret_rows.sh | 1004 | asserting | - | - |
| R06-TOGGLE-RAPID | caret_rows.sh | 1006 | asserting | - | - |
| R06-TOGGLE-RAPID | caret_rows.sh | 1008 | asserting | - | - |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1176 | asserting | - | - |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1132 | manual | - | EP (proximity) |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1135 | manual | - | EP (proximity) |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1138 | manual | - | EP (proximity) |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1152 | asserting | - | - |
| R06-TYPE-LEFT | caret_rows.sh | 1168 | manual | - | - |
| R06-TYPE-LEFT | caret_rows.sh | 1170 | asserting | - | - |
| R06-TYPE-LEFT | caret_rows.sh | 1172 | asserting | - | - |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1174 | control | - | - |
| R06-TYPE-RIGHT | caret_rows.sh | 1160 | manual | - | - |
| R06-TYPE-RIGHT | caret_rows.sh | 1162 | asserting | - | - |
| R06-TYPE-RIGHT | caret_rows.sh | 1164 | asserting | - | - |
| R06-TYPED-CTL | caret_rows.sh | 843 | control | - | EDZ (proximity) |
| R06-UNDO | caret_rows.sh | 942 | manual | - | - |
| R06-UNDO | caret_rows.sh | 944 | manual | - | - |
| R06-UNDO | caret_rows.sh | 946 | asserting | - | - |
| R06-UNDO-CTL | caret_rows.sh | 948 | control | - | - |
| R07-BACKSPACE | run_f01_f22.sh | 1681 | asserting | - | PG |
| R07-CTRL-D | run_f01_f22.sh | 1691 | control | - | - |
| R07-CTRL-D-UNDO | run_f01_f22.sh | 1693 | control | - | - |
| R07-ESC | run_f01_f22.sh | 1688 | asserting | - | PG |
| R07-MULTI-TYPE | run_f01_f22.sh | 1676 | asserting | - | PG |
| R07-MULTI-UNDO | run_f01_f22.sh | 1678 | asserting | - | PG |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2277 | control | - | - |
| R08-KEYBINDINGS | run_f01_f22.sh | 2281 | asserting | - | - |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2286 | asserting | - | - |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2299 | asserting | - | R8NB |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2301 | manual | - | R8NB (proximity) |
| R08-RESTORED | run_f01_f22.sh | 2310 | asserting | - | R8RB |
| R08-RESTORED | run_f01_f22.sh | 2312 | manual | - | R8RB (proximity) |
| R08-USER-BINDING | run_f01_f22.sh | 2288 | asserting | - | - |
| R09-REPLACE | run_f01_f22.sh | 2268 | asserting | - | - |
| R09-UNDO | run_f01_f22.sh | 2270 | asserting | - | - |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 291 | control | - | - |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 232 | control | - | - |
| R11A-DISCARD | r11a_hunk_rows.sh | 249 | asserting | - | - |
| R11A-KEY | r11a_hunk_rows.sh | 144 | asserting | - | - |
| R11A-PALETTE | r11a_hunk_rows.sh | 289 | asserting | - | - |
| R11A-PANEL | r11a_hunk_rows.sh | 230 | asserting | - | - |
| R11A-SSH | r11a_hunk_rows.sh | 149 | asserting | - | - |
| R12-COMP | r12_rows.sh | 376 | asserting | - | F1 (proximity) |
| R12-DEF | r12_rows.sh | 349 | asserting | - | - |
| R12-DIAG | r12_rows.sh | 329 | asserting | - | R_CALL (proximity) |
| R12-FORMAT | r12_rows.sh | 363 | asserting | - | F1 |
| R12-GO-DEF | r12_rows.sh | 399 | asserting | - | - |
| R12-GO-DIAG | r12_rows.sh | 391 | asserting | - | - |
| R12-HOVER | r12_rows.sh | 341 | asserting | - | R_CALL (proximity) |
| R12-KT-CTL | r12_kotlin_rows.sh | 120 | control | - | - |
| R12-KT-CTL | r12_kotlin_rows.sh | 122 | control | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 213 | manual | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 215 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 218 | manual | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 223 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 226 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 227 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 228 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 229 | asserting | - | - |
| R12-KT-DEF | r12_kotlin_rows.sh | 230 | manual | - | - |
| R12-KT-DIAG | r12_kotlin_rows.sh | 246 | manual | - | - |
| R12-KT-DIAG | r12_kotlin_rows.sh | 248 | asserting | - | - |
| R12-KT-DIAG | r12_kotlin_rows.sh | 250 | manual | - | - |
| R12-KT-DIAG | r12_kotlin_rows.sh | 252 | asserting | - | - |
| R12-KT-DIAG | r12_kotlin_rows.sh | 254 | asserting | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 153 | manual | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 157 | asserting | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 159 | asserting | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 167 | asserting | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 185 | manual | - | - |
| R12-KT-PRE | r12_kotlin_rows.sh | 188 | asserting | - | - |
| R12-OUTLINE | r12_rows.sh | 301 | asserting | - | - |
| R12-RENAME | r12_rows.sh | 317 | asserting | - | R_CALL |
| R12INSTALL | r12_rows.sh | 283 | asserting | - | - |
| R12PRE | r12_rows.sh | 282 | asserting | - | - |
| R15-FIXTURE | tablet_rows.sh | 117 | asserting | - | - |
| R15-LAYOUT-LINE | tablet_rows.sh | 139 | asserting | - | ANY |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 210 | asserting | - | OFF |
| R15MENU-411-VIS | tablet_rows.sh | 211 | manual | - | OFF |
| R15MENU-LAND-ROW | tablet_rows.sh | 193 | asserting | - | CW |
| R15MENU-LAND-VIS | tablet_rows.sh | 194 | manual | - | CW |
| R15SHORT-ALIVE | tablet_rows.sh | 165 | asserting | - | - |
| R15SHORT-LAYOUT | tablet_rows.sh | 166 | manual | - | - |
| R15SHORT-LINE | tablet_rows.sh | 163 | asserting | - | ANY |
| R15SHORT-SPLIT | tablet_rows.sh | 164 | asserting | - | - |
| R15TAB-ALIVE | tablet_rows.sh | 142 | asserting | - | ANY |
| R15TAB-DOCK | tablet_rows.sh | 140 | asserting | - | ANY |
| R15TAB-LAYOUT | tablet_rows.sh | 143 | manual | - | ANY |
| R15TAB-RESTORE | tablet_rows.sh | 201 | asserting | - | CW |
| R15TAB-SPLIT | tablet_rows.sh | 141 | asserting | - | ANY |
| R15a-ARABIC-CARET | r15a_rows.sh | 129 | asserting | - | - |
| R15a-ARABIC-WRAP | r15a_rows.sh | 126 | asserting | - | - |
| R15a-BACK | r15a_rows.sh | 119 | manual | - | - |
| R15a-COLD | r15a_rows.sh | 104 | asserting | - | - |
| R15a-PYSTATUS | r15a_rows.sh | 116 | asserting | - | - |
| R15a-REOPEN | r15a_rows.sh | 112 | asserting | - | - |
| R15a-SPLIT | r15a_rows.sh | 142 | manual | - | - |
| R15a-VIEW-FILE | r15a_rows.sh | 98 | asserting | - | - |
| R15a-VIEW-TEXT | r15a_rows.sh | 96 | asserting | - | - |
| R15a-WARM | r15a_rows.sh | 108 | asserting | - | - |
| R15a-WIDTH | r15a_rows.sh | 137 | asserting | - | - |
| R16a-COLD-MEDIAN | r16_rows.sh | 114 | asserting | - | - |
| R16a-COLD-STATUSBAR | r16_rows.sh | 118 | asserting | - | - |
| R16a-QUICKOPEN | r16_rows.sh | 186 | asserting | - | HIT |
| R16a-QUICKOPEN-100 | r16_rows.sh | 190 | manual | - | HIT |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 187 | control | - | HIT |
| R16a-SOAK | r16_rows.sh | 286 | asserting | - | P0 |
| R16a-THEME-CYCLE | r16_rows.sh | 257 | manual | - | - |
| R16a-THEME-CYCLE | r16_rows.sh | 259 | asserting | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 266 | manual | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 268 | asserting | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 270 | asserting | - | - |
| R16a-THEME-SURVIVE | r16_rows.sh | 272 | asserting | - | - |
| R16a-TREE-5000 | r16_rows.sh | 158 | manual | - | - |
| R16a-TREE-5000 | r16_rows.sh | 160 | asserting | - | - |
| R16a-TREE-5000-CTL | r16_rows.sh | 162 | control | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 236 | manual | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 238 | asserting | - | - |
| R16a-TREE-SCROLL | r16_rows.sh | 241 | asserting | - | - |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 243 | control | - | - |
| RESULT | preview_scale.sh | 67 | asserting | - | - |
| RESULT | preview_scale.sh | 219 | asserting | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - |
| ROWHEIGHT | diff_frames.sh | 304 | asserting | - | - |
| RT-MC | split_rows.sh | 203 | asserting | - | - |
| RT-MC-LTR | split_rows.sh | 213 | asserting | - | - |
| RT5 | qa_features.sh | 160 | asserting | - | - |
| RT6 | qa_features.sh | 163 | asserting | - | - |
| SB1 | qa_touch.sh | 769 | asserting | - | AB3R |
| SB2 | qa_touch.sh | 773 | asserting | - | SB1H |
| SET1 | qa_touch.sh | 655 | asserting | - | NAV2NODES (proximity) |
| SET2 | qa_touch.sh | 660 | asserting | - | - |
| SET3 | qa_touch.sh | 667 | asserting | - | - |
| SET3 | qa_touch.sh | 669 | manual | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 673 | manual | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 675 | asserting | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 677 | asserting | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 679 | asserting | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 681 | manual | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 683 | manual | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 685 | asserting | - | NZQ (proximity) |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 691 | control | - | NZQ (proximity) |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 539 | manual | - | PZQ (proximity) |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 541 | asserting | - | PZQ (proximity) |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 546 | control | - | PZQ (proximity) |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 491 | manual | - | ZQT (proximity) |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 493 | asserting | - | ZQT (proximity) |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 401 | manual | - | DROP (proximity) |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 403 | manual | - | DROP (proximity) |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 405 | manual | - | TSET |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 407 | asserting | - | TSET (proximity) |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 411 | manual | - | TSET (proximity) |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 413 | manual | - | TSET (proximity) |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 732 | manual | - | PR (proximity) |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 734 | asserting | - | PR (proximity) |
| SH-1-key | split_rows.sh | 336 | manual | - | - |
| SH-1-ssh | split_rows.sh | 333 | asserting | - | - |
| SH-2 | split_rows.sh | 330 | asserting | - | - |
| SHIM | split_rows.sh | 323 | asserting | - | - |
| SP1 | split_rows.sh | 131 | asserting | - | - |
| SP10 | split_rows.sh | 239 | manual | - | - |
| SP11 | split_rows.sh | 167 | asserting | - | - |
| SP12 | split_rows.sh | 233 | asserting | - | - |
| SP12pre | split_rows.sh | 226 | asserting | - | - |
| SP13 | split_rows.sh | 163 | asserting | - | - |
| SP14 | fold_mc_rows.sh | 144 | asserting | - | - |
| SP15 | fold_mc_rows.sh | 148 | asserting | - | - |
| SP16 | split_rows.sh | 316 | manual | - | - |
| SP2 | split_rows.sh | 135 | asserting | - | - |
| SP3 | split_rows.sh | 139 | manual | - | - |
| SP4 | split_rows.sh | 141 | manual | - | - |
| SP4b | split_rows.sh | 155 | manual | - | - |
| SP5 | split_rows.sh | 144 | asserting | - | - |
| SP6 | split_rows.sh | 148 | asserting | - | - |
| SP8 | split_rows.sh | 159 | asserting | - | - |
| SP9 | split_rows.sh | 171 | manual | - | - |
| SPISO | split_rows.sh | 152 | asserting | - | - |
| SPLIT-FOLD-14 | split_rows.sh | 179 | asserting | - | - |
| SPLIT-FOLD-15 | split_rows.sh | 183 | asserting | - | - |
| T03-COLLIDE | tree_rows.sh | 117 | asserting | - | OPKG |
| T03-COPY | tree_rows.sh | 141 | asserting | - | - |
| T03-DEL | tree_rows.sh | 157 | asserting | - | - |
| T03-DELCANCEL | tree_rows.sh | 173 | asserting | - | - |
| T03-DELDIR | tree_rows.sh | 165 | asserting | - | - |
| T03-NEW | tree_rows.sh | 108 | asserting | - | OPKG |
| T03-NEWFOLDER | tree_rows.sh | 125 | asserting | - | - |
| T03-OPEN | tree_rows.sh | 90 | manual | - | - |
| T03-OPEN | tree_rows.sh | 95 | asserting | - | OPKG |
| T03-RECENT | tree_rows.sh | 182 | asserting | - | - |
| T03-REFRESH | tree_rows.sh | 148 | asserting | - | - |
| T03-RENAME | tree_rows.sh | 134 | asserting | - | - |
| T03-VISUAL | tree_rows.sh | 183 | manual | - | - |
| T04-COLLIDE | r04_rows.sh | 134 | asserting | - | - |
| T04-DEL | r04_rows.sh | 169 | asserting | - | - |
| T04-DELCANCEL | r04_rows.sh | 193 | asserting | - | - |
| T04-DELDIR | r04_rows.sh | 177 | asserting | - | - |
| T04-EXPAND | r04_rows.sh | 148 | asserting | - | - |
| T04-NEW | r04_rows.sh | 124 | asserting | - | - |
| T04-NEWFOLDER | r04_rows.sh | 142 | asserting | - | - |
| T04-OPEN | r04_rows.sh | 109 | manual | - | - |
| T04-OPEN | r04_rows.sh | 112 | asserting | - | - |
| T04-REFRESH | r04_rows.sh | 185 | asserting | - | - |
| T04-RENAME | r04_rows.sh | 157 | asserting | - | - |
| T04-TREEFOCUS | r04_rows.sh | 167 | asserting | - | - |
| T04-VISUAL | r04_rows.sh | 196 | manual | - | - |
| TA1 | qa_touch.sh | 406 | asserting | - | - |
| TA2 | qa_touch.sh | 410 | asserting | - | - |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2363 | asserting | - | P5 (proximity) |
| TABS-NINTH | run_f01_f22.sh | 2329 | manual | - | TREE_ROW |
| TABS-NINTH | run_f01_f22.sh | 2359 | manual | - | P5 |
| TABS-NINTH | run_f01_f22.sh | 2359 | asserting | - | P5 |
| TABX1 | qa_touch.sh | 385 | asserting | - | N1D |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 158 | manual | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 160 | control | - | - |
| TERM-FS-READ | term_probe_rows.sh | 142 | asserting | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 149 | manual | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 150 | asserting | - | - |
| TERMCHORD-CTRL | term_chords_rows.sh | 64 | control | - | - |
| TERMCHORD-E | term_chords_rows.sh | 93 | manual | - | SZ |
| TERMCHORD-G | term_chords_rows.sh | 81 | asserting | - | SZ |
| TERMCHORD-P | term_chords_rows.sh | 73 | asserting | - | SZ |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 87 | asserting | - | SZ |
| TERMRESIZE1 | qa_touch.sh | 430 | manual | - | - |
| TERMRESIZE1 | qa_touch.sh | 432 | asserting | - | - |
| TERMRESIZE1-CTL | qa_touch.sh | 434 | control | - | - |
| TREE | run_f01_f22.sh | 2330 | manual | - | TREE_ROW |
| TREE | run_f01_f22.sh | 2360 | asserting | - | P5 |
| TS-COMPLETE | ts_rows.sh | 185 | manual | - | - |
| TS-COMPLETE | ts_rows.sh | 187 | asserting | - | RHIT |
| TS-COMPLETE | ts_rows.sh | 189 | asserting | - | RHIT (proximity) |
| TS-COMPLETE-FAST | ts_rows.sh | 152 | asserting | - | - |
| TS-DIAG | ts_rows.sh | 123 | asserting | - | - |
| TS-HOVER | ts_rows.sh | 130 | asserting | - | - |
| TS-INSTALL | accept_rows.sh | 128 | asserting | - | - |
| TS-INSTALL | ts_rows.sh | 114 | asserting | - | - |
| TS-RESTART | ts_rows.sh | 200 | asserting | - | RHIT (proximity) |
| TS-RESTART-COMPLETE | ts_rows.sh | 205 | asserting | - | RHIT (proximity) |
| TSPRE | accept_rows.sh | 120 | asserting | - | - |
| TSPRE | ts_rows.sh | 106 | asserting | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 150 | asserting | - | - |
| TSS-FILE | ts_settings_popup.sh | 156 | asserting | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 112 | asserting | - | - |
| TSS-PRE | ts_settings_popup.sh | 104 | asserting | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 119 | asserting | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 158 | asserting | - | - |
| TT0 | qa_touch.sh | 439 | asserting | - | - |
| TT1 | qa_touch.sh | 442 | asserting | - | B1 |
| TT1b | qa_touch.sh | 446 | asserting | - | B1 |
| TT2 | qa_touch.sh | 453 | manual | - | B2P |
| TT2 | qa_touch.sh | 454 | asserting | - | B2 |
| TT3 | qa_touch.sh | 457 | asserting | - | B2 |
| TT4 | qa_touch.sh | 468 | asserting | - | B2 (proximity) |
| TT5 | qa_touch.sh | 470 | asserting | - | B2 (proximity) |
| TT6 | qa_touch.sh | 474 | asserting | - | B6 |
| TV0 | qa_touch.sh | 295 | asserting | - | - |
| TV1 | qa_touch.sh | 300 | asserting | - | LAUNCHED |
| TV1 | qa_touch.sh | 301 | manual | - | LAUNCHED |
| TV1 | qa_touch.sh | 302 | asserting | - | TAP_SENT |
| TV1d | qa_touch.sh | 356 | asserting | - | TAP_SENT (proximity) |
| TV2 | qa_touch.sh | 323 | asserting | - | CHOOSER_STUCK |
| TV2 | qa_touch.sh | 324 | manual | - | LAUNCHED |
| TV2 | qa_touch.sh | 325 | asserting | - | TAP_SENT |
| TV3 | qa_touch.sh | 330 | asserting | - | TAP_SENT |
| TV3 | qa_touch.sh | 331 | manual | - | LAUNCHED |
| TV3 | qa_touch.sh | 332 | asserting | - | TAP_SENT |
| TV3d | qa_touch.sh | 366 | asserting | - | N1D |
| TV4 | qa_touch.sh | 348 | manual | - | TAP_SENT (proximity) |
| TV4 | qa_touch.sh | 349 | manual | - | TAP_SENT (proximity) |
| TV5 | qa_touch.sh | 315 | manual | - | LAUNCHED |
| TV5 | qa_touch.sh | 316 | asserting | - | CHOOSER_STUCK |
| TV5 | qa_touch.sh | 317 | asserting | - | CHOOSER_STUCK |
| TV5d | qa_touch.sh | 362 | manual | - | N1D |
| TV5d | qa_touch.sh | 363 | asserting | - | N1D |
| TXT-OPEN | term_text_rows.sh | 231 | asserting | - | - |
| TXT-OPEN | term_text_rows.sh | 232 | asserting | - | - |
| TXT-OPEN | term_text_selftest.sh | 84 | asserting | - | - |
| TXT-OPEN | term_text_selftest.sh | 106 | asserting | - | - |
| TXT-OPEN | term_text_selftest.sh | 108 | asserting | - | - |
| TXT-ROUTE | term_text_rows.sh | 252 | asserting | - | - |
| TXT-ROUTE | term_text_rows.sh | 253 | manual | - | - |
| TXT-ROUTE | term_text_rows.sh | 254 | asserting | - | - |
| TXT-ROUTE | term_text_selftest.sh | 84 | asserting | - | - |
| TXT-ROUTE | term_text_selftest.sh | 98 | asserting | - | - |
| TXT0 | term_text_rows.sh | 263 | asserting | - | - |
| TXT0 | term_text_selftest.sh | 106 | asserting | - | - |
| TXT0 | term_text_selftest.sh | 108 | asserting | - | - |
| TXT0 | term_text_selftest.sh | 112 | asserting | - | - |
| TXT1 | term_text_rows.sh | 271 | asserting | - | - |
| TXT2 | term_text_rows.sh | 278 | asserting | - | - |
| TXT3 | term_text_rows.sh | 291 | asserting | - | - |
| TXT3 | term_text_selftest.sh | 95 | asserting | - | - |
| TXT4 | term_text_rows.sh | 355 | asserting | - | - |
| TXT4 | term_text_rows.sh | 361 | asserting | - | - |
| TXT4 | term_text_selftest.sh | 90 | asserting | - | - |
| TXT4 | term_text_selftest.sh | 110 | asserting | - | - |
| TXT5 | term_text_rows.sh | 304 | manual | - | - |
| TXT5 | term_text_rows.sh | 305 | asserting | - | - |
| UX1-BINARY | ux1_rows.sh | 155 | manual | - | U2 (proximity) |
| UX1-LINK | ux1_rows.sh | 158 | manual | - | U2 (proximity) |
| UX1-MENU | ux1_rows.sh | 115 | manual | - | MG |
| UX1-MENU-BAR | ux1_rows.sh | 114 | asserting | - | MG |
| UX1-SETTINGS | ux1_rows.sh | 119 | manual | - | MG |
| UX1-WELCOME | ux1_rows.sh | 134 | asserting | - | T3 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 141 | asserting | - | U2 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 143 | manual | - | U2 |
| UX1-WELCOME2 | ux1_rows.sh | 148 | manual | - | U2 (proximity) |
| UX2-CHROME | ux2_rows.sh | 195 | asserting | - | - |
| UX2-CLIPARROW | ux2_rows.sh | 215 | manual | - | - |
| UX2-EXITS | ux2_rows.sh | 142 | asserting | - | - |
| UX2-KBSHIFT | ux2_rows.sh | 182 | asserting | - | MOPEN (proximity) |
| UX2-MENUSCROLL | ux2_rows.sh | 158 | asserting | - | MOPEN |
| UX2-MENUSCROLL | ux2_rows.sh | 160 | manual | - | MOPEN |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 156 | asserting | - | MOPEN |
| UX2-SETTINGS | ux2_rows.sh | 220 | manual | - | - |
| W01-NODES | gate_walk.sh | 106 | asserting | - | - |
| W02-NODES | gate_walk.sh | 109 | asserting | - | - |
| W03-NODES | gate_walk.sh | 112 | asserting | - | - |
| W04-NODES | gate_walk.sh | 115 | asserting | - | - |
| W05-NODES | gate_walk.sh | 127 | asserting | - | - |
| W06-NODES | gate_walk.sh | 131 | asserting | - | - |
| W07-NODES | gate_walk.sh | 134 | asserting | - | - |
| W08-SETTINGS-CLOSED | gate_walk.sh | 140 | asserting | - | - |
| W08-THEME-PIXELS | gate_walk.sh | 138 | asserting | - | - |
| W10-BANNER-IME | gate_walk.sh | 149 | asserting | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 157 | manual | - | - |
| W10-PTY-NONEWLINE | gate_walk.sh | 160 | asserting | - | - |
| W11-NODES | gate_walk.sh | 167 | asserting | - | - |
| W11-TERMINAL-CLOSED | gate_walk.sh | 163 | asserting | - | - |
| W12-ARABIC-SAVED | gate_walk.sh | 183 | asserting | - | ARN |
| W12-EDITOR-FOCUS | gate_walk.sh | 170 | asserting | - | - |
| W13-GAP-ROWS | gate_walk.sh | 269 | asserting | - | - |
| W13-GAP-ROWS | gate_walk.sh | 271 | asserting | - | - |
| W14-REGRESSION | gate_walk.sh | 257 | asserting | - | - |
| WEL1 | qa_touch.sh | 372 | asserting | - | N1D |
| WELCOME-TAB | r12_rows.sh | 96 | asserting | - | - |
| WELCOME-TAB | r12_rows.sh | 123 | asserting | - | BOOT_ROWS |
| WELCOME-TAB | r12_rows.sh | 125 | asserting | - | BOOT_ROWS |
| WELCOME-TAB | r12_rows.sh | 127 | asserting | - | BOOT_ROWS |
| WELROW1 | qa_touch.sh | 778 | asserting | - | SB1H |
