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

Counts, computed from the rows below: 661 carry a guard, 293 derived, 368 proximity (56%), and 19 of the proximity rows name the default the row does read. Of the derived rows, 60 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 1937 rows below, 1597 name a step, 7 say ambiguous with the rows that name the id and no step, 7 say CONFLICT, and 326 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 1132 | asserting | - | - | F03 |
| AB1 | qa_touch.sh | 1134 | manual | - | - | F03 |
| AB2 | qa_touch.sh | 1140 | asserting | - | AB2N | F03 |
| AB2 | qa_touch.sh | 1142 | manual | - | AB2N (proximity) | F03 |
| AB3 | qa_touch.sh | 1149 | asserting | - | AB3N | F03 |
| AB3 | qa_touch.sh | 1151 | manual | - | AB3N (proximity) | F03 |
| AB4 | qa_touch.sh | 1158 | asserting | - | AB3R | F03 |
| AB4 | qa_touch.sh | 1160 | manual | - | AB3R (proximity) | F03 |
| AB5 | qa_touch.sh | 1164 | asserting | - | AB3R (proximity) | F03 |
| ACCEPT-AL | accept_rows.sh | 227 | asserting | - | - | R02 |
| ACCEPT-CLEAN | accept_rows.sh | 177 | asserting | - | - | R02 |
| ACCEPT-ESC | accept_rows.sh | 199 | asserting | - | - | R02 |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 208 | asserting | - | - | R02 |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 141 | asserting | - | - | R02 |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 518 | asserting | - | FM1 | R02 |
| ACCEPT-FILE | accept_rows.sh | 293 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 299 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 301 | manual | - | - | R02 |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 319 | manual | - | - | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 218 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 220 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 242 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 244 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FUZZY | accept_rows.sh | 237 | asserting | - | - | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 200 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 202 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 298 | asserting | - | - | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 332 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 334 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 336 | asserting | - | IMEV_WINTOP | R02 |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 344 | asserting | - | G3 | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 286 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 288 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 290 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 183 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 191 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 193 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-MID | accept_rows.sh | 266 | asserting | - | - | R02 |
| ACCEPT-MID-OTHER | accept_rows.sh | 282 | asserting | - | - | R02 |
| ACCEPT-NEG | completion_ime_rows.sh | 208 | asserting | - | POPUP_OK (proximity) | F05 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 161 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 163 | manual | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 174 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 176 | manual | - | - | R02 |
| ACCEPT-PY | accept_rows.sh | 364 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 380 | manual | - | PYL2 (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 382 | asserting | - | PYL2 (proximity) | F05 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 398 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 400 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 403 | asserting | - | CKC | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 405 | manual | - | CKC (proximity) | R02 |
| ACCEPT-PY-OK | accept_rows.sh | 365 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 397 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 399 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 186 | manual | - | POPUP_OK | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 188 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 190 | asserting | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 391 | manual | - | - | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 393 | asserting | - | PY_J | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 464 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 467 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 470 | asserting | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 474 | asserting | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 476 | asserting | - | TPUB_J | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 465 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 468 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 471 | manual | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 479 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 481 | asserting | - | TKH | R02 |
| ACCEPT-PY-Z | accept_rows.sh | 366 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 410 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 412 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-RESTART | accept_rows.sh | 190 | asserting | - | - | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 424 | asserting | - | RP_POS_AFTER | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 429 | manual | - | RP_POS_AFTER (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 510 | asserting | - | FM1 | R02 |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 273 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 275 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 248 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 250 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 261 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 263 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 168 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 216 | asserting | - | - | R02 |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 236 | asserting | - | - | R02 |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 353 | asserting | - | FLOORPX | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 417 | asserting | - | TALLIDX (proximity) | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 419 | manual | - | TALLIDX (proximity) | R02 |
| ACCEPT-TAB | accept_rows.sh | 254 | asserting | - | - | R02 |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 151 | asserting | - | - | - |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 229 | asserting | - | POPUP_OK | R02 |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 231 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-Z | accept_rows.sh | 218 | asserting | - | - | R02 |
| ACCEPT-ZZ | accept_rows.sh | 246 | asserting | - | - | R02 |
| AF-FIRSTOPEN | r03_tab_rows.sh | 171 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 217 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2574 | manual | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2576 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2578 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2580 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2582 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2584 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 608 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 610 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 626 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 633 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 637 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 756 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 758 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 760 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 769 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2767 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2771 | manual | - | ANR_C (proximity) | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2773 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2775 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2785 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2787 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 67 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2814 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2818 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2828 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2830 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 358 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 379 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 380 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 381 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| APPLET-CORE | term_applets_rows.sh | 77 | asserting | - | - | F06 |
| APPLET-HASH | term_applets_rows.sh | 86 | asserting | - | - | F06 |
| APPLET-TEXT | term_applets_rows.sh | 81 | asserting | - | - | F06 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 227 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 203 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 208 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 212 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 147 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 236 | manual | - | ARS | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 233 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 237 | manual | - | ARS | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 321 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 323 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 341 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 343 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 345 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 330 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 332 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 235 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 237 | asserting | - | - | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 68 | manual | - | - | - |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 257 | asserting | - | CC2 | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 69 | manual | - | - | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 266 | asserting | - | CC2 | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 73 | manual | - | - | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 314 | asserting | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 71 | manual | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 285 | control | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 70 | manual | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 274 | asserting | - | CC2 | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 64 | manual | - | - | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 201 | asserting | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 72 | manual | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 304 | asserting | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 74 | manual | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 345 | asserting | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 66 | manual | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 226 | control | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 65 | manual | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 215 | control | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 67 | manual | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 232 | manual | - | - | - |
| BC0 | breadcrumb_rows.sh | 199 | manual | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 211 | asserting | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 217 | asserting | - | - | R13 |
| BC1 | breadcrumb_rows.sh | 174 | asserting | - | - | R13 |
| BC2 | breadcrumb_rows.sh | 179 | asserting | - | - | R13 |
| BC3 | breadcrumb_rows.sh | 184 | asserting | - | - | R13 |
| BC4 | breadcrumb_rows.sh | 189 | asserting | - | - | R13 |
| BC5 | breadcrumb_rows.sh | 224 | asserting | - | - | R13 |
| BCPRE | breadcrumb_rows.sh | 169 | asserting | - | - | R13 |
| BIG-CAP | bigfile_rows.sh | 637 | asserting | - | BIG_SIZE | R01a |
| BIG-CAP-GOTO | bigfile_rows.sh | 1049 | asserting | - | KENTER (proximity; the row reads BIG_SIZE) | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 889 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 796 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 813 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 818 | asserting | - | - | R01a |
| BOOT | preview_scale.sh | 201 | asserting | - | - | - |
| BOOT | r12_rows.sh | 130 | asserting | - | - | - |
| BOOT | r12_rows.sh | 158 | asserting | - | BOOT_ROWS (proximity) | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 302 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 335 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 316 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 224 | asserting | - | PRE | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 270 | manual | - | CH (proximity) | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 272 | asserting | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 289 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 293 | asserting | - | - | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 281 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 285 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 344 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 351 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 357 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 359 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 324 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 477 | asserting | - | ED00 (proximity; the row reads ANRROW) | F08 |
| CLOBBER-CTRL | clobber_rows.sh | 114 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 125 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 173 | control | - | - | F19 |
| CLOBBER-NOSAVE | clobber_rows.sh | 141 | asserting | - | - | F19 |
| CLOBBER-OPEN | clobber_rows.sh | 129 | asserting | - | - | F19 |
| CLOBBER-PUSH | clobber_rows.sh | 111 | asserting | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 156 | manual | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 167 | asserting | - | - | F19 |
| CLOSE1 | qa_touch.sh | 577 | asserting | - | - | F01 |
| COLD-TYPE-CTL | caret_rows.sh | 1180 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1188 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1182 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1184 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1186 | asserting | - | - | R06 |
| COPYCTL | r05_copy_rows.sh | 150 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 153 | manual | - | COPY_OFF (proximity) | - |
| CT-ALL | close_tabs_rows.sh | 143 | asserting | - | - | F01 |
| CT-ARM | close_tabs_rows.sh | 118 | asserting | - | - | F01 |
| CT-CLOSED | close_tabs_rows.sh | 131 | asserting | - | - | F01 |
| CT-OPEN | close_tabs_rows.sh | 102 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CT-OPEN | close_tabs_rows.sh | 107 | asserting | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CWD-AFTER | term_cwd_identity.sh | 256 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 205 | asserting | - | - | F12 |
| D01 | diff_frames.sh | 207 | asserting | - | - | F12 |
| D02 | diff_frames.sh | 211 | asserting | - | - | F12 |
| D03 | diff_frames.sh | 213 | asserting | - | - | F12 |
| D04 | diff_frames.sh | 224 | asserting | - | - | F12 |
| D05 | diff_frames.sh | 386 | asserting | - | - | F12 |
| D06 | diff_frames.sh | 391 | asserting | - | - | F12 |
| D06P | diff_frames.sh | 394 | asserting | - | - | F12 |
| D08 | diff_frames.sh | 402 | asserting | - | - | F12 |
| D09 | diff_frames.sh | 404 | asserting | - | - | F12 |
| D10 | diff_frames.sh | 406 | asserting | - | - | - |
| D11 | diff_frames.sh | 408 | asserting | - | - | - |
| D13 | diff_frames.sh | 410 | asserting | - | - | - |
| D14 | diff_frames.sh | 444 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 446 | asserting | - | DJFULL (proximity) | F12 |
| DBG-IMEUP | ime_dbg.sh | 109 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 119 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 114 | asserting | - | - | - |
| DBG0 | debug_rows.sh | 154 | manual | - | L1 (proximity) | R14 |
| DBG0 | debug_rows.sh | 208 | asserting | - | - | R14 |
| DBG1 | debug_rows.sh | 155 | manual | - | L1 (proximity) | R14 |
| DBG1 | debug_rows.sh | 386 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 389 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 434 | manual | - | - | R14 |
| DBG1 | debug_rows.sh | 435 | asserting | - | - | R14 |
| DBG1-CONTROL | debug_rows.sh | 156 | manual | - | DBG_EXPECT_RED | R14 |
| DBG1-CONTROL | debug_rows.sh | 387 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1-CONTROL | debug_rows.sh | 390 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG2 | debug_rows.sh | 157 | manual | - | DBG_EXPECT_RED | R14 |
| DBG2 | debug_rows.sh | 437 | manual | - | - | R14 |
| DBG2 | debug_rows.sh | 438 | asserting | - | - | R14 |
| DBG3 | debug_rows.sh | 158 | manual | - | DBG_EXPECT_RED | R14 |
| DBG3 | debug_rows.sh | 392 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 394 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 440 | manual | - | - | R14 |
| DBG3 | debug_rows.sh | 441 | asserting | - | - | R14 |
| DBG3-CONTROL | debug_rows.sh | 395 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 159 | manual | - | DBG_EXPECT_RED | R14 |
| DBG4 | debug_rows.sh | 399 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 402 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 444 | manual | - | - | R14 |
| DBG4 | debug_rows.sh | 447 | asserting | - | - | R14 |
| DBG4-CONTROL | debug_rows.sh | 403 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 160 | manual | - | DBG_EXPECT_RED | R14 |
| DBG5 | debug_rows.sh | 400 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 428 | asserting | - | - | R14 |
| DBG5 | debug_rows.sh | 445 | manual | - | - | R14 |
| DBG5 | debug_rows.sh | 460 | asserting | - | - | R14 |
| DBG5-CONTROL | debug_rows.sh | 429 | asserting | - | - | R14 |
| DBG6 | debug_rows.sh | 161 | manual | - | DBG_EXPECT_RED | R14 |
| DBG6 | debug_rows.sh | 405 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG6 | debug_rows.sh | 407 | asserting | - | DBG_EXPECT_RED (proximity; the row reads N1) | R14 |
| DBG6 | debug_rows.sh | 449 | manual | - | - | R14 |
| DBG6 | debug_rows.sh | 450 | asserting | - | - | R14 |
| DBG6-CONTROL | debug_rows.sh | 408 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 162 | manual | - | DBG_EXPECT_RED | R14 |
| DBG7 | debug_rows.sh | 411 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 413 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 452 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 453 | asserting | - | - | R14 |
| DBG7-CONTROL | debug_rows.sh | 414 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 163 | manual | - | DBG_EXPECT_RED | R14 |
| DBG8 | debug_rows.sh | 417 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 419 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 455 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 456 | asserting | - | - | R14 |
| DBG8-CONTROL | debug_rows.sh | 420 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 164 | manual | - | DBG_EXPECT_RED | R14 |
| DBG9 | debug_rows.sh | 423 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 425 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 458 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 459 | asserting | - | - | R14 |
| DBG9-CONTROL | debug_rows.sh | 426 | asserting | - | - | R14 |
| DEND | diff_frames.sh | 468 | asserting | - | - | F12 |
| DF-KEY | diff_frames.sh | 151 | asserting | - | - | F12 |
| DF-SSH | diff_frames.sh | 156 | asserting | - | - | F12 |
| DFIT | diff_frames.sh | 334 | asserting | - | - | F12 |
| DFS13A | diff_frames.sh | 380 | asserting | - | - | F12 |
| DFS13B | diff_frames.sh | 375 | asserting | - | - | F12 |
| DIMS | diff_frames.sh | 201 | asserting | - | - | F12 |
| DIRTY1 | qa_touch.sh | 1114 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 424 | manual | - | - | R11 |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 435 | asserting | - | - | R11 |
| DJSTEP | diff_frames.sh | 441 | asserting | - | DJFULL | F12 |
| DLAND | diff_frames.sh | 367 | asserting | - | - | F12 |
| DMENU | diff_frames.sh | 219 | asserting | - | - | F12 |
| DOC | preview_scale.sh | 110 | asserting | - | - | - |
| DOC-INTENT | doc_intent_rows.sh | 59 | asserting | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 64 | manual | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 67 | manual | - | - | F03 |
| DOPEN | lib/openfile.inc.sh | 135 | asserting | - | DOPEN_WRITTEN (proximity) | R13 |
| DPAGE | diff_frames.sh | 461 | asserting | - | - | F12 |
| DSTATE1 | diff_frames.sh | 476 | asserting | - | - | F12 |
| DSTATE2 | diff_frames.sh | 478 | asserting | - | - | F12 |
| DSTATE3 | diff_frames.sh | 484 | asserting | - | - | F12 |
| DSTATE4 | diff_frames.sh | 487 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 183 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 184 | asserting | - | - | F12 |
| EF01 | qa_features.sh | 65 | asserting | - | - | F10 |
| EF02 | qa_features.sh | 67 | asserting | - | - | F10 |
| EF03 | qa_features.sh | 69 | asserting | - | - | F10 |
| EF03b | qa_features.sh | 71 | asserting | - | - | - |
| EF04 | qa_features.sh | 73 | asserting | - | - | - |
| EF05 | qa_features.sh | 75 | asserting | - | - | F04 |
| EF06 | qa_features.sh | 77 | asserting | - | - | F10 |
| EF07 | qa_features.sh | 79 | asserting | - | - | F10 |
| EF08 | qa_features.sh | 81 | manual | - | - | - |
| EF08c | qa_features.sh | 85 | asserting | - | - | - |
| EF08e | qa_features.sh | 89 | asserting | - | - | - |
| EF08s | qa_features.sh | 91 | asserting | - | - | - |
| EF08t | qa_features.sh | 93 | asserting | - | - | - |
| EF08u | qa_features.sh | 83 | asserting | - | - | - |
| EF08x | qa_features.sh | 87 | asserting | - | - | - |
| EF09 | qa_features.sh | 177 | manual | - | - | F10 |
| EF09 | qa_features.sh | 179 | asserting | - | - | F10 |
| EF09 | qa_features.sh | 181 | asserting | - | - | F10 |
| EF09-CTL | qa_features.sh | 183 | control | - | - | F10 |
| EF10 | qa_features.sh | 186 | manual | - | - | F10 |
| EF11 | qa_features.sh | 188 | asserting | - | - | - |
| EF12 | qa_features.sh | 191 | asserting | - | - | F08 |
| EF13 | qa_features.sh | 193 | asserting | - | - | F08 |
| EF14 | qa_features.sh | 195 | asserting | - | - | F11 |
| EF15 | qa_features.sh | 197 | manual | - | - | - |
| EF16 | qa_features.sh | 207 | asserting | - | - | - |
| EF17 | qa_features.sh | 209 | asserting | - | - | - |
| EF18 | qa_features.sh | 211 | asserting | - | - | - |
| EF19 | qa_features.sh | 214 | asserting | - | - | F01 |
| EF20 | qa_features.sh | 216 | asserting | - | - | F01 |
| EF24 | qa_features.sh | 97 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 107 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 109 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 104 | asserting | - | - | - |
| EF25 | qa_features.sh | 116 | asserting | - | - | - |
| EF26 | qa_features.sh | 118 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 970 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 90 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 108 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 73 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 178 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 255 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 574 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 864 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 866 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 901 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 269 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 271 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 277 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 281 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 289 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 291 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 301 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 303 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 309 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 956 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 958 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 960 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 962 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 200 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 208 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 214 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 216 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 218 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 222 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 234 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 239 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 245 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 918 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 920 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 922 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 924 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 926 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 899 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2404 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 892 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 894 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 875 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 877 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2374 | asserting | - | - | F03 |
| F03-RESTART-CTL | folder_open_rows.sh | 841 | control | - | WSET_F (proximity) | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 801 | manual | - | - | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 803 | asserting | - | - | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 823 | manual | - | WSET_F | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 825 | asserting | - | WSET_F | F03 |
| F03-TREE-KB-CTL | folder_open_rows.sh | 737 | control | - | - | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 602 | manual | - | IA (proximity) | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 605 | asserting | - | IA | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 648 | manual | - | - | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 651 | asserting | - | - | F03 |
| F03-TREE-KB-FOCUS | folder_open_rows.sh | 547 | asserting | - | - | F03 |
| F03-TREE-KB-HIDE | folder_open_rows.sh | 676 | asserting | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 575 | manual | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 578 | asserting | - | - | F03 |
| F03-TREE-KB-SHOW | folder_open_rows.sh | 524 | asserting | - | - | F03 |
| F04-FIND | run_f01_f22.sh | 1939 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 981 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 983 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 997 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 999 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 1001 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 779 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 781 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 826 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 828 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 840 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 853 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 855 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 857 | asserting | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 860 | control | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1934 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1738 | asserting | - | PG | F05 |
| F06-FOCUS | run_f01_f22.sh | 1043 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 1055 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1074 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1077 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1110 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1112 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1114 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1116 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1118 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1635 | asserting | - | - | F07 |
| F07-SFTP-SAVE | run_f01_f22.sh | 1647 | asserting | - | - | F07 |
| F08-PALETTE | caret_rows.sh | 526 | manual | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-PALETTE | caret_rows.sh | 528 | asserting | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-RUN | caret_rows.sh | 647 | manual | - | TMARK | F08 |
| F08-RUN | caret_rows.sh | 653 | manual | - | TMARK (proximity) | F08 |
| F08-RUN | caret_rows.sh | 655 | asserting | - | TMARK (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 686 | asserting | - | ROWS0 (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 701 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 711 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 713 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 718 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 720 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 722 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 730 | manual | - | - | F08 |
| F08-RUN-CTL | caret_rows.sh | 733 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2378 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1708 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1710 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1692 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1694 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1683 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1716 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1872 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1871 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1920 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1922 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1924 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1926 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1929 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1869 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1870 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1931 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1729 | asserting | - | PG | F10 |
| F10-WRAP | run_f01_f22.sh | 1896 | manual | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1898 | asserting | - | - | F10 |
| F10-WRAP | run_f01_f22.sh | 1900 | asserting | - | - | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1902 | control | - | - | F10 |
| F11-BRACKET | run_f01_f22.sh | 1778 | asserting | - | PRE | F11 |
| F11-JSON | run_f01_f22.sh | 1774 | asserting | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1760 | manual | - | PANEL | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1762 | manual | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1764 | asserting | - | PRE (proximity) | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1766 | asserting | - | PRE (proximity) | F11 |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1664 | asserting | - | - | F19 |
| F12-REMOTE-END | run_f01_f22.sh | 1654 | asserting | - | - | F19 |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1660 | asserting | - | - | F19 |
| F13-C | f13_grammar_rows.sh | 234 | asserting | - | - | F13 |
| F13-CPP | f13_grammar_rows.sh | 235 | asserting | - | - | F13 |
| F13-DOCKER | f13_grammar_rows.sh | 237 | asserting | - | - | F13 |
| F13-GIT-LIST | run_f01_f22.sh | 1669 | asserting | - | - | F12 |
| F13-GO | f13_grammar_rows.sh | 229 | asserting | - | - | F13 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1786 | asserting | - | PRE | F12 |
| F13-RS | f13_grammar_rows.sh | 236 | asserting | - | - | F13 |
| F13-SQL | f13_grammar_rows.sh | 233 | asserting | - | - | F13 |
| F13-TOML | f13_grammar_rows.sh | 232 | asserting | - | - | F13 |
| F13-TS | f13_grammar_rows.sh | 230 | asserting | - | - | F13 |
| F13-YAML | f13_grammar_rows.sh | 231 | asserting | - | - | F13 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 275 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 271 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 251 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 256 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 281 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1813 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1815 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1860 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1862 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1864 | asserting | - | FB | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 275 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 291 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 302 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 317 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 323 | asserting | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 276 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 292 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 303 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 318 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 336 | asserting | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 304 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 319 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 343 | manual | - | - | F14 |
| F14-HOVER | run_f01_f22.sh | 1805 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1807 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 268 | manual | - | - | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 300 | asserting | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 269 | manual | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 328 | asserting | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 270 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 307 | asserting | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 271 | manual | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 352 | asserting | - | - | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 272 | manual | - | - | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 365 | asserting | - | COPIES | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 367 | manual | - | COPIES (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1819 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1823 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1826 | asserting | - | RDLG | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 420 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 439 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 460 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 480 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 510 | asserting | - | R0 | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 421 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 440 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 461 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 481 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 523 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 537 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 557 | asserting | - | R1 | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 422 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 441 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 462 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 482 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 524 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 576 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 586 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 597 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 618 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 631 | asserting | - | T0 | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 423 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 442 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 463 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 483 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 525 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 577 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 587 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 598 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 620 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 646 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 656 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 669 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 694 | asserting | - | C0 | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 327 | manual | - | - | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 344 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 355 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 378 | asserting | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 328 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 345 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 356 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 391 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 405 | asserting | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 329 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 423 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 429 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 438 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 451 | asserting | - | - | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1623 | asserting | - | - | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1838 | manual | - | RDLG (proximity) | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1840 | asserting | - | RDLG (proximity) | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1846 | manual | - | - | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1848 | asserting | - | - | F15 |
| F16 | run_f01_f22.sh | 1628 | asserting | - | - | R02 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 422 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 430 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 437 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 517 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 522 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 536 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 490 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 496 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 504 | asserting | - | - | F16 |
| F16-PREVIEW-AUTOLINK | f16_preview_rows.sh | 324 | asserting | - | - | F16 |
| F16-PREVIEW-BLOCKS | f16_preview_rows.sh | 230 | asserting | - | - | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 472 | manual | - | SW (proximity) | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 478 | asserting | - | SW (proximity) | F16 |
| F16-PREVIEW-CONTROL | f16_preview_rows.sh | 218 | asserting | - | - | F16 |
| F16-PREVIEW-ESC | f16_preview_rows.sh | 235 | asserting | - | - | F16 |
| F16-PREVIEW-FENCE | f16_preview_rows.sh | 306 | asserting | - | - | F16 |
| F16-PREVIEW-FILE | f16_preview_rows.sh | 197 | asserting | - | - | F16 |
| F16-PREVIEW-FIXTURE | f16_preview_rows.sh | 166 | asserting | - | DEV_LONG | F16 |
| F16-PREVIEW-HARDBREAK | f16_preview_rows.sh | 336 | asserting | - | - | F16 |
| F16-PREVIEW-HEADING | f16_preview_rows.sh | 224 | asserting | - | - | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 406 | asserting | - | IBAD | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 408 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-INLINE | f16_preview_rows.sh | 331 | asserting | - | - | F16 |
| F16-PREVIEW-ORDERED | f16_preview_rows.sh | 315 | asserting | - | - | F16 |
| F16-PREVIEW-QUOTE | f16_preview_rows.sh | 311 | asserting | - | - | F16 |
| F16-PREVIEW-RAWHTML | f16_preview_rows.sh | 342 | asserting | - | - | F16 |
| F16-PREVIEW-REFLINK | f16_preview_rows.sh | 320 | asserting | - | - | F16 |
| F16-PREVIEW-RULE | f16_preview_rows.sh | 302 | asserting | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 355 | manual | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 367 | asserting | - | - | F16 |
| F16-PREVIEW-SETEXT | f16_preview_rows.sh | 298 | asserting | - | - | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 450 | manual | - | - | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 462 | asserting | - | SW | F16 |
| F17-SETTINGS | run_f01_f22.sh | 1006 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1019 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1021 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1029 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1031 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1033 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1035 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1952 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1954 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1971 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1973 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1977 | asserting | - | OFP | F18 |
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
| F19-LOCAL-CRLF | run_f01_f22.sh | 1982 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 1988 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1135 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1137 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1139 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1156 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1158 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1160 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1162 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 302 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 304 | asserting | - | KP | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 306 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 308 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 310 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 318 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 324 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 330 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 368 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 370 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 372 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 374 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 376 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 379 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 383 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 385 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 387 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 1009 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 883 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 881 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 222 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 224 | asserting | - | - | - |
| FIXTURE | r11a_newfile_rows.sh | 130 | asserting | - | - | - |
| FIXTURE | r11a_partial_rows.sh | 160 | asserting | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 459 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 407 | asserting | - | - | - |
| FO-FILE | folder_open_rows.sh | 317 | manual | - | WELCOME_UP | F03 |
| FO-FILE | folder_open_rows.sh | 327 | manual | - | WELCOME_LEFT | F03 |
| FO-FILE | folder_open_rows.sh | 336 | manual | - | WELCOME_LEFT (proximity) | F03 |
| FO-FILE | folder_open_rows.sh | 369 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 372 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 381 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 316 | manual | - | WELCOME_UP | F03 |
| FO-OPEN | folder_open_rows.sh | 325 | asserting | - | WELCOME_LEFT | F03 |
| FO-OPEN | folder_open_rows.sh | 335 | manual | - | WELCOME_LEFT (proximity) | F03 |
| FO-OPEN | folder_open_rows.sh | 354 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 356 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 380 | manual | - | - | F03 |
| FO-OPEN-CTL | folder_open_rows.sh | 394 | control | - | - | F03 |
| FOCUSCTL | r06_focus_rows.sh | 173 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 92 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 98 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 99 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 278 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 229 | asserting | - | AFG (proximity) | R13 |
| FOLD1 | fold_rows.sh | 236 | asserting | - | AFG (proximity) | R13 |
| FOLD10 | fold_rows.sh | 290 | asserting | - | - | R13 |
| FOLD11 | fold_rows.sh | 295 | asserting | - | - | R13 |
| FOLD12-CARET | fold_rows.sh | 330 | asserting | - | - | R13 |
| FOLD12-DOWN | fold_rows.sh | 324 | asserting | - | FIXTAB | R13 |
| FOLD12-FOLD | fold_rows.sh | 319 | asserting | - | FIXTAB | R13 |
| FOLD12-MARKER | fold_rows.sh | 326 | asserting | - | FIXTAB | R13 |
| FOLD12-UNFOLD | fold_rows.sh | 321 | asserting | - | FIXTAB | R13 |
| FOLD13 | fold_rows.sh | 336 | asserting | - | - | R13 |
| FOLD14 | fold_rows.sh | 342 | asserting | - | - | R13 |
| FOLD2 | fold_rows.sh | 241 | asserting | - | AFG (proximity) | R13 |
| FOLD3-REPLACE | fold_rows.sh | 248 | asserting | - | - | R13 |
| FOLD3-TYPE | fold_rows.sh | 246 | asserting | - | - | R13 |
| FOLD4 | fold_rows.sh | 253 | asserting | - | - | R13 |
| FOLD5 | fold_rows.sh | 260 | asserting | - | - | R13 |
| FOLD6 | fold_rows.sh | 265 | asserting | - | - | R13 |
| FOLD7 | fold_rows.sh | 270 | asserting | - | - | R13 |
| FOLD8 | fold_rows.sh | 276 | asserting | - | - | R13 |
| FOLD9 | fold_rows.sh | 281 | asserting | - | - | R13 |
| FR-MC | fold_mc_rows.sh | 297 | asserting | - | - | - |
| G0 | qa_guest2.sh | 83 | asserting | - | - | - |
| G0 | qa_guest2.sh | 84 | asserting | - | - | - |
| G0b | qa_guest2.sh | 88 | asserting | - | - | - |
| G1 | qa_guest2.sh | 107 | asserting | - | - | - |
| G1b | qa_guest2.sh | 112 | asserting | - | - | - |
| G2 | qa_guest2.sh | 118 | asserting | - | - | - |
| G2 | qa_guest2.sh | 120 | asserting | - | - | - |
| G3 | qa_guest2.sh | 128 | asserting | - | - | - |
| G4 | qa_guest2.sh | 172 | asserting | - | - | - |
| GAP-APK-ABI | gap_rows.sh | 331 | asserting | - | FD2 (proximity) | - |
| GAP-APK-ABI | gap_rows.sh | 333 | manual | - | FD2 (proximity) | - |
| GAP-FLING | gap_rows.sh | 208 | manual | - | FL | - |
| GAP-FLING | gap_rows.sh | 210 | manual | - | MOVED | - |
| GAP-FLING | gap_rows.sh | 212 | asserting | - | MOVED | - |
| GAP-FLING-DRAG | gap_rows.sh | 317 | manual | - | FT2 | - |
| GAP-FLING-DRAG | gap_rows.sh | 319 | manual | - | FT2 (proximity) | - |
| GAP-FLING-DRAG | gap_rows.sh | 321 | asserting | - | FD2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 288 | manual | - | FT2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 296 | asserting | - | MGOK | - |
| GAP-FLING-TWICE | gap_rows.sh | 263 | manual | - | FT2 | - |
| GAP-FLING-TWICE | gap_rows.sh | 265 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 267 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 269 | asserting | - | LNT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 741 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 743 | asserting | - | FSCAT (proximity) | F23 |
| GAP-FS-DENIED | gap_rows.sh | 512 | manual | - | - | F23 |
| GAP-FS-DENIED | gap_rows.sh | 519 | asserting | - | FSTERM | F23 |
| GAP-FS-DENIED-PORT | gap_rows.sh | 583 | manual | - | - | F23 |
| GAP-FS-LAND-PANES | gap_rows.sh | 654 | asserting | - | - | F23 |
| GAP-FS-MANIFEST | gap_rows.sh | 483 | asserting | - | - | F23 |
| GAP-FS-PALETTE | gap_rows.sh | 687 | asserting | - | - | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 633 | asserting | - | - | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 635 | manual | - | - | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 678 | asserting | - | - | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 680 | manual | - | - | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 644 | asserting | - | - | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 646 | manual | - | - | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 664 | asserting | - | - | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 666 | manual | - | - | F23 |
| GAP-FS-PROMPT | gap_rows.sh | 500 | asserting | - | - | F23 |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 504 | asserting | - | - | F23 |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 498 | manual | - | - | F23 |
| GAP-FS-READ | gap_rows.sh | 727 | asserting | - | FSCAT | F23 |
| GAP-FS-READ | gap_rows.sh | 732 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 788 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 845 | asserting | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 847 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 849 | asserting | - | FSREVH | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 851 | asserting | - | FSREVZ | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 855 | manual | - | FSREVZ (proximity) | F23 |
| GAP-LINE-JOIN | gap_rows.sh | 344 | asserting | - | CL1 | - |
| GAP-PTY-IME | gap_rows.sh | 365 | manual | - | CL1 (proximity) | - |
| GAP-PTY-IME | gap_rows.sh | 369 | asserting | - | CL1 (proximity) | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 151 | asserting | - | SAME | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 168 | asserting | - | CS | - |
| GAP-TERM-BASIC | gap_rows.sh | 388 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 395 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 407 | asserting | - | TB_SKIP | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 161 | asserting | - | CS | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 131 | manual | - | - | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 133 | asserting | - | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 416 | manual | - | WA0 | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 417 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 420 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 441 | manual | - | PALLEFT | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 443 | asserting | - | WC1 | - |
| GIT-SCROLL | split_rows.sh | 271 | manual | - | - | F12 |
| GIT-WRAP | split_rows.sh | 276 | manual | - | - | F12 |
| GIT-WRAP-CLIP | split_rows.sh | 348 | manual | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 315 | asserting | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 317 | manual | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 332 | asserting | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 334 | manual | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 342 | asserting | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 344 | manual | - | - | F12 |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 293 | control | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 307 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 309 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 311 | asserting | - | - | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 307 | manual | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 316 | asserting | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 328 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 336 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 345 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 381 | manual | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 388 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-FORCE | gitcmd_rows.sh | 407 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UNMERGED | gitcmd_rows.sh | 397 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UPSTREAM | gitcmd_rows.sh | 419 | asserting | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 284 | manual | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 292 | asserting | - | - | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 548 | manual | - | CD_OK | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 551 | asserting | - | CD_OK (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 577 | manual | - | FWORDS (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 587 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 192 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 195 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 380 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 381 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 382 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 383 | asserting | - | - | F12 |
| GITCMD-KEY | gitcmd_rows.sh | 211 | asserting | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 238 | manual | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 241 | asserting | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 239 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 252 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 255 | asserting | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 264 | manual | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 269 | asserting | - | - | F12 |
| GITCMD-SSH | gitcmd_rows.sh | 214 | asserting | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 484 | manual | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 493 | asserting | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 486 | manual | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 507 | asserting | - | MARK | F12 |
| GITCMD-UNDO-COMMIT | gitcmd_rows.sh | 443 | asserting | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 458 | manual | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 471 | asserting | - | - | F12 |
| GT1 | qa_touch.sh | 780 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 782 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 784 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 786 | asserting | - | - | F01 |
| GT2 | qa_touch.sh | 796 | manual | - | CE2 | F01 |
| GT2 | qa_touch.sh | 798 | manual | - | CE2 (proximity) | F01 |
| GT2 | qa_touch.sh | 800 | asserting | - | CE2 | F01 |
| GT3 | qa_touch.sh | 818 | asserting | - | CE2 (proximity) | F01 |
| GT4 | qa_touch.sh | 823 | asserting | - | - | - |
| GT4 | qa_touch.sh | 825 | manual | - | - | - |
| GT5 | pty_rows.sh | 292 | asserting | - | - | F06 |
| GT5 | pty_rows.sh | 293 | manual | - | - | F06 |
| GT5 | qa_touch.sh | 843 | asserting | - | C1B (proximity) | F06 |
| GT5 | maestro/run_maestro.sh | 219 | asserting | - | TREE (proximity) | F06 |
| GT5b | maestro/run_maestro.sh | 221 | asserting | - | - | - |
| GT5c | qa_touch.sh | 832 | asserting | - | C1B | F06 |
| GT5c | qa_touch.sh | 835 | manual | - | C1B | F06 |
| GT5d | qa_touch.sh | 833 | asserting | - | C1B | F06 |
| GT5d | qa_touch.sh | 836 | manual | - | C1B | F06 |
| GT6 | qa_touch.sh | 852 | manual | - | TP6 | F06 |
| GT6 | qa_touch.sh | 854 | manual | - | TP6 (proximity) | F06 |
| GT6 | qa_touch.sh | 856 | asserting | - | TP6 | F06 |
| GT7 | qa_touch.sh | 860 | asserting | - | B7 | F06 |
| GT8 | qa_touch.sh | 862 | manual | - | B7 | F06b |
| GT8 | maestro/run_maestro.sh | 225 | manual | - | - | F06b |
| GUEST0 | qa_touch.sh | 587 | asserting | - | - | F24 |
| GUEST1 | qa_touch.sh | 595 | asserting | - | - | F24 |
| HF0 | qa_touch.sh | 866 | asserting | - | B7 | F01 |
| HF1 | qa_touch.sh | 868 | asserting | - | B7 | F01 |
| HF2 | qa_touch.sh | 871 | asserting | - | B7 | R15 |
| HF3 | qa_touch.sh | 873 | asserting | - | B7 | R15 |
| HF4 | pty_rows.sh | 299 | asserting | - | - | F06 |
| HF4 | pty_rows.sh | 300 | manual | - | - | F06 |
| HF4 | qa_touch.sh | 881 | manual | - | LB | F06 |
| HF4 | qa_touch.sh | 883 | asserting | - | LB | F06 |
| HF4 | maestro/run_maestro.sh | 220 | asserting | - | - | F06 |
| HF5 | qa_touch.sh | 886 | manual | - | LB (proximity) | F06 |
| HF6 | qa_touch.sh | 888 | asserting | - | LB (proximity) | F08 |
| IDENT-COMPLETE-CONTROL | md_ident_complete_rows.sh | 115 | asserting | - | - | F15 |
| IDENT-COMPLETE-NAME | md_ident_complete_rows.sh | 104 | asserting | - | - | F15 |
| IDENT-FIXTURE | md_ident_complete_rows.sh | 77 | asserting | - | DEV | F15 |
| IDENT-PATH | md_ident_complete_rows.sh | 94 | asserting | - | DEV (proximity) | F15 |
| IDENTITY | preview_scale.sh | 182 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 82 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 86 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 87 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 114 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 121 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 124 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 131 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 198 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 200 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 177 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 180 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 217 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 219 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 222 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 263 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 256 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 259 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 242 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 205 | manual | - | - | - |
| INDENT-SEL-CONTROL | indent_sel_rows.sh | 58 | asserting | - | - | F10 |
| INDENT-SEL-NOSEL | indent_sel_rows.sh | 73 | asserting | - | - | F10 |
| INDENT-SEL-SHIFTTAB | indent_sel_rows.sh | 67 | asserting | - | - | F10 |
| INDENT-SEL-TAB | indent_sel_rows.sh | 63 | asserting | - | - | F10 |
| INSTALL | preview_scale.sh | 178 | asserting | - | - | - |
| JOBS-BG | term_jobs_rows.sh | 68 | asserting | - | - | F06 |
| JOBS-BG-RESUME | term_jobs_rows.sh | 79 | asserting | - | - | F06 |
| JOBS-CTRL-Z | term_jobs_rows.sh | 76 | control | - | - | F06 |
| KB | diff_frames.sh | 501 | asserting | - | - | - |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 210 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 227 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 244 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 250 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 258 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 274 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 280 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 286 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 411 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 414 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 416 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 209 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 226 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 243 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 249 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 257 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 273 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 279 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 285 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 326 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 328 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 330 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 332 | asserting | - | - | R08 |
| KFLOW-GRANT | land_keyboard_flow.sh | 687 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 619 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 665 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 630 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 650 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 294 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 296 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 298 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 303 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 305 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 343 | manual | - | - | R15 |
| L1 | landscape_rows.sh | 345 | asserting | - | - | R15 |
| L2 | landscape_rows.sh | 353 | manual | - | - | R15 |
| L2 | landscape_rows.sh | 355 | asserting | - | - | R15 |
| L3 | landscape_rows.sh | 361 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 376 | manual | - | - | R15 |
| L3-BAND | landscape_rows.sh | 378 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 381 | manual | - | - | R15 |
| L3b | landscape_rows.sh | 392 | manual | - | - | - |
| L3b | landscape_rows.sh | 394 | manual | - | - | - |
| L3b | landscape_rows.sh | 396 | asserting | - | - | - |
| L4 | landscape_rows.sh | 401 | manual | - | - | R15 |
| L5 | landscape_rows.sh | 408 | manual | - | - | R13 |
| L5 | landscape_rows.sh | 410 | asserting | - | - | R13 |
| L6 | landscape_rows.sh | 245 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 250 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 255 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 273 | asserting | - | - | R15 |
| L6C | landscape_rows.sh | 520 | manual | - | - | R15 |
| L6C | landscape_rows.sh | 522 | manual | - | - | R15 |
| L7 | landscape_rows.sh | 416 | asserting | - | - | R15 |
| L8 | landscape_rows.sh | 471 | manual | - | WINLEFT (proximity) | R15 |
| L8 | landscape_rows.sh | 473 | manual | - | TR_EDGE | R15 |
| L8 | landscape_rows.sh | 475 | manual | - | TR_EDGE (proximity) | R15 |
| L8 | landscape_rows.sh | 479 | asserting | - | LANDLOG | R15 |
| L8CTL | landscape_rows.sh | 536 | control | - | - | - |
| L9 | landscape_rows.sh | 494 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 496 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 498 | asserting | - | LANDLOG (proximity) | R15 |
| LINK0 | qa_touch.sh | 1021 | asserting | - | - | F24 |
| LINK0b | qa_touch.sh | 1025 | asserting | - | - | F24 |
| LINK0c | qa_touch.sh | 1029 | asserting | - | - | F24 |
| LINK1 | qa_touch.sh | 1089 | asserting | - | - | F24 |
| LINK10 | qa_touch.sh | 1096 | asserting | - | - | F24 |
| LINK2 | qa_touch.sh | 1090 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 1091 | asserting | - | - | F24 |
| LINK4 | qa_touch.sh | 1092 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 1093 | asserting | - | - | F24 |
| LINK6 | qa_touch.sh | 1094 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 1097 | asserting | - | - | F24 |
| LINK8 | qa_touch.sh | 1030 | asserting | - | - | F24 |
| LINK9 | qa_touch.sh | 1036 | asserting | - | - | F24 |
| LS-SHOWN | term_pane_facts.sh | 243 | asserting | - | - | F06 |
| MA01 | maestro/run_maestro.sh | 120 | asserting | - | - | F01 |
| MA02 | maestro/run_maestro.sh | 128 | asserting | - | - | F06 |
| MA03 | maestro/run_maestro.sh | 135 | asserting | - | - | F06 |
| MA04 | maestro/run_maestro.sh | 143 | asserting | - | - | F06 |
| MA04b | maestro/run_maestro.sh | 144 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 161 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 168 | asserting | - | - | F01 |
| MA06b | maestro/run_maestro.sh | 169 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 176 | asserting | - | - | F08 |
| MA08 | maestro/run_maestro.sh | 196 | asserting | - | TREE | F03 |
| MA09 | maestro/run_maestro.sh | 203 | asserting | - | TREE (proximity) | R15 |
| MA10 | maestro/run_maestro.sh | 209 | asserting | - | TREE (proximity) | R15 |
| MB1 | qa_touch.sh | 908 | asserting | - | LB (proximity) | UX1 |
| MB2 | qa_touch.sh | 916 | asserting | - | - | UX1 |
| MB3-CLOSE | qa_touch.sh | 930 | asserting | - | - | F06 |
| MB3-OPEN | qa_touch.sh | 925 | asserting | - | - | F06 |
| MC-SCROLL | fold_mc_rows.sh | 271 | asserting | - | - | - |
| MD-IMG-CONTROL | md_image_rows.sh | 218 | asserting | - | - | F16 |
| MD-IMG-DRAWN | md_image_rows.sh | 222 | asserting | - | - | F16 |
| MD-IMG-EDITOR-TEXT | md_image_rows.sh | 236 | asserting | - | - | F16 |
| MD-IMG-ESC | md_image_rows.sh | 290 | asserting | - | SPACE_DEV (proximity) | F16 |
| MD-IMG-FIXTURE | md_image_rows.sh | 157 | asserting | - | MD_B | F16 |
| MD-IMG-MISSING | md_image_rows.sh | 280 | asserting | - | SPACE_DEV (proximity) | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 243 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 245 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 267 | asserting | - | SPACE_DEV | F16 |
| MD-LINK-CONTROL | md_link_rows.sh | 113 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-CONTROL | md_link_rows.sh | 127 | asserting | - | REFUSED (proximity) | F16 |
| MD-LINK-FIXTURE | md_link_rows.sh | 71 | asserting | - | DEV_MD | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 114 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 135 | asserting | - | - | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 105 | manual | - | - | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 107 | asserting | - | REFUSED | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 115 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 142 | asserting | - | - | F16 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 272 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 278 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 281 | manual | - | - | F15 |
| MD-SNIPPET-EDITOR-TEXT | md_snippet_rows.sh | 233 | asserting | - | - | F15 |
| MD-SNIPPET-FIXTURE | md_snippet_rows.sh | 167 | asserting | - | DEV | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 249 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 257 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 260 | manual | - | - | F15 |
| MD-SNIPPET-OPEN | md_snippet_rows.sh | 222 | asserting | - | - | F15 |
| MD-SNIPPET-PICKER | md_snippet_rows.sh | 194 | asserting | - | REFUSED | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 294 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 301 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 304 | manual | - | - | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 350 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 355 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 366 | asserting | - | - | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 368 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 377 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 382 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 393 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 395 | manual | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 322 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 333 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 335 | asserting | - | PY_ITEMS | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 337 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 341 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-TASK-BOX | md_task_rows.sh | 184 | manual | - | - | F16 |
| MD-TASK-BOX | md_task_rows.sh | 186 | asserting | - | - | F16 |
| MD-TASK-EDITOR-TEXT | md_task_rows.sh | 144 | asserting | - | - | F16 |
| MD-TASK-FIXTURE | md_task_rows.sh | 99 | asserting | - | DEV_MD | F16 |
| MD-TASK-NEST | md_task_rows.sh | 194 | manual | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 198 | asserting | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 201 | asserting | - | - | F16 |
| MD-TASK-OPEN | md_task_rows.sh | 157 | asserting | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 229 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 231 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 233 | asserting | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 221 | manual | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 223 | asserting | - | - | F16 |
| NAV1 | qa_touch.sh | 940 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 970 | asserting | - | - | - |
| NAV2 | qa_touch.sh | 972 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 974 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 977 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 987 | asserting | - | NAV2NODES (proximity) | - |
| OPEN | preview_scale.sh | 206 | asserting | - | - | - |
| OPEN | preview_scale.sh | 208 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 481 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 499 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 502 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 505 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 509 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 512 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 516 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 532 | manual | - | - | R11 |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 461 | asserting | - | - | R11 |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 464 | asserting | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 472 | asserting | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 530 | manual | - | - | R11 |
| PALRAIL-CTRL | pal_rail_rows.sh | 174 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 205 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 216 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 246 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 248 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 252 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 255 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 340 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 363 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 366 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 369 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 373 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 376 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 380 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 395 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 281 | asserting | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 290 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 294 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 283 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 285 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 287 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 291 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 295 | manual | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 310 | asserting | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 314 | manual | - | - | R11 |
| PARSE-NOTICE | parse_notice_rows.sh | 212 | manual | - | - | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 223 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 235 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 250 | asserting | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 213 | manual | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 224 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 236 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 258 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 278 | control | - | TABFO (proximity) | F14 |
| PERSIST-KILL-KIND | persist_rows.sh | 295 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 311 | asserting | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 343 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 375 | asserting | - | - | F20 |
| PICKER-CANCEL-RELEASE | picker_guard_rows.sh | 91 | asserting | - | - | F03 |
| PICKER-FILE-CANCEL-RELEASE | picker_guard_rows.sh | 106 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 74 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 77 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 80 | asserting | - | - | F03 |
| PICKER-RESTORE-STRANDED | picker_guard_rows.sh | 144 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 108 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 125 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 127 | asserting | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 131 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 99 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 104 | asserting | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 106 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 107 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 114 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 121 | asserting | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 130 | manual | - | - | F03 |
| PREFLIGHT | preview_scale.sh | 63 | asserting | - | - | - |
| PREFLIGHT | preview_scale.sh | 65 | asserting | - | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1633 | asserting | - | - | - |
| PROBLEM-NEXT | problems_rows.sh | 226 | manual | - | - | F11 |
| PROBLEM-NEXT | problems_rows.sh | 238 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 250 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 272 | asserting | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 227 | manual | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 239 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 251 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 294 | asserting | - | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 228 | manual | - | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 240 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 252 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 304 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 313 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 326 | asserting | - | TABFO (proximity) | F11 |
| PTY0 | pty_rows.sh | 208 | asserting | - | - | F06 |
| PTY0a | pty_rows.sh | 249 | manual | - | T0GOK | F06 |
| PTY0a-hw | pty_rows.sh | 252 | manual | - | T0GOK | F06 |
| PTY0b | pty_rows.sh | 269 | asserting | - | T0GOK (proximity) | F06 |
| PTY0b | pty_rows.sh | 271 | manual | - | - | F06 |
| PTY0f | pty_rows.sh | 225 | asserting | - | HN | F06 |
| PTY0g | pty_rows.sh | 245 | asserting | - | T0GOK | F06 |
| PTY1 | pty_rows.sh | 277 | asserting | - | - | F06 |
| PTY1 | pty_rows.sh | 278 | manual | - | - | F06 |
| PTY10 | pty_rows.sh | 363 | manual | - | - | F06 |
| PTY11-CLOSE | pty_rows.sh | 370 | asserting | - | - | F06 |
| PTY11-REOPEN | pty_rows.sh | 373 | asserting | - | - | F06 |
| PTY12-EXPLORER | pty_rows.sh | 470 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 422 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 424 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 426 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 428 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 453 | manual | - | - | F06 |
| PTY12-KEEP | pty_rows.sh | 474 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 406 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 408 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 410 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 412 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 452 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 440 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 442 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 444 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 446 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 454 | manual | - | - | F06 |
| PTY2 | pty_rows.sh | 285 | asserting | - | - | F06 |
| PTY2 | pty_rows.sh | 286 | manual | - | - | F06 |
| PTY5 | pty_rows.sh | 306 | asserting | - | - | F06 |
| PTY5 | pty_rows.sh | 307 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 319 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 322 | asserting | - | - | F06 |
| PTY6 | pty_rows.sh | 323 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 325 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 327 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 350 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 352 | asserting | - | - | F06 |
| PTY8 | pty_rows.sh | 354 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 356 | manual | - | - | F06 |
| PTY9 | pty_rows.sh | 362 | asserting | - | - | F06 |
| PY0 | python_lsp_rows.sh | 473 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 482 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 499 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 502 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 505 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 543 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 546 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 550 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 570 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 573 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 576 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 587 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 598 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 610 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 613 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 624 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 641 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 650 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 660 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 1105 | asserting | - | - | F03 |
| R-ARM | qa_release.sh | 95 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 304 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 306 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 308 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 329 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 331 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 333 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 335 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 343 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 345 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 505 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 510 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 516 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 519 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 538 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 541 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 544 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 547 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 571 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 575 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 577 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 437 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 440 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 443 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 446 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 449 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 452 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 455 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 458 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 462 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 389 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 398 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 401 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 404 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 474 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 481 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 484 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 360 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 362 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 364 | asserting | - | RS (proximity) | - |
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
| R01-SAF-12MB | run_f01_f22.sh | 1605 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1611 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1613 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1583 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1518 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1520 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1522 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2128 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2130 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2069 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2093 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2101 | manual | - | ANRC0 (proximity) | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2103 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2070 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2096 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2109 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 2008 | manual | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2010 | asserting | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2012 | manual | - | - | R01b |
| R01B-MODE | run_f01_f22.sh | 2017 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2172 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2174 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2176 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2045 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2047 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2049 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2051 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2140 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2142 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2022 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2024 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1646 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 290 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 298 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 255 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 244 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1671 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1229 | asserting | - | - | R05 |
| R05-COPYMODE | run_f01_f22.sh | 1227 | asserting | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1247 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1249 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1269 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1271 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1273 | control | - | - | R05 |
| R05-SECOND | run_f01_f22.sh | 1223 | asserting | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 131 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 141 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1225 | asserting | - | - | R05 |
| R06-CARET | caret_rows.sh | 1221 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1224 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1227 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1254 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 984 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1007 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1009 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1011 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 1014 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1038 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1040 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1042 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 953 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 960 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 962 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 964 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 165 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 168 | asserting | - | - | - |
| R06-RESET-CTL | caret_rows.sh | 925 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-ROTATE | caret_rows.sh | 1067 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1069 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1071 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1073 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1075 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 1077 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 908 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 910 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 912 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 914 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 916 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 918 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 920 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 922 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 924 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1209 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1211 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1213 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1215 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1217 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1107 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1122 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1124 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1126 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1132 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1085 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1087 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1089 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1091 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1277 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1222 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1225 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1228 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1249 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1267 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1269 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1271 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1273 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1275 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1257 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1259 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1261 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1263 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 926 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-UNDO | caret_rows.sh | 1025 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1027 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1029 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 1031 | control | - | - | R06 |
| R07-BACKSPACE | r07_rows.sh | 90 | asserting | - | - | R07 |
| R07-CTRL-D | r07_rows.sh | 100 | control | - | - | R07 |
| R07-CTRL-D-UNDO | r07_rows.sh | 102 | control | - | - | R07 |
| R07-ESC | r07_rows.sh | 97 | asserting | - | - | R07 |
| R07-MULTI-TYPE | r07_rows.sh | 85 | asserting | - | - | R07 |
| R07-MULTI-UNDO | r07_rows.sh | 87 | asserting | - | - | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2392 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2396 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2401 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2423 | manual | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2425 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2428 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2437 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2439 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2403 | asserting | - | - | R08 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 115 | manual | - | - | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 195 | manual | - | A0 (proximity) | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 197 | asserting | - | A0 (proximity) | R09 |
| R09-CASE | replace_bytes_rows.sh | 118 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 239 | asserting | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 117 | manual | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 221 | asserting | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 116 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 208 | asserting | - | - | R09 |
| R09-REPLACE | run_f01_f22.sh | 2383 | asserting | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 121 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 351 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 353 | asserting | - | B0 | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 122 | manual | - | - | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 175 | manual | - | C2 (proximity) | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 177 | asserting | - | A0 | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 119 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 149 | asserting | - | C0 | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 120 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 158 | asserting | - | C2 | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 123 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 310 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 312 | asserting | - | K0 | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 124 | manual | - | - | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 319 | manual | - | K0 (proximity) | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 321 | asserting | - | K0 (proximity) | R09 |
| R09-UNDO | run_f01_f22.sh | 2385 | asserting | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 125 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 261 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 270 | asserting | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 126 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 262 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 279 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 527 | control | - | - | R11 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 536 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 344 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 390 | control | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 399 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 426 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 442 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 449 | asserting | - | - | R11 |
| R11A-KEY | r11a_hunk_rows.sh | 243 | asserting | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 302 | control | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 306 | manual | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 281 | asserting | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 286 | manual | - | - | R11 |
| R11A-NEW-KEY | r11a_newfile_rows.sh | 163 | asserting | - | - | R11 |
| R11A-NEW-LIST | r11a_newfile_rows.sh | 269 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 253 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 257 | manual | - | - | R11 |
| R11A-NEW-SSH | r11a_newfile_rows.sh | 166 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 238 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 242 | manual | - | - | R11 |
| R11A-NEW-START | r11a_newfile_rows.sh | 158 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 483 | manual | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 524 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 534 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 342 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 388 | asserting | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 397 | manual | - | - | R11 |
| R11A-PART-CTL | r11a_partial_rows.sh | 287 | control | - | - | R11 |
| R11A-PART-CTL | r11a_partial_rows.sh | 291 | manual | - | - | R11 |
| R11A-PART-KEY | r11a_partial_rows.sh | 193 | asserting | - | - | R11 |
| R11A-PART-MODE | r11a_partial_rows.sh | 251 | asserting | - | - | R11 |
| R11A-PART-MODE | r11a_partial_rows.sh | 255 | manual | - | - | R11 |
| R11A-PART-NEW | r11a_partial_rows.sh | 268 | asserting | - | - | R11 |
| R11A-PART-NEW | r11a_partial_rows.sh | 272 | manual | - | - | R11 |
| R11A-PART-SSH | r11a_partial_rows.sh | 196 | asserting | - | - | R11 |
| R11A-PART-STAGE | r11a_partial_rows.sh | 230 | asserting | - | - | R11 |
| R11A-PART-STAGE | r11a_partial_rows.sh | 234 | manual | - | - | R11 |
| R11A-PART-START | r11a_partial_rows.sh | 188 | asserting | - | - | R11 |
| R11A-SSH | r11a_hunk_rows.sh | 248 | asserting | - | - | R11 |
| R12-COMP | r12_rows.sh | 426 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 392 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 372 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 413 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 449 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 441 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 384 | asserting | - | R_CALL (proximity) | R12 |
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
| R12-OUTLINE | r12_rows.sh | 336 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 357 | manual | - | - | R12 |
| R12-RENAME | r12_rows.sh | 359 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 318 | asserting | - | - | R12 |
| R12PRE | r12_rows.sh | 317 | asserting | - | - | R12 |
| R15-FIXTURE | tablet_rows.sh | 124 | asserting | - | - | R15 |
| R15-LAYOUT-LINE | tablet_rows.sh | 165 | asserting | - | ANY | R15 |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 236 | asserting | - | OFF | R15 |
| R15MENU-411-VIS | tablet_rows.sh | 237 | manual | - | OFF | R15 |
| R15MENU-LAND-ROW | tablet_rows.sh | 219 | asserting | - | CW | R15 |
| R15MENU-LAND-VIS | tablet_rows.sh | 220 | manual | - | CW | R15 |
| R15SHORT-ALIVE | tablet_rows.sh | 191 | asserting | - | - | R15 |
| R15SHORT-LAYOUT | tablet_rows.sh | 192 | manual | - | - | R15 |
| R15SHORT-LINE | tablet_rows.sh | 189 | asserting | - | ANY | R15 |
| R15SHORT-SPLIT | tablet_rows.sh | 190 | asserting | - | - | R15 |
| R15TAB-ALIVE | tablet_rows.sh | 168 | asserting | - | ANY | R15 |
| R15TAB-DOCK | tablet_rows.sh | 166 | asserting | - | ANY | R15 |
| R15TAB-LAYOUT | tablet_rows.sh | 169 | manual | - | ANY | R15 |
| R15TAB-RESTORE | tablet_rows.sh | 227 | asserting | - | CW | R15 |
| R15TAB-SPLIT | tablet_rows.sh | 167 | asserting | - | ANY | R15 |
| R15a-ARABIC-CARET | r15a_rows.sh | 149 | asserting | - | - | R15 |
| R15a-ARABIC-WRAP | r15a_rows.sh | 146 | asserting | - | - | R15 |
| R15a-BACK | r15a_rows.sh | 139 | manual | - | - | R15 |
| R15a-COLD | r15a_rows.sh | 124 | asserting | - | - | R15 |
| R15a-PYSTATUS | r15a_rows.sh | 136 | asserting | - | - | R15 |
| R15a-REOPEN | r15a_rows.sh | 132 | asserting | - | - | R15 |
| R15a-SPLIT | r15a_rows.sh | 169 | asserting | - | - | R15 |
| R15a-VIEW-FILE | r15a_rows.sh | 118 | asserting | - | - | R15 |
| R15a-VIEW-TEXT | r15a_rows.sh | 116 | asserting | - | - | R15 |
| R15a-WARM | r15a_rows.sh | 128 | asserting | - | - | R15 |
| R15a-WIDTH | r15a_rows.sh | 157 | asserting | - | - | R15 |
| R16a-COLD-MEDIAN | r16_rows.sh | 140 | asserting | - | - | R16 |
| R16a-COLD-STATUSBAR | r16_rows.sh | 144 | asserting | - | - | R16 |
| R16a-QUICKOPEN | r16_rows.sh | 212 | asserting | - | HIT | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-100 | r16_rows.sh | 269 | manual | - | - | R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 258 | manual | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 261 | asserting | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-1S-CTL | r16_rows.sh | 265 | control | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 213 | control | - | HIT | R16 |
| R16a-SOAK | r16_rows.sh | 365 | asserting | - | P0 | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 336 | manual | - | - | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 338 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 345 | manual | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 347 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 349 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 351 | asserting | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 184 | manual | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 186 | asserting | - | - | R16 |
| R16a-TREE-5000-CTL | r16_rows.sh | 188 | control | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 315 | manual | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 317 | asserting | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 320 | asserting | - | - | R16 |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 322 | control | - | - | R16 |
| RCLOSE-ARM | reopen_rows.sh | 146 | manual | - | - | F01 |
| RCLOSE-ARM | reopen_rows.sh | 166 | asserting | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 209 | manual | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 219 | asserting | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 181 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 184 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 199 | asserting | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 230 | manual | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 238 | asserting | - | - | F01 |
| RD-DIRTY | subfolder_restart_dirty.sh | 430 | asserting | - | LAYOUT_N | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 269 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 247 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 251 | manual | - | - | R18 |
| REMOTE-LIST | remote_open_probe.sh | 261 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 272 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 274 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 279 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 284 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 286 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 290 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 292 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 262 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 280 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 287 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 293 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 300 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 305 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 307 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 251 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 260 | asserting | - | - | F06 |
| RESULT | preview_scale.sh | 69 | asserting | - | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - | - |
| RESULT | preview_scale.sh | 229 | asserting | - | - | - |
| REVERT-ARM | revert_rows.sh | 180 | asserting | - | - | F01 |
| REVERT-DONE | revert_rows.sh | 161 | asserting | - | - | F01 |
| REVERT-OPEN | revert_rows.sh | 132 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| REVERT-OPEN | revert_rows.sh | 143 | asserting | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 195 | manual | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 201 | asserting | - | - | F01 |
| ROWHEIGHT | diff_frames.sh | 333 | asserting | - | - | F12 |
| RT-MC | split_rows.sh | 223 | manual | - | - | R07 |
| RT-MC | split_rows.sh | 225 | asserting | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 237 | manual | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 239 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 151 | asserting | - | - | - |
| RT6 | qa_features.sh | 154 | asserting | - | - | - |
| SA2-NOOP | save_all_rows.sh | 154 | asserting | - | NAMED (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 106 | manual | - | ROW_EXPECT_DEAD (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 111 | manual | - | - | F19 |
| SA2-OPEN | save_all_rows.sh | 117 | asserting | - | - | F19 |
| SA2-SAVES-ALL | save_all_rows.sh | 130 | asserting | - | - | F19 |
| SA2-SKIPS-UNTITLED | save_all_rows.sh | 144 | asserting | - | - | F19 |
| SB1 | qa_touch.sh | 1183 | asserting | - | AB3R (proximity) | F03 |
| SB1 | qa_touch.sh | 1185 | manual | - | - | F03 |
| SB2 | qa_touch.sh | 1192 | asserting | - | SB1H | F03 |
| SB2 | qa_touch.sh | 1194 | manual | - | SB1H (proximity) | F03 |
| SESSION-SAME | term_cwd_identity.sh | 247 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 994 | asserting | - | NAV2NODES (proximity) | UX1 |
| SET2 | qa_touch.sh | 999 | asserting | - | - | UX1 |
| SET3 | qa_touch.sh | 1006 | asserting | - | - | - |
| SET3 | qa_touch.sh | 1008 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 679 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 681 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 683 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 685 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 687 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 689 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 691 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 697 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 545 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 547 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 552 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 497 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 499 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 407 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 409 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 411 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 413 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 417 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 419 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 738 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 740 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 372 | manual | - | - | F06 |
| SH-1-ssh | split_rows.sh | 369 | asserting | - | - | F06 |
| SH-2 | split_rows.sh | 366 | asserting | - | - | F06 |
| SHIM | split_rows.sh | 359 | asserting | - | - | F06 |
| SP1 | split_rows.sh | 143 | asserting | - | - | R06 |
| SP10 | split_rows.sh | 266 | manual | - | - | R06 |
| SP11 | split_rows.sh | 179 | asserting | - | - | R06 |
| SP12 | split_rows.sh | 260 | asserting | - | - | R06 |
| SP12pre | split_rows.sh | 253 | asserting | - | - | R06 |
| SP13 | split_rows.sh | 175 | asserting | - | - | R06 |
| SP16 | split_rows.sh | 352 | manual | - | - | R06 |
| SP2 | split_rows.sh | 147 | asserting | - | - | R06 |
| SP3 | split_rows.sh | 151 | manual | - | - | R06 |
| SP4 | split_rows.sh | 153 | manual | - | - | R06 |
| SP4b | split_rows.sh | 167 | manual | - | - | R06 |
| SP5 | split_rows.sh | 156 | asserting | - | - | R06 |
| SP6 | split_rows.sh | 160 | asserting | - | - | R06 |
| SP8 | split_rows.sh | 171 | asserting | - | - | R06 |
| SP9 | split_rows.sh | 183 | manual | - | - | R06 |
| SPISO | split_rows.sh | 164 | asserting | - | - | R06 |
| SPLIT-FOLD-14 | split_rows.sh | 194 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 198 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 266 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 249 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 271 | asserting | - | - | R18 |
| SYMBOL-CTRL | symbol_rows.sh | 226 | manual | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 237 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 253 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 260 | control | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 308 | control | - | POSOF | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 225 | manual | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 236 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 252 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 259 | asserting | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 278 | asserting | - | - | F03 |
| T03-COLLIDE | tree_rows.sh | 135 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 162 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 178 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 194 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 186 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 126 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 143 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 108 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 113 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 203 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 169 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 152 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 204 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 172 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 207 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 231 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 215 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 186 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 162 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 180 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 147 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 150 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 223 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 195 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 205 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 234 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 604 | asserting | - | - | F06 |
| TA2 | qa_touch.sh | 608 | asserting | - | - | F06 |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2490 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2456 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2486 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2486 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 583 | asserting | - | - | F06 |
| TEP-ACCESS | terminal_exec_probe.sh | 252 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 265 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 311 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 241 | asserting | - | - | F06 |
| TERM-BAND-DEBUGKEY | term_band_rows.sh | 150 | asserting | - | - | F06c |
| TERM-BAND-DEBUGKEY | term_band_rows.sh | 152 | asserting | - | - | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 244 | manual | - | FULLF | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 255 | asserting | - | BANDF | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 257 | asserting | - | BANDF | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 206 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 209 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 219 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 222 | asserting | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 224 | asserting | - | - | F06c |
| TERM-BAND-EDITOR | term_band_rows.sh | 118 | asserting | - | BAND | F06c |
| TERM-BAND-EDITOR | term_band_rows.sh | 120 | asserting | - | BAND | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 171 | manual | - | - | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 174 | asserting | - | FULL2 | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 176 | asserting | - | FULL2 | F06c |
| TERM-BAND-GEOMETRY | term_band_rows.sh | 110 | asserting | - | BAND | F06c |
| TERM-BAND-GEOMETRY | term_band_rows.sh | 112 | asserting | - | BAND (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 191 | manual | - | FULL2 (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 194 | asserting | - | FULL2 (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 196 | asserting | - | FULL2 (proximity) | F06c |
| TERM-BAND-STATUS | term_band_rows.sh | 125 | asserting | - | BAND (proximity) | F06c |
| TERM-BAND-STATUS | term_band_rows.sh | 127 | asserting | - | BAND | F06c |
| TERM-CONTINUES | term_newroot_explicit.sh | 455 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 456 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 180 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 182 | control | - | - | - |
| TERM-DEATH-CTL | pty_rows.sh | 676 | control | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 647 | manual | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 650 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 591 | manual | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 593 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 604 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 583 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 585 | asserting | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 609 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 616 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 619 | asserting | - | DMARK | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 628 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 637 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 639 | asserting | - | DMARK (proximity) | F06 |
| TERM-EXPLICIT | term_newroot_explicit.sh | 423 | asserting | - | KEY_MARK (proximity) | R18 |
| TERM-F5-LOCAL | term_f5_rows.sh | 124 | asserting | - | - | R10 |
| TERM-FS-READ | term_probe_rows.sh | 164 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 506 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 203 | asserting | - | LSP_N (proximity) | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 165 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 176 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 180 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 186 | asserting | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 190 | asserting | - | - | F06 |
| TERM-RUN-LOCAL | term_run_local_rows.sh | 224 | asserting | - | - | R10 |
| TERM-SHELL-TOY | pty_rows.sh | 694 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 732 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 760 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 762 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 764 | asserting | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 695 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 733 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 773 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 787 | control | - | CTLMARK (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 171 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 172 | asserting | - | - | - |
| TERM-ZOOM | term_zoom_rows.sh | 73 | asserting | - | - | F06 |
| TERMCHORD-CTRL | term_chords_rows.sh | 76 | control | - | - | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 144 | manual | - | BASE (proximity) | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 146 | control | - | COPYC | F06 |
| TERMCHORD-CTRLP | term_chords_rows.sh | 121 | control | - | SZ | F06 |
| TERMCHORD-E | term_chords_rows.sh | 152 | manual | - | COPYC (proximity) | F06 |
| TERMCHORD-G | term_chords_rows.sh | 93 | asserting | - | SZ | F06 |
| TERMCHORD-P | term_chords_rows.sh | 85 | asserting | - | SZ | F06 |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 99 | asserting | - | SZ | F06 |
| TERMRESIZE1 | qa_touch.sh | 628 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 630 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 632 | asserting | - | - | F06 |
| TERMRESIZE1-CTL | qa_touch.sh | 634 | control | - | - | F06 |
| TERMSCROLL-DOWN | term_scroll_rows.sh | 90 | asserting | - | - | F06 |
| TERMSCROLL-UP | term_scroll_rows.sh | 95 | asserting | - | - | F06 |
| TREE | run_f01_f22.sh | 2457 | manual | - | TREE_ROW | F03 |
| TREE | run_f01_f22.sh | 2487 | asserting | - | P5 | F03 |
| TS-COMPLETE | ts_rows.sh | 233 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 235 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 237 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 200 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 171 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 178 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 157 | asserting | - | - | R02 |
| TS-INSTALL | ts_rows.sh | 162 | asserting | - | - | R02 |
| TS-RESTART | ts_rows.sh | 248 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 253 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 149 | asserting | - | - | R02 |
| TSPRE | ts_rows.sh | 153 | asserting | - | - | R02 |
| TSS-ESC-TAB | ts_settings_popup.sh | 228 | manual | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 230 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 237 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 154 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 145 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 161 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 239 | asserting | - | - | - |
| TSW-AFTER | terminal_switch_control.sh | 273 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 210 | asserting | - | - | F06 |
| TSW-DRAW | terminal_switch_control.sh | 230 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 238 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 239 | manual | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 240 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 257 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 639 | asserting | - | - | F06 |
| TT1 | qa_touch.sh | 642 | asserting | - | B1 | F06 |
| TT1b | qa_touch.sh | 654 | manual | - | B1 (proximity) | F06 |
| TT1b | qa_touch.sh | 656 | asserting | - | B1 (proximity) | F06 |
| TT2 | qa_touch.sh | 672 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 673 | asserting | - | B2 | F06 |
| TT3 | qa_touch.sh | 676 | asserting | - | B2 | F06 |
| TT4 | qa_touch.sh | 705 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 707 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 718 | asserting | - | T4W | F06 |
| TT4 | qa_touch.sh | 720 | asserting | - | T4W | F06 |
| TT5 | qa_touch.sh | 744 | manual | - | T4W (proximity) | F06 |
| TT5 | qa_touch.sh | 746 | manual | - | - | F06 |
| TT5 | qa_touch.sh | 748 | asserting | - | - | F06 |
| TT6 | qa_touch.sh | 753 | asserting | - | B6 | F06 |
| TV0 | qa_touch.sh | 429 | asserting | - | - | F06 |
| TV1 | qa_touch.sh | 434 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 435 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 436 | asserting | - | TAP_SENT | F01 |
| TV1d | qa_touch.sh | 528 | asserting | - | VIEWDOC_OK (proximity) | F06 |
| TV1d | qa_touch.sh | 530 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV2 | qa_touch.sh | 457 | asserting | - | CHOOSER_STUCK | F01 |
| TV2 | qa_touch.sh | 458 | asserting | - | LAUNCHED | F01 |
| TV2 | qa_touch.sh | 459 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 464 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 465 | asserting | - | LAUNCHED | F01 |
| TV3 | qa_touch.sh | 466 | asserting | - | TAP_SENT | F01 |
| TV3d | qa_touch.sh | 542 | asserting | - | VIEWDOC_OK | F06 |
| TV3d | qa_touch.sh | 544 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV4 | qa_touch.sh | 482 | manual | - | TAP_SENT (proximity) | F06 |
| TV4 | qa_touch.sh | 483 | manual | - | TAP_SENT (proximity) | F06 |
| TV5 | qa_touch.sh | 449 | asserting | - | LAUNCHED | F06 |
| TV5 | qa_touch.sh | 450 | asserting | - | CHOOSER_STUCK | F06 |
| TV5 | qa_touch.sh | 451 | asserting | - | CHOOSER_STUCK | F06 |
| TV5d | qa_touch.sh | 537 | manual | - | N1D | F06 |
| TV5d | qa_touch.sh | 538 | asserting | - | N1D | F06 |
| TXT-OPEN | term_text_rows.sh | 241 | asserting | - | - | F06 |
| TXT-OPEN | term_text_rows.sh | 242 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 262 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 263 | manual | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 264 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 109 | asserting | - | - | F06 |
| TXT0 | term_text_rows.sh | 273 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 123 | asserting | - | - | F06 |
| TXT1 | term_text_rows.sh | 281 | asserting | - | - | F06 |
| TXT2 | term_text_rows.sh | 288 | asserting | - | - | F06 |
| TXT3 | term_text_rows.sh | 301 | asserting | - | - | F06 |
| TXT3 | term_text_selftest.sh | 106 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 365 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 371 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 101 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 121 | asserting | - | - | F06 |
| TXT5 | term_text_rows.sh | 314 | manual | - | - | F06 |
| TXT5 | term_text_rows.sh | 315 | asserting | - | - | F06 |
| UX1-BINARY | ux1_rows.sh | 205 | manual | - | U2 (proximity) | UX1 |
| UX1-LINK | ux1_rows.sh | 208 | manual | - | U2 (proximity) | UX1 |
| UX1-MENU | ux1_rows.sh | 149 | manual | - | UX1_W | UX1 |
| UX1-MENU | ux1_rows.sh | 151 | asserting | - | UX1_N | UX1 |
| UX1-MENU | ux1_rows.sh | 153 | manual | - | UX1_N (proximity) | UX1 |
| UX1-MENU-BAR | ux1_rows.sh | 117 | asserting | - | MG | UX1 |
| UX1-SETTINGS | ux1_rows.sh | 158 | manual | - | UX1_N (proximity) | UX1 |
| UX1-WELCOME | ux1_rows.sh | 181 | manual | - | - | UX1 |
| UX1-WELCOME | ux1_rows.sh | 183 | asserting | - | T3 | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 191 | asserting | - | U2 | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 193 | manual | - | U2 | UX1 |
| UX1-WELCOME2 | ux1_rows.sh | 198 | manual | - | U2 (proximity) | UX1 |
| UX2-CHROME | ux2_rows.sh | 186 | asserting | - | - | UX2 |
| UX2-CLIPARROW | ux2_rows.sh | 238 | manual | - | - | UX2 |
| UX2-EXITS | ux2_rows.sh | 135 | asserting | - | - | UX2 |
| UX2-KBSHIFT | ux2_rows.sh | 173 | asserting | - | MOPEN (proximity) | UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 151 | asserting | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 153 | manual | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 149 | asserting | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-SETTINGS | ux2_rows.sh | 243 | manual | - | - | UX2 |
| W01 | gate_walk.sh | 159 | asserting | - | - | R20 |
| W01-NODES | gate_walk.sh | 161 | asserting | - | - | R20 |
| W02 | gate_walk.sh | 162 | asserting | - | - | R20 |
| W02-NODES | gate_walk.sh | 164 | asserting | - | - | R20 |
| W03 | gate_walk.sh | 165 | asserting | - | - | R20 |
| W03-NODES | gate_walk.sh | 167 | asserting | - | - | R20 |
| W04 | gate_walk.sh | 168 | asserting | - | - | R20 |
| W04-NODES | gate_walk.sh | 170 | asserting | - | - | R20 |
| W05 | gate_walk.sh | 180 | asserting | - | - | R20 |
| W05-NODES | gate_walk.sh | 182 | asserting | - | - | R20 |
| W06 | gate_walk.sh | 183 | asserting | - | - | R20 |
| W06-NODES | gate_walk.sh | 186 | asserting | - | - | R20 |
| W07 | gate_walk.sh | 187 | asserting | - | - | R20 |
| W07-NODES | gate_walk.sh | 189 | asserting | - | - | R20 |
| W08 | gate_walk.sh | 191 | asserting | - | - | R20 |
| W08-SETTINGS-CLOSED | gate_walk.sh | 195 | asserting | - | - | R20 |
| W08-THEME-PIXELS | gate_walk.sh | 193 | asserting | - | - | R20 |
| W10 | gate_walk.sh | 204 | asserting | - | - | R20 |
| W10-BANNER-IME | gate_walk.sh | 206 | asserting | - | - | R20 |
| W10-BANNER-IME | gate_walk.sh | 224 | manual | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 214 | manual | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 217 | asserting | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 225 | manual | - | - | R20 |
| W11 | gate_walk.sh | 230 | asserting | - | - | R20 |
| W11-NODES | gate_walk.sh | 232 | asserting | - | - | R20 |
| W11-TERMINAL-CLOSED | gate_walk.sh | 228 | asserting | - | - | R20 |
| W12 | gate_walk.sh | 239 | asserting | - | - | R20 |
| W12-ARABIC-SAVED | gate_walk.sh | 248 | asserting | - | ARN | R20 |
| W12-EDITOR-FOCUS | gate_walk.sh | 235 | asserting | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 339 | manual | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 341 | asserting | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 344 | asserting | - | - | R20 |
| W14-REGRESSION | gate_walk.sh | 322 | asserting | - | - | R20 |
| WEL1 | qa_touch.sh | 551 | asserting | - | VIEWDOC_OK (proximity) | UX1 |
| WEL2 | qa_touch.sh | 570 | asserting | - | - | UX1 |
| WELCOME-TAB | r12_rows.sh | 125 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 152 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 154 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 156 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 1200 | asserting | - | SB1H (proximity) | UX1 |
