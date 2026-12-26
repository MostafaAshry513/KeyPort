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

Counts, computed from the rows below: 696 carry a guard, 299 derived, 397 proximity (57%), and 20 of the proximity rows name the default the row does read. Of the derived rows, 54 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 2023 rows below, 1670 name a step, 7 say ambiguous with the rows that name the id and no step, 7 say CONFLICT, and 339 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 1137 | asserting | - | - | F03 |
| AB1 | qa_touch.sh | 1139 | manual | - | - | F03 |
| AB2 | qa_touch.sh | 1145 | asserting | - | AB2N | F03 |
| AB2 | qa_touch.sh | 1147 | manual | - | AB2N (proximity) | F03 |
| AB3 | qa_touch.sh | 1154 | asserting | - | AB3N | F03 |
| AB3 | qa_touch.sh | 1156 | manual | - | AB3N (proximity) | F03 |
| AB4 | qa_touch.sh | 1163 | asserting | - | AB3R | F03 |
| AB4 | qa_touch.sh | 1165 | manual | - | AB3R (proximity) | F03 |
| AB5 | qa_touch.sh | 1169 | asserting | - | AB3R (proximity) | F03 |
| ACCEPT-AL | accept_rows.sh | 237 | asserting | - | - | R02 |
| ACCEPT-CLEAN | accept_rows.sh | 187 | asserting | - | - | R02 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 835 | manual | - | - | F13 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 837 | manual | - | - | F13 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 839 | asserting | - | - | F13 |
| ACCEPT-ESC | accept_rows.sh | 209 | asserting | - | - | R02 |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 218 | asserting | - | - | R02 |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 301 | asserting | - | - | R02 |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 741 | asserting | - | - | R02 |
| ACCEPT-FILE | accept_rows.sh | 303 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 309 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 311 | manual | - | - | R02 |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 329 | manual | - | - | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 227 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 229 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 251 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 253 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FUZZY | accept_rows.sh | 247 | asserting | - | - | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 209 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 211 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 307 | asserting | - | - | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 341 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 343 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 345 | asserting | - | IMEV_WINTOP | R02 |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 353 | asserting | - | G3 | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 295 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 297 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 299 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 192 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 200 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 202 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-IN-FIDELITY | completion_ime_rows.sh | 427 | manual | - | INF_PFX (proximity; the row reads INF_KP) | R02 |
| ACCEPT-IN-FIDELITY | completion_ime_rows.sh | 429 | asserting | - | INF_PFX (proximity) | R02 |
| ACCEPT-MID | accept_rows.sh | 276 | asserting | - | - | R02 |
| ACCEPT-MID-OTHER | accept_rows.sh | 292 | asserting | - | - | R02 |
| ACCEPT-NEG | completion_ime_rows.sh | 217 | asserting | - | POPUP_OK (proximity) | F05 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 875 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 877 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 879 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 883 | asserting | - | PAL_DECOY | R02 |
| ACCEPT-PALETTE-RANK-CTRL | completion_ime_rows.sh | 895 | manual | fuzzy-rank-by-length.patch | PR_NS | R02 |
| ACCEPT-PALETTE-RANK-CTRL | completion_ime_rows.sh | 897 | control | fuzzy-rank-by-length.patch | PR_FUZZY | R02 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 170 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 172 | manual | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 363 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 365 | manual | - | - | R02 |
| ACCEPT-PY | accept_rows.sh | 379 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 395 | manual | - | PYL2 (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 397 | asserting | - | PYL2 (proximity) | F05 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 493 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 495 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 498 | asserting | - | CKC | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 500 | manual | - | CKC (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 696 | manual | - | OCT_END (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 698 | manual | - | OCT_END (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 700 | asserting | - | - | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 702 | asserting | - | - | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 704 | asserting | - | PFZ_FZN | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 623 | manual | - | MDT_POP1 (proximity) | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 625 | manual | - | MDT_POP1 (proximity) | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 629 | asserting | - | MDT_J1 | R02 |
| ACCEPT-PY-OK | accept_rows.sh | 380 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 412 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 414 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 375 | manual | - | POPUP_OK | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 377 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 379 | asserting | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 668 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 670 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 672 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 674 | asserting | - | OCT_END | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 486 | manual | - | - | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 488 | asserting | - | PY_J | R02 |
| ACCEPT-PY-SIG-CTRL | completion_ime_rows.sh | 803 | manual | - | C_NS | R02 |
| ACCEPT-PY-SIG-CTRL | completion_ime_rows.sh | 805 | control | - | C_ROOT | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 778 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 780 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 782 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 784 | asserting | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 739 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 741 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 743 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 746 | asserting | - | - | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 570 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 573 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 576 | asserting | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 580 | asserting | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 582 | asserting | - | TPUB_J | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 571 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 574 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 577 | manual | - | PYT_KP (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 585 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 587 | asserting | - | TKH | R02 |
| ACCEPT-PY-Z | accept_rows.sh | 381 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 425 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 427 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-RESTART | accept_rows.sh | 200 | asserting | - | - | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 613 | asserting | - | RP_POS_AFTER | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 618 | manual | - | RP_POS_AFTER (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 730 | asserting | - | FM1 (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 732 | manual | - | FM1 (proximity) | R02 |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 302 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 304 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 277 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 279 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 290 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 292 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 169 | asserting | - | - | - |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 405 | asserting | - | - | R02 |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 425 | asserting | - | - | R02 |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 542 | asserting | - | FLOORPX | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 606 | asserting | - | TALLIDX (proximity) | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 608 | manual | - | TALLIDX (proximity) | R02 |
| ACCEPT-TAB | accept_rows.sh | 264 | asserting | - | - | R02 |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 317 | asserting | - | - | R02 |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 238 | asserting | - | POPUP_OK | R02 |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 240 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-Z | accept_rows.sh | 228 | asserting | - | - | R02 |
| ACCEPT-ZZ | accept_rows.sh | 256 | asserting | - | - | R02 |
| AF-FIRSTOPEN | r03_tab_rows.sh | 172 | asserting | - | - | - |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 218 | asserting | - | - | - |
| ALL | run_f01_f22.sh | 2590 | manual | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2592 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2594 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2596 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2598 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2600 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 614 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 616 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 632 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 639 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 643 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 762 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 764 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 766 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 775 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2783 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2787 | manual | - | ANR_C (proximity) | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2789 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2791 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2801 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2803 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 73 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2830 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2834 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2844 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2846 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 364 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 385 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 386 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 387 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| APPLET-CORE | term_applets_rows.sh | 78 | asserting | - | - | F06 |
| APPLET-HASH | term_applets_rows.sh | 87 | asserting | - | - | F06 |
| APPLET-TEXT | term_applets_rows.sh | 82 | asserting | - | - | F06 |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 361 | manual | - | - | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 369 | manual | - | - | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 371 | manual | - | ARPRE | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 373 | asserting | - | ARPRE (proximity) | - |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 420 | manual | - | - | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 422 | manual | - | - | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 424 | manual | - | MCPRE | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 426 | asserting | - | MC_ENX | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 428 | manual | - | MC_ENX (proximity) | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 430 | asserting | - | MC_ENX (proximity) | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 432 | asserting | - | MC_ENX | R07 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 313 | manual | - | - | - |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 315 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 255 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 260 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 280 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 282 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 191 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 447 | manual | - | ARS (proximity) | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 449 | manual | - | ARS (proximity) | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 434 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 451 | manual | - | ARS (proximity) | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 355 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 357 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 375 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 377 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 379 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 364 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 366 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 264 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 266 | asserting | - | - | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 72 | manual | - | - | - |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 265 | asserting | - | CC2 | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 73 | manual | - | - | - |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 274 | asserting | - | CC2 | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 77 | manual | - | - | - |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 322 | asserting | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 75 | manual | - | - | - |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 293 | control | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 74 | manual | - | - | - |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 282 | asserting | - | CC2 | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 68 | manual | - | - | - |
| BAR-FIXTURE | bar_clipboard_rows.sh | 209 | asserting | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 76 | manual | - | - | - |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 312 | asserting | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 78 | manual | - | - | - |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 353 | asserting | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 70 | manual | - | - | - |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 234 | control | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 69 | manual | - | - | - |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 223 | control | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 71 | manual | - | - | - |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 240 | manual | - | - | - |
| BC0 | breadcrumb_rows.sh | 200 | manual | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 212 | asserting | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 218 | asserting | - | - | R13 |
| BC1 | breadcrumb_rows.sh | 175 | asserting | - | - | R13 |
| BC2 | breadcrumb_rows.sh | 180 | asserting | - | - | R13 |
| BC3 | breadcrumb_rows.sh | 185 | asserting | - | - | R13 |
| BC4 | breadcrumb_rows.sh | 190 | asserting | - | - | R13 |
| BC5 | breadcrumb_rows.sh | 225 | asserting | - | - | R13 |
| BCPRE | breadcrumb_rows.sh | 170 | asserting | - | - | R13 |
| BIG-CAP | bigfile_rows.sh | 646 | asserting | - | BIG_SIZE | R01a |
| BIG-CAP-GOTO | bigfile_rows.sh | 1058 | asserting | - | KENTER (proximity; the row reads BIG_SIZE) | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 898 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 805 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 822 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 827 | asserting | - | - | R01a |
| BOOT | preview_scale.sh | 201 | asserting | - | - | - |
| BOOT | r12_rows.sh | 139 | asserting | - | - | - |
| BOOT | r12_rows.sh | 167 | asserting | - | BOOT_ROWS (proximity) | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 319 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 352 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 333 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 241 | asserting | - | PRE | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 287 | manual | - | CH (proximity) | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 289 | asserting | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 306 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 310 | asserting | - | - | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 298 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 302 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 361 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 368 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 374 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 376 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 341 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 489 | asserting | - | ED00 (proximity; the row reads ANRROW) | F08 |
| CLOBBER-CTRL | clobber_rows.sh | 115 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 126 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 174 | control | - | - | F19 |
| CLOBBER-NOSAVE | clobber_rows.sh | 142 | asserting | - | - | F19 |
| CLOBBER-OPEN | clobber_rows.sh | 130 | asserting | - | - | F19 |
| CLOBBER-PUSH | clobber_rows.sh | 112 | asserting | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 157 | manual | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 168 | asserting | - | - | F19 |
| CLOSE1 | qa_touch.sh | 579 | asserting | - | - | F01 |
| COLD-TYPE-CTL | caret_rows.sh | 1200 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1208 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1202 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1204 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1206 | asserting | - | - | R06 |
| COPYCTL | r05_copy_rows.sh | 151 | control | - | COPY_OFF (proximity) | - |
| COPYCTL | r05_copy_rows.sh | 154 | manual | - | COPY_OFF (proximity) | - |
| CT-ALL | close_tabs_rows.sh | 144 | asserting | - | - | F01 |
| CT-ARM | close_tabs_rows.sh | 119 | asserting | - | - | F01 |
| CT-CLOSED | close_tabs_rows.sh | 132 | asserting | - | - | F01 |
| CT-OPEN | close_tabs_rows.sh | 103 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CT-OPEN | close_tabs_rows.sh | 108 | asserting | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CWD-AFTER | term_cwd_identity.sh | 256 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 206 | asserting | - | - | F12 |
| D01 | diff_frames.sh | 208 | asserting | - | - | F12 |
| D02 | diff_frames.sh | 212 | asserting | - | - | F12 |
| D03 | diff_frames.sh | 214 | asserting | - | - | F12 |
| D04 | diff_frames.sh | 225 | asserting | - | - | F12 |
| D05 | diff_frames.sh | 387 | asserting | - | - | F12 |
| D06 | diff_frames.sh | 392 | asserting | - | - | F12 |
| D06P | diff_frames.sh | 395 | asserting | - | - | F12 |
| D08 | diff_frames.sh | 403 | asserting | - | - | F12 |
| D09 | diff_frames.sh | 405 | asserting | - | - | F12 |
| D10 | diff_frames.sh | 407 | asserting | - | - | - |
| D11 | diff_frames.sh | 409 | asserting | - | - | - |
| D13 | diff_frames.sh | 411 | asserting | - | - | - |
| D14 | diff_frames.sh | 445 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 447 | asserting | - | DJFULL (proximity) | F12 |
| DBG-IMEUP | ime_dbg.sh | 137 | asserting | - | - | - |
| DBG-IMEUP | ime_dbg.sh | 149 | manual | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 147 | asserting | - | - | - |
| DBG-POST-SETTINGS | ime_dbg.sh | 151 | manual | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 142 | asserting | - | - | - |
| DBG-TOGGLE | ime_dbg.sh | 150 | manual | - | - | - |
| DBG0 | debug_rows.sh | 156 | manual | - | L1 (proximity) | R14 |
| DBG0 | debug_rows.sh | 210 | asserting | - | - | R14 |
| DBG1 | debug_rows.sh | 157 | manual | - | L1 (proximity) | R14 |
| DBG1 | debug_rows.sh | 396 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 399 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 444 | manual | - | - | R14 |
| DBG1 | debug_rows.sh | 445 | asserting | - | - | R14 |
| DBG1-CONTROL | debug_rows.sh | 158 | manual | - | DBG_EXPECT_RED | R14 |
| DBG1-CONTROL | debug_rows.sh | 397 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1-CONTROL | debug_rows.sh | 400 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG2 | debug_rows.sh | 159 | manual | - | DBG_EXPECT_RED | R14 |
| DBG2 | debug_rows.sh | 447 | manual | - | - | R14 |
| DBG2 | debug_rows.sh | 448 | asserting | - | - | R14 |
| DBG3 | debug_rows.sh | 160 | manual | - | DBG_EXPECT_RED | R14 |
| DBG3 | debug_rows.sh | 402 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 404 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 450 | manual | - | - | R14 |
| DBG3 | debug_rows.sh | 451 | asserting | - | - | R14 |
| DBG3-CONTROL | debug_rows.sh | 405 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 161 | manual | - | DBG_EXPECT_RED | R14 |
| DBG4 | debug_rows.sh | 409 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 412 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 454 | manual | - | - | R14 |
| DBG4 | debug_rows.sh | 457 | asserting | - | - | R14 |
| DBG4-CONTROL | debug_rows.sh | 413 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 162 | manual | - | DBG_EXPECT_RED | R14 |
| DBG5 | debug_rows.sh | 410 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 438 | asserting | - | - | R14 |
| DBG5 | debug_rows.sh | 455 | manual | - | - | R14 |
| DBG5 | debug_rows.sh | 470 | asserting | - | - | R14 |
| DBG5-CONTROL | debug_rows.sh | 439 | asserting | - | - | R14 |
| DBG6 | debug_rows.sh | 163 | manual | - | DBG_EXPECT_RED | R14 |
| DBG6 | debug_rows.sh | 415 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG6 | debug_rows.sh | 417 | asserting | - | DBG_EXPECT_RED (proximity; the row reads N1) | R14 |
| DBG6 | debug_rows.sh | 459 | manual | - | - | R14 |
| DBG6 | debug_rows.sh | 460 | asserting | - | - | R14 |
| DBG6-CONTROL | debug_rows.sh | 418 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 164 | manual | - | DBG_EXPECT_RED | R14 |
| DBG7 | debug_rows.sh | 421 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 423 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 462 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 463 | asserting | - | - | R14 |
| DBG7-CONTROL | debug_rows.sh | 424 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 165 | manual | - | DBG_EXPECT_RED | R14 |
| DBG8 | debug_rows.sh | 427 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 429 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 465 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 466 | asserting | - | - | R14 |
| DBG8-CONTROL | debug_rows.sh | 430 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 166 | manual | - | DBG_EXPECT_RED | R14 |
| DBG9 | debug_rows.sh | 433 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 435 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 468 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 469 | asserting | - | - | R14 |
| DBG9-CONTROL | debug_rows.sh | 436 | asserting | - | - | R14 |
| DEND | diff_frames.sh | 469 | asserting | - | - | F12 |
| DF-KEY | diff_frames.sh | 152 | asserting | - | - | F12 |
| DF-SSH | diff_frames.sh | 157 | asserting | - | - | F12 |
| DFIT | diff_frames.sh | 335 | asserting | - | - | F12 |
| DFS13A | diff_frames.sh | 381 | asserting | - | - | F12 |
| DFS13B | diff_frames.sh | 376 | asserting | - | - | F12 |
| DIMS | diff_frames.sh | 202 | asserting | - | - | F12 |
| DIRTY1 | qa_touch.sh | 1119 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 433 | manual | - | - | R11 |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 444 | asserting | - | - | R11 |
| DJSTEP | diff_frames.sh | 442 | asserting | - | DJFULL | F12 |
| DLAND | diff_frames.sh | 368 | asserting | - | - | F12 |
| DMENU | diff_frames.sh | 220 | asserting | - | - | F12 |
| DOC | preview_scale.sh | 110 | asserting | - | - | - |
| DOC-INTENT | doc_intent_rows.sh | 60 | asserting | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 65 | manual | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 68 | manual | - | - | F03 |
| DOPEN | lib/openfile.inc.sh | 135 | asserting | - | DOPEN_WRITTEN (proximity) | R13 |
| DPAGE | diff_frames.sh | 462 | asserting | - | - | F12 |
| DSTATE1 | diff_frames.sh | 477 | asserting | - | - | F12 |
| DSTATE2 | diff_frames.sh | 479 | asserting | - | - | F12 |
| DSTATE3 | diff_frames.sh | 485 | asserting | - | - | F12 |
| DSTATE4 | diff_frames.sh | 488 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 184 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 185 | asserting | - | - | F12 |
| EF01 | qa_features.sh | 69 | asserting | - | - | F10 |
| EF02 | qa_features.sh | 71 | asserting | - | - | F10 |
| EF03 | qa_features.sh | 73 | asserting | - | - | F10 |
| EF03b | qa_features.sh | 75 | asserting | - | - | - |
| EF04 | qa_features.sh | 77 | asserting | - | - | - |
| EF05 | qa_features.sh | 79 | asserting | - | - | F04 |
| EF06 | qa_features.sh | 81 | asserting | - | - | F10 |
| EF07 | qa_features.sh | 83 | asserting | - | - | F10 |
| EF08 | qa_features.sh | 85 | manual | - | - | - |
| EF08c | qa_features.sh | 89 | asserting | - | - | - |
| EF08e | qa_features.sh | 93 | asserting | - | - | - |
| EF08s | qa_features.sh | 95 | asserting | - | - | - |
| EF08t | qa_features.sh | 97 | asserting | - | - | - |
| EF08u | qa_features.sh | 87 | asserting | - | - | - |
| EF08x | qa_features.sh | 91 | asserting | - | - | - |
| EF09 | qa_features.sh | 181 | manual | - | - | F10 |
| EF09 | qa_features.sh | 183 | asserting | - | - | F10 |
| EF09 | qa_features.sh | 185 | asserting | - | - | F10 |
| EF09-CTL | qa_features.sh | 187 | control | - | - | F10 |
| EF10 | qa_features.sh | 190 | manual | - | - | F10 |
| EF11 | qa_features.sh | 192 | asserting | - | - | - |
| EF12 | qa_features.sh | 195 | asserting | - | - | F08 |
| EF13 | qa_features.sh | 197 | asserting | - | - | F08 |
| EF14 | qa_features.sh | 199 | asserting | - | - | F11 |
| EF15 | qa_features.sh | 201 | manual | - | - | - |
| EF16 | qa_features.sh | 211 | asserting | - | - | - |
| EF17 | qa_features.sh | 213 | asserting | - | - | - |
| EF18 | qa_features.sh | 215 | asserting | - | - | - |
| EF19 | qa_features.sh | 218 | asserting | - | - | F01 |
| EF20 | qa_features.sh | 220 | asserting | - | - | F01 |
| EF24 | qa_features.sh | 101 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 111 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 113 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 108 | asserting | - | - | - |
| EF25 | qa_features.sh | 120 | asserting | - | - | - |
| EF26 | qa_features.sh | 122 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 979 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 104 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 123 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 77 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 193 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 252 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 583 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 870 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 872 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 907 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 270 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 272 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 278 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 282 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 290 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 292 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 302 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 304 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 310 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 962 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 964 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 966 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 968 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 201 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 209 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 215 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 217 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 219 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 223 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 235 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 240 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 246 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 924 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 926 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 928 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 930 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 932 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 905 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2420 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 898 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 900 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 881 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 883 | asserting | - | FRESH_RC (proximity) | - |
| F03 | run_f01_f22.sh | 2390 | asserting | - | - | F03 |
| F03-RESTART-CTL | folder_open_rows.sh | 894 | control | - | WSET_F (proximity) | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 854 | manual | - | - | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 856 | asserting | - | - | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 876 | manual | - | WSET_F | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 878 | asserting | - | WSET_F | F03 |
| F03-TREE-KB-CTL | folder_open_rows.sh | 790 | control | - | - | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 655 | manual | - | IA (proximity) | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 658 | asserting | - | IA | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 701 | manual | - | - | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 704 | asserting | - | - | F03 |
| F03-TREE-KB-FOCUS | folder_open_rows.sh | 600 | asserting | - | - | F03 |
| F03-TREE-KB-HIDE | folder_open_rows.sh | 729 | asserting | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 628 | manual | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 631 | asserting | - | - | F03 |
| F03-TREE-KB-SHOW | folder_open_rows.sh | 577 | asserting | - | - | F03 |
| F04-FIND | run_f01_f22.sh | 1955 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 987 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 989 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 1003 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 1005 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 1007 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 799 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 801 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 846 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 848 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 860 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 873 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 875 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 877 | asserting | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 880 | control | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1950 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1744 | asserting | - | PG | F05 |
| F06-FOCUS | run_f01_f22.sh | 1049 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 1061 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1080 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1083 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1116 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1118 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1120 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1122 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1124 | asserting | - | SSHREC (proximity) | F06 |
| F07-SFTP-LIST | run_f01_f22.sh | 1641 | asserting | - | - | F07 |
| F07-SFTP-SAVE | run_f01_f22.sh | 1653 | asserting | - | - | F07 |
| F08-PALETTE | caret_rows.sh | 546 | manual | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-PALETTE | caret_rows.sh | 548 | asserting | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-RUN | caret_rows.sh | 667 | manual | - | TMARK | F08 |
| F08-RUN | caret_rows.sh | 673 | manual | - | TMARK (proximity) | F08 |
| F08-RUN | caret_rows.sh | 675 | asserting | - | TMARK (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 706 | asserting | - | ROWS0 (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 721 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 731 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 733 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 738 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 740 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 742 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 750 | manual | - | - | F08 |
| F08-RUN-CTL | caret_rows.sh | 753 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2394 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1714 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1716 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1698 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1700 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1689 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1722 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1881 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1880 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1936 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1938 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1940 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1942 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1945 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1878 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1879 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1947 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1735 | asserting | - | PG | F10 |
| F10-WRAP | run_f01_f22.sh | 1912 | manual | - | TAPSET (proximity) | F10 |
| F10-WRAP | run_f01_f22.sh | 1914 | asserting | - | TAPSET (proximity) | F10 |
| F10-WRAP | run_f01_f22.sh | 1916 | asserting | - | TAPSET (proximity) | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1918 | control | - | TAPSET (proximity) | F10 |
| F11-BRACKET | run_f01_f22.sh | 1784 | asserting | - | PRE | F11 |
| F11-JSON | run_f01_f22.sh | 1780 | asserting | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1766 | manual | - | PANEL | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1768 | manual | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1770 | asserting | - | PRE (proximity) | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1772 | asserting | - | PRE (proximity) | F11 |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1670 | asserting | - | - | F19 |
| F12-REMOTE-END | run_f01_f22.sh | 1660 | asserting | - | - | F19 |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1666 | asserting | - | - | F19 |
| F13-C | f13_grammar_rows.sh | 255 | asserting | - | - | F13 |
| F13-CPP | f13_grammar_rows.sh | 256 | asserting | - | - | F13 |
| F13-DOCKER | f13_grammar_rows.sh | 258 | asserting | - | - | F13 |
| F13-GIT-LIST | run_f01_f22.sh | 1675 | asserting | - | - | F12 |
| F13-GO | f13_grammar_rows.sh | 250 | asserting | - | - | F13 |
| F13-JSX | f13_grammar_rows.sh | 263 | asserting | - | - | F13 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1795 | asserting | - | - | F12 |
| F13-RB-CMT | f13_grammar_rows.sh | 297 | asserting | - | - | F13 |
| F13-RB-CTRL | f13_grammar_rows.sh | 328 | control | comment-off.patch | CC_RUBY | F13 |
| F13-RB-SCOPE | f13_grammar_rows.sh | 280 | asserting | - | - | F13 |
| F13-RB-TOGGLE | f13_grammar_rows.sh | 301 | asserting | - | - | F13 |
| F13-REAPPLY | f13_grammar_rows.sh | 409 | asserting | - | - | F13 |
| F13-REAPPLY | f13_grammar_rows.sh | 412 | asserting | - | - | F13 |
| F13-RS | f13_grammar_rows.sh | 257 | asserting | - | - | F13 |
| F13-RUBY | f13_grammar_rows.sh | 259 | asserting | - | - | F13 |
| F13-SQL | f13_grammar_rows.sh | 254 | asserting | - | - | F13 |
| F13-TOML | f13_grammar_rows.sh | 253 | asserting | - | - | F13 |
| F13-TS | f13_grammar_rows.sh | 251 | asserting | - | - | F13 |
| F13-TSX | f13_grammar_rows.sh | 262 | asserting | - | - | F13 |
| F13-YAML | f13_grammar_rows.sh | 252 | asserting | - | - | F13 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 368 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 364 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 344 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 349 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 374 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1822 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1824 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1869 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1871 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1873 | asserting | - | FB | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 298 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 314 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 325 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 340 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 346 | asserting | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 299 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 315 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 326 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 341 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 359 | asserting | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 327 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 342 | manual | - | LSP_LOG_ON | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 366 | manual | - | - | F14 |
| F14-HOVER | run_f01_f22.sh | 1814 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1816 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 298 | manual | - | - | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 353 | asserting | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 299 | manual | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 405 | asserting | - | DRAWN_N (proximity) | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 300 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 369 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 381 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 383 | manual | - | DRAWN_N | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 301 | manual | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 432 | manual | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 441 | asserting | - | SKIP_SAME | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 302 | manual | - | - | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 459 | asserting | - | COPIES | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 461 | manual | - | COPIES (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1828 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1832 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1835 | asserting | - | RDLG | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 445 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 464 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 485 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 505 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 535 | asserting | - | R0 | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 446 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 465 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 486 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 506 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 548 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 562 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 582 | asserting | - | R1 | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 447 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 466 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 487 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 507 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 549 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 601 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 611 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 622 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 643 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 656 | asserting | - | T0 | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 448 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 467 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 488 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 508 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 550 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 602 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 612 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 623 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 645 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 671 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 681 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 694 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 719 | asserting | - | C0 | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 352 | manual | - | - | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 369 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 380 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 403 | asserting | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 353 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 370 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 381 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 416 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 430 | asserting | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 354 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 448 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 454 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 463 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 476 | asserting | - | - | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1629 | asserting | - | - | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1847 | manual | - | RDLG (proximity) | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1849 | asserting | - | RDLG (proximity) | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1855 | manual | - | - | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1857 | asserting | - | - | F15 |
| F16 | run_f01_f22.sh | 1634 | asserting | - | - | R02 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 426 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 434 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 441 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 521 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 526 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 540 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 494 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 500 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 508 | asserting | - | - | F16 |
| F16-PREVIEW-AUTOLINK | f16_preview_rows.sh | 328 | asserting | - | - | F16 |
| F16-PREVIEW-BLOCKS | f16_preview_rows.sh | 231 | asserting | - | - | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 476 | manual | - | SW (proximity) | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 482 | asserting | - | SW (proximity) | F16 |
| F16-PREVIEW-CONTROL | f16_preview_rows.sh | 219 | asserting | - | - | F16 |
| F16-PREVIEW-ESC | f16_preview_rows.sh | 239 | asserting | - | - | F16 |
| F16-PREVIEW-FENCE | f16_preview_rows.sh | 310 | asserting | - | - | F16 |
| F16-PREVIEW-FILE | f16_preview_rows.sh | 198 | asserting | - | - | F16 |
| F16-PREVIEW-FIXTURE | f16_preview_rows.sh | 167 | asserting | - | DEV_LONG | F16 |
| F16-PREVIEW-HARDBREAK | f16_preview_rows.sh | 340 | asserting | - | - | F16 |
| F16-PREVIEW-HEADING | f16_preview_rows.sh | 225 | asserting | - | - | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 410 | asserting | - | IBAD | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 412 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-INLINE | f16_preview_rows.sh | 335 | asserting | - | - | F16 |
| F16-PREVIEW-ORDERED | f16_preview_rows.sh | 319 | asserting | - | - | F16 |
| F16-PREVIEW-QUOTE | f16_preview_rows.sh | 315 | asserting | - | - | F16 |
| F16-PREVIEW-RAWHTML | f16_preview_rows.sh | 346 | asserting | - | - | F16 |
| F16-PREVIEW-REFLINK | f16_preview_rows.sh | 324 | asserting | - | - | F16 |
| F16-PREVIEW-RULE | f16_preview_rows.sh | 306 | asserting | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 359 | manual | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 371 | asserting | - | - | F16 |
| F16-PREVIEW-SETEXT | f16_preview_rows.sh | 302 | asserting | - | - | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 454 | manual | - | - | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 466 | asserting | - | SW | F16 |
| F17-SETTINGS | run_f01_f22.sh | 1012 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1025 | manual | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-THEME | run_f01_f22.sh | 1027 | asserting | - | TQB1 (proximity) | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1035 | manual | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1037 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1039 | asserting | - | - | ambiguous (F02, F17) |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1041 | asserting | - | - | ambiguous (F02, F17) |
| F18-BRACKET | run_f01_f22.sh | 1968 | manual | - | BJ | F18 |
| F18-BRACKET | run_f01_f22.sh | 1970 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1987 | manual | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1989 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1993 | asserting | - | OFP | F18 |
| F19-CRLF | f19_pair.inc.sh | 166 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 168 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 170 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 172 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 174 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 176 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 178 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 180 | asserting | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 136 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 138 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 140 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 145 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 147 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 149 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 151 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 153 | asserting | - | - | F19 |
| F19-LOCAL-CRLF | run_f01_f22.sh | 1998 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 2004 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1141 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1143 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1145 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1162 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1164 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1166 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1168 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 303 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 305 | asserting | - | KP | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 307 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 309 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 311 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 319 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 325 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 331 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 369 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 371 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 373 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 375 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 377 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 380 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 384 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 386 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 388 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 1015 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 889 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 887 | asserting | - | FRESH_RC (proximity) | F21 |
| FIXTURE | r11a_hunk_rows.sh | 231 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 233 | asserting | - | - | - |
| FIXTURE | r11a_newfile_rows.sh | 131 | asserting | - | - | - |
| FIXTURE | r11a_partial_rows.sh | 161 | asserting | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 468 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 416 | asserting | - | - | - |
| FO-FILE | folder_open_rows.sh | 346 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-FILE | folder_open_rows.sh | 350 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-FILE | folder_open_rows.sh | 363 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 367 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 376 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 414 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 422 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 425 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 434 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 345 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-OPEN | folder_open_rows.sh | 349 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-OPEN | folder_open_rows.sh | 362 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 365 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 375 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 394 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 396 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 433 | manual | - | - | F03 |
| FO-OPEN-CTL | folder_open_rows.sh | 447 | control | - | - | F03 |
| FOCUSCTL | r06_focus_rows.sh | 182 | control | - | FOCUS_OFF | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 100 | manual | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 106 | asserting | - | AFG | - |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 107 | asserting | - | AFG | - |
| FOLD-SCROLL | fold_mc_rows.sh | 284 | manual | - | - | - |
| FOLD0 | fold_rows.sh | 237 | asserting | - | AFG (proximity) | R13 |
| FOLD1 | fold_rows.sh | 244 | asserting | - | AFG (proximity) | R13 |
| FOLD10 | fold_rows.sh | 298 | asserting | - | - | R13 |
| FOLD11 | fold_rows.sh | 303 | asserting | - | - | R13 |
| FOLD12-CARET | fold_rows.sh | 338 | asserting | - | - | R13 |
| FOLD12-DOWN | fold_rows.sh | 332 | asserting | - | FIXTAB | R13 |
| FOLD12-FOLD | fold_rows.sh | 327 | asserting | - | FIXTAB | R13 |
| FOLD12-MARKER | fold_rows.sh | 334 | asserting | - | FIXTAB | R13 |
| FOLD12-UNFOLD | fold_rows.sh | 329 | asserting | - | FIXTAB | R13 |
| FOLD13 | fold_rows.sh | 344 | asserting | - | - | R13 |
| FOLD14 | fold_rows.sh | 350 | asserting | - | - | R13 |
| FOLD2 | fold_rows.sh | 249 | asserting | - | AFG (proximity) | R13 |
| FOLD3-REPLACE | fold_rows.sh | 256 | asserting | - | - | R13 |
| FOLD3-TYPE | fold_rows.sh | 254 | asserting | - | - | R13 |
| FOLD4 | fold_rows.sh | 261 | asserting | - | - | R13 |
| FOLD5 | fold_rows.sh | 268 | asserting | - | - | R13 |
| FOLD6 | fold_rows.sh | 273 | asserting | - | - | R13 |
| FOLD7 | fold_rows.sh | 278 | asserting | - | - | R13 |
| FOLD8 | fold_rows.sh | 284 | asserting | - | - | R13 |
| FOLD9 | fold_rows.sh | 289 | asserting | - | - | R13 |
| FR-MC | fold_mc_rows.sh | 303 | asserting | - | - | - |
| G0 | qa_guest2.sh | 84 | asserting | - | - | - |
| G0 | qa_guest2.sh | 85 | asserting | - | - | - |
| G0b | qa_guest2.sh | 89 | asserting | - | - | - |
| G1 | qa_guest2.sh | 108 | asserting | - | - | - |
| G1b | qa_guest2.sh | 113 | asserting | - | - | - |
| G2 | qa_guest2.sh | 119 | asserting | - | - | - |
| G2 | qa_guest2.sh | 121 | asserting | - | - | - |
| G3 | qa_guest2.sh | 129 | asserting | - | - | - |
| G4 | qa_guest2.sh | 173 | asserting | - | - | - |
| GAP-APK-ABI | gap_rows.sh | 395 | asserting | - | FD2 (proximity) | - |
| GAP-APK-ABI | gap_rows.sh | 397 | manual | - | FD2 (proximity) | - |
| GAP-FLING | gap_rows.sh | 272 | manual | - | FL | - |
| GAP-FLING | gap_rows.sh | 274 | manual | - | MOVED | - |
| GAP-FLING | gap_rows.sh | 276 | asserting | - | MOVED | - |
| GAP-FLING-DRAG | gap_rows.sh | 381 | manual | - | FT2 | - |
| GAP-FLING-DRAG | gap_rows.sh | 383 | manual | - | FT2 (proximity) | - |
| GAP-FLING-DRAG | gap_rows.sh | 385 | asserting | - | FD2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 352 | manual | - | FT2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 360 | asserting | - | MGOK | - |
| GAP-FLING-TWICE | gap_rows.sh | 327 | manual | - | FT2 | - |
| GAP-FLING-TWICE | gap_rows.sh | 329 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 331 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 333 | asserting | - | LNT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 834 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 836 | asserting | - | FSCAT (proximity) | F23 |
| GAP-FS-DENIED | gap_rows.sh | 580 | manual | - | - | F23 |
| GAP-FS-DENIED | gap_rows.sh | 589 | manual | - | - | F23 |
| GAP-FS-DENIED | gap_rows.sh | 591 | asserting | - | FSTERM | F23 |
| GAP-FS-DENIED-PORT | gap_rows.sh | 656 | manual | - | - | F23 |
| GAP-FS-LAND-PANES | gap_rows.sh | 739 | asserting | - | - | F23 |
| GAP-FS-MANIFEST | gap_rows.sh | 551 | asserting | - | - | F23 |
| GAP-FS-PALETTE | gap_rows.sh | 780 | asserting | - | - | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 718 | asserting | - | - | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 720 | manual | - | - | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 771 | asserting | - | - | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 773 | manual | - | - | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 729 | asserting | - | - | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 731 | manual | - | - | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 757 | asserting | - | - | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 759 | manual | - | - | F23 |
| GAP-FS-PROMPT | gap_rows.sh | 568 | asserting | - | - | F23 |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 572 | asserting | - | - | F23 |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 566 | manual | - | - | F23 |
| GAP-FS-READ | gap_rows.sh | 820 | asserting | - | FSCAT | F23 |
| GAP-FS-READ | gap_rows.sh | 825 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 881 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 938 | asserting | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 940 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 942 | asserting | - | FSREVH | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 944 | asserting | - | FSREVZ | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 948 | manual | - | FSREVZ (proximity) | F23 |
| GAP-LINE-JOIN | gap_rows.sh | 408 | asserting | - | CL1 | - |
| GAP-PTY-IME | gap_rows.sh | 429 | manual | - | CL1 (proximity) | - |
| GAP-PTY-IME | gap_rows.sh | 433 | asserting | - | CL1 (proximity) | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 198 | manual | - | - | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 200 | asserting | - | SAME | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 226 | manual | - | CS (proximity) | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 228 | asserting | - | CS (proximity) | - |
| GAP-TERM-BASIC | gap_rows.sh | 452 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 459 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 471 | asserting | - | TB_SKIP | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 214 | manual | - | CS | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 216 | asserting | - | CS | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 175 | manual | - | - | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 177 | asserting | - | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 480 | manual | - | WA0 | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 481 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 484 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 505 | manual | - | PALLEFT | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 508 | manual | - | PALLEFT (proximity) | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 510 | asserting | - | WC1 | - |
| GIT-SCROLL | split_rows.sh | 339 | manual | - | - | F12 |
| GIT-WRAP | split_rows.sh | 344 | manual | - | - | F12 |
| GIT-WRAP-CLIP | split_rows.sh | 416 | manual | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 383 | asserting | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 385 | manual | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 400 | asserting | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 402 | manual | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 410 | asserting | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 412 | manual | - | - | F12 |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 361 | control | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 375 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 377 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 379 | asserting | - | - | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 308 | manual | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 317 | asserting | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 329 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 337 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 346 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 382 | manual | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 389 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-FORCE | gitcmd_rows.sh | 408 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UNMERGED | gitcmd_rows.sh | 398 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UPSTREAM | gitcmd_rows.sh | 420 | asserting | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 285 | manual | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 293 | asserting | - | - | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 549 | manual | - | CD_OK | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 552 | asserting | - | CD_OK (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 578 | manual | - | FWORDS (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 588 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 193 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 196 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 380 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 381 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 382 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 383 | asserting | - | - | F12 |
| GITCMD-KEY | gitcmd_rows.sh | 212 | asserting | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 239 | manual | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 242 | asserting | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 240 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 253 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 256 | asserting | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 265 | manual | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 270 | asserting | - | - | F12 |
| GITCMD-SSH | gitcmd_rows.sh | 215 | asserting | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 485 | manual | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 494 | asserting | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 487 | manual | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 508 | asserting | - | MARK | F12 |
| GITCMD-UNDO-COMMIT | gitcmd_rows.sh | 444 | asserting | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 459 | manual | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 472 | asserting | - | - | F12 |
| GT1 | qa_touch.sh | 785 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 787 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 789 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 791 | asserting | - | - | F01 |
| GT2 | qa_touch.sh | 801 | manual | - | CE2 | F01 |
| GT2 | qa_touch.sh | 803 | manual | - | CE2 (proximity) | F01 |
| GT2 | qa_touch.sh | 805 | asserting | - | CE2 | F01 |
| GT3 | qa_touch.sh | 823 | asserting | - | CE2 (proximity) | F01 |
| GT4 | qa_touch.sh | 828 | asserting | - | - | - |
| GT4 | qa_touch.sh | 830 | manual | - | - | - |
| GT5 | pty_rows.sh | 301 | asserting | - | - | F06 |
| GT5 | pty_rows.sh | 302 | manual | - | - | F06 |
| GT5 | qa_touch.sh | 848 | asserting | - | C1B (proximity) | F06 |
| GT5 | maestro/run_maestro.sh | 224 | asserting | - | TREE (proximity) | F06 |
| GT5b | maestro/run_maestro.sh | 226 | asserting | - | - | - |
| GT5c | qa_touch.sh | 837 | asserting | - | C1B | F06 |
| GT5c | qa_touch.sh | 840 | manual | - | C1B | F06 |
| GT5d | qa_touch.sh | 838 | asserting | - | C1B | F06 |
| GT5d | qa_touch.sh | 841 | manual | - | C1B | F06 |
| GT6 | qa_touch.sh | 857 | manual | - | TP6 | F06 |
| GT6 | qa_touch.sh | 859 | manual | - | TP6 (proximity) | F06 |
| GT6 | qa_touch.sh | 861 | asserting | - | TP6 | F06 |
| GT7 | qa_touch.sh | 865 | asserting | - | B7 | F06 |
| GT8 | qa_touch.sh | 867 | manual | - | B7 | F06b |
| GT8 | maestro/run_maestro.sh | 230 | manual | - | - | F06b |
| GUEST0 | qa_touch.sh | 589 | asserting | - | - | F24 |
| GUEST1 | qa_touch.sh | 597 | asserting | - | - | F24 |
| HF0 | qa_touch.sh | 871 | asserting | - | B7 | F01 |
| HF1 | qa_touch.sh | 873 | asserting | - | B7 | F01 |
| HF2 | qa_touch.sh | 876 | asserting | - | B7 | R15 |
| HF3 | qa_touch.sh | 878 | asserting | - | B7 | R15 |
| HF4 | pty_rows.sh | 308 | asserting | - | - | F06 |
| HF4 | pty_rows.sh | 309 | manual | - | - | F06 |
| HF4 | qa_touch.sh | 886 | manual | - | LB | F06 |
| HF4 | qa_touch.sh | 888 | asserting | - | LB | F06 |
| HF4 | maestro/run_maestro.sh | 225 | asserting | - | - | F06 |
| HF5 | qa_touch.sh | 891 | manual | - | LB (proximity) | F06 |
| HF6 | qa_touch.sh | 893 | asserting | - | LB (proximity) | F08 |
| IDENT-COMPLETE-CONTROL | md_ident_complete_rows.sh | 116 | asserting | - | - | F15 |
| IDENT-COMPLETE-NAME | md_ident_complete_rows.sh | 105 | asserting | - | - | F15 |
| IDENT-FIXTURE | md_ident_complete_rows.sh | 78 | asserting | - | DEV | F15 |
| IDENT-PATH | md_ident_complete_rows.sh | 95 | asserting | - | DEV (proximity) | F15 |
| IDENTITY | preview_scale.sh | 182 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 85 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 89 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 90 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 117 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 124 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 127 | asserting | - | - | - |
| IM-OVERLAY | ime_overlay_rows.sh | 134 | asserting | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 204 | manual | - | - | - |
| IME-KEYS | fold_mc_rows.sh | 206 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 183 | asserting | - | - | - |
| IME-MC | fold_mc_rows.sh | 186 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 223 | asserting | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 225 | manual | - | - | - |
| IME-MC2 | fold_mc_rows.sh | 228 | manual | - | - | - |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 269 | asserting | - | - | - |
| IME-STALE-HIDE | fold_mc_rows.sh | 262 | asserting | - | - | - |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 265 | asserting | - | - | - |
| IME-STALE-TYPE | fold_mc_rows.sh | 248 | asserting | - | - | - |
| IME-TAB | fold_mc_rows.sh | 211 | manual | - | - | - |
| INDENT-SEL-CONTROL | indent_sel_rows.sh | 59 | asserting | - | - | F10 |
| INDENT-SEL-NOSEL | indent_sel_rows.sh | 74 | asserting | - | - | F10 |
| INDENT-SEL-SHIFTTAB | indent_sel_rows.sh | 68 | asserting | - | - | F10 |
| INDENT-SEL-TAB | indent_sel_rows.sh | 64 | asserting | - | - | F10 |
| INSTALL | preview_scale.sh | 178 | asserting | - | - | - |
| JOBS-BG | term_jobs_rows.sh | 69 | asserting | - | - | F06 |
| JOBS-BG-RESUME | term_jobs_rows.sh | 80 | asserting | - | - | F06 |
| JOBS-CTRL-Z | term_jobs_rows.sh | 77 | control | - | - | F06 |
| KB | diff_frames.sh | 502 | asserting | - | - | - |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 211 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 228 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 245 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 251 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 259 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 275 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 281 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 287 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 412 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 415 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-EDITOR | keymap_defaults_rows.sh | 417 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 210 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 227 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 244 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 250 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 258 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 274 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 280 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 286 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 327 | manual | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 329 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 331 | asserting | - | - | R08 |
| KEYMAP-DEFAULTS-ROUTER | keymap_defaults_rows.sh | 333 | asserting | - | - | R08 |
| KFLOW-GRANT | land_keyboard_flow.sh | 704 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 636 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 682 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 647 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 667 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 328 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 330 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 332 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 337 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 339 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 346 | manual | - | - | R15 |
| L1 | landscape_rows.sh | 348 | asserting | - | - | R15 |
| L2 | landscape_rows.sh | 356 | manual | - | - | R15 |
| L2 | landscape_rows.sh | 358 | asserting | - | - | R15 |
| L3 | landscape_rows.sh | 364 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 379 | manual | - | - | R15 |
| L3-BAND | landscape_rows.sh | 381 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 384 | manual | - | - | R15 |
| L3b | landscape_rows.sh | 395 | manual | - | - | - |
| L3b | landscape_rows.sh | 397 | manual | - | - | - |
| L3b | landscape_rows.sh | 399 | asserting | - | - | - |
| L4 | landscape_rows.sh | 404 | manual | - | - | R15 |
| L5 | landscape_rows.sh | 411 | manual | - | - | R13 |
| L5 | landscape_rows.sh | 413 | asserting | - | - | R13 |
| L6 | landscape_rows.sh | 248 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 253 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 258 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 276 | asserting | - | - | R15 |
| L6C | landscape_rows.sh | 523 | manual | - | - | R15 |
| L6C | landscape_rows.sh | 525 | manual | - | - | R15 |
| L7 | landscape_rows.sh | 419 | asserting | - | - | R15 |
| L8 | landscape_rows.sh | 474 | manual | - | WINLEFT (proximity) | R15 |
| L8 | landscape_rows.sh | 476 | manual | - | TR_EDGE | R15 |
| L8 | landscape_rows.sh | 478 | manual | - | TR_EDGE (proximity) | R15 |
| L8 | landscape_rows.sh | 482 | asserting | - | LANDLOG | R15 |
| L8CTL | landscape_rows.sh | 539 | control | - | - | - |
| L9 | landscape_rows.sh | 497 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 499 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 501 | asserting | - | LANDLOG (proximity) | R15 |
| LINK0 | qa_touch.sh | 1026 | asserting | - | - | F24 |
| LINK0b | qa_touch.sh | 1030 | asserting | - | - | F24 |
| LINK0c | qa_touch.sh | 1034 | asserting | - | - | F24 |
| LINK1 | qa_touch.sh | 1094 | asserting | - | - | F24 |
| LINK10 | qa_touch.sh | 1101 | asserting | - | - | F24 |
| LINK2 | qa_touch.sh | 1095 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 1096 | asserting | - | - | F24 |
| LINK4 | qa_touch.sh | 1097 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 1098 | asserting | - | - | F24 |
| LINK6 | qa_touch.sh | 1099 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 1102 | asserting | - | - | F24 |
| LINK8 | qa_touch.sh | 1035 | asserting | - | - | F24 |
| LINK9 | qa_touch.sh | 1041 | asserting | - | - | F24 |
| LS-SHOWN | term_pane_facts.sh | 240 | asserting | - | - | F06 |
| MA01 | maestro/run_maestro.sh | 125 | asserting | - | - | F01 |
| MA02 | maestro/run_maestro.sh | 133 | asserting | - | - | F06 |
| MA03 | maestro/run_maestro.sh | 140 | asserting | - | - | F06 |
| MA04 | maestro/run_maestro.sh | 148 | asserting | - | - | F06 |
| MA04b | maestro/run_maestro.sh | 149 | asserting | - | - | - |
| MA05 | maestro/run_maestro.sh | 166 | asserting | - | - | - |
| MA06 | maestro/run_maestro.sh | 173 | asserting | - | - | F01 |
| MA06b | maestro/run_maestro.sh | 174 | manual | - | - | - |
| MA07 | maestro/run_maestro.sh | 181 | asserting | - | - | F08 |
| MA08 | maestro/run_maestro.sh | 201 | asserting | - | TREE | F03 |
| MA09 | maestro/run_maestro.sh | 208 | asserting | - | TREE (proximity) | R15 |
| MA10 | maestro/run_maestro.sh | 214 | asserting | - | TREE (proximity) | R15 |
| MB1 | qa_touch.sh | 913 | asserting | - | LB (proximity) | UX1 |
| MB2 | qa_touch.sh | 921 | asserting | - | - | UX1 |
| MB3-CLOSE | qa_touch.sh | 935 | asserting | - | - | F06 |
| MB3-OPEN | qa_touch.sh | 930 | asserting | - | - | F06 |
| MC-SCROLL | fold_mc_rows.sh | 277 | asserting | - | - | - |
| MD-IMG-CONTROL | md_image_rows.sh | 222 | asserting | - | - | F16 |
| MD-IMG-DRAWN | md_image_rows.sh | 226 | asserting | - | - | F16 |
| MD-IMG-EDITOR-TEXT | md_image_rows.sh | 240 | asserting | - | - | F16 |
| MD-IMG-ESC | md_image_rows.sh | 294 | asserting | - | SPACE_DEV (proximity) | F16 |
| MD-IMG-FIXTURE | md_image_rows.sh | 158 | asserting | - | MD_B | F16 |
| MD-IMG-MISSING | md_image_rows.sh | 284 | asserting | - | SPACE_DEV (proximity) | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 247 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 249 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 271 | asserting | - | SPACE_DEV | F16 |
| MD-LINK-CONTROL | md_link_rows.sh | 114 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-CONTROL | md_link_rows.sh | 128 | asserting | - | REFUSED (proximity) | F16 |
| MD-LINK-FIXTURE | md_link_rows.sh | 72 | asserting | - | DEV_MD | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 115 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 136 | asserting | - | - | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 106 | manual | - | - | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 108 | asserting | - | REFUSED | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 116 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 143 | asserting | - | - | F16 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 273 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 279 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 282 | manual | - | - | F15 |
| MD-SNIPPET-EDITOR-TEXT | md_snippet_rows.sh | 234 | asserting | - | - | F15 |
| MD-SNIPPET-FIXTURE | md_snippet_rows.sh | 168 | asserting | - | DEV | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 250 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 258 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 261 | manual | - | - | F15 |
| MD-SNIPPET-OPEN | md_snippet_rows.sh | 223 | asserting | - | - | F15 |
| MD-SNIPPET-PICKER | md_snippet_rows.sh | 195 | asserting | - | REFUSED | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 295 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 302 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 305 | manual | - | - | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 351 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 356 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 367 | asserting | - | - | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 369 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 378 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 383 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 394 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 396 | manual | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 323 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 334 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 336 | asserting | - | PY_ITEMS | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 338 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 342 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-TASK-BOX | md_task_rows.sh | 185 | manual | - | - | F16 |
| MD-TASK-BOX | md_task_rows.sh | 187 | asserting | - | - | F16 |
| MD-TASK-EDITOR-TEXT | md_task_rows.sh | 145 | asserting | - | - | F16 |
| MD-TASK-FIXTURE | md_task_rows.sh | 100 | asserting | - | DEV_MD | F16 |
| MD-TASK-NEST | md_task_rows.sh | 195 | manual | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 199 | asserting | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 202 | asserting | - | - | F16 |
| MD-TASK-OPEN | md_task_rows.sh | 158 | asserting | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 230 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 232 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 234 | asserting | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 222 | manual | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 224 | asserting | - | - | F16 |
| NAV1 | qa_touch.sh | 945 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 975 | asserting | - | - | - |
| NAV2 | qa_touch.sh | 977 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 979 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 982 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 992 | asserting | - | NAV2NODES (proximity) | - |
| OPEN | preview_scale.sh | 206 | asserting | - | - | - |
| OPEN | preview_scale.sh | 208 | asserting | - | - | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 490 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 508 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 511 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 514 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 518 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 521 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 525 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 541 | manual | - | - | R11 |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 470 | asserting | - | - | R11 |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 473 | asserting | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 481 | asserting | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 539 | manual | - | - | R11 |
| PALRAIL-CTRL | pal_rail_rows.sh | 184 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 215 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 226 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 256 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 258 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 262 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 265 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 349 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 372 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 375 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 378 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 382 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 385 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 389 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 404 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 290 | asserting | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 299 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 303 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 292 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 294 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 296 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 300 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 304 | manual | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 319 | asserting | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 323 | manual | - | - | R11 |
| PARSE-NOTICE | parse_notice_rows.sh | 230 | manual | - | - | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 241 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 253 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 268 | asserting | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 231 | manual | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 242 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 254 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 276 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 296 | control | - | TABFO (proximity) | F14 |
| PERSIST-KILL-KIND | persist_rows.sh | 296 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 312 | asserting | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 344 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 376 | asserting | - | - | F20 |
| PICKER-CANCEL-RELEASE | picker_guard_rows.sh | 92 | asserting | - | - | F03 |
| PICKER-FILE-CANCEL-RELEASE | picker_guard_rows.sh | 107 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 75 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 78 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 81 | asserting | - | - | F03 |
| PICKER-RESTORE-STRANDED | picker_guard_rows.sh | 145 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 100 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 117 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 119 | asserting | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 123 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 91 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 96 | asserting | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 98 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 99 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 106 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 113 | asserting | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 122 | manual | - | - | F03 |
| PREFLIGHT | preview_scale.sh | 63 | asserting | - | - | - |
| PREFLIGHT | preview_scale.sh | 65 | asserting | - | - | - |
| PREREQ-SSH | run_f01_f22.sh | 1639 | asserting | - | - | - |
| PROBLEM-NEXT | problems_rows.sh | 244 | manual | - | - | F11 |
| PROBLEM-NEXT | problems_rows.sh | 256 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 268 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 290 | asserting | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 245 | manual | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 257 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 269 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 312 | asserting | - | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 246 | manual | - | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 258 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 270 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 322 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 331 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 344 | asserting | - | TABFO (proximity) | F11 |
| PTY0 | pty_rows.sh | 217 | asserting | - | - | F06 |
| PTY0a | pty_rows.sh | 258 | manual | - | T0GOK | F06 |
| PTY0a-hw | pty_rows.sh | 261 | manual | - | T0GOK | F06 |
| PTY0b | pty_rows.sh | 278 | asserting | - | T0GOK (proximity) | F06 |
| PTY0b | pty_rows.sh | 280 | manual | - | - | F06 |
| PTY0f | pty_rows.sh | 234 | asserting | - | HN | F06 |
| PTY0g | pty_rows.sh | 254 | asserting | - | T0GOK | F06 |
| PTY1 | pty_rows.sh | 286 | asserting | - | - | F06 |
| PTY1 | pty_rows.sh | 287 | manual | - | - | F06 |
| PTY10 | pty_rows.sh | 372 | manual | - | - | F06 |
| PTY11-CLOSE | pty_rows.sh | 379 | asserting | - | - | F06 |
| PTY11-REOPEN | pty_rows.sh | 382 | asserting | - | - | F06 |
| PTY12-EXPLORER | pty_rows.sh | 479 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 431 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 433 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 435 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 437 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 462 | manual | - | - | F06 |
| PTY12-KEEP | pty_rows.sh | 483 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 415 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 417 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 419 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 421 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 461 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 449 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 451 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 453 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 455 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 463 | manual | - | - | F06 |
| PTY2 | pty_rows.sh | 294 | asserting | - | - | F06 |
| PTY2 | pty_rows.sh | 295 | manual | - | - | F06 |
| PTY5 | pty_rows.sh | 315 | asserting | - | - | F06 |
| PTY5 | pty_rows.sh | 316 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 328 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 331 | asserting | - | - | F06 |
| PTY6 | pty_rows.sh | 332 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 334 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 336 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 359 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 361 | asserting | - | - | F06 |
| PTY8 | pty_rows.sh | 363 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 365 | manual | - | - | F06 |
| PTY9 | pty_rows.sh | 371 | asserting | - | - | F06 |
| PY0 | python_lsp_rows.sh | 474 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 483 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 500 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 503 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 506 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 544 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 547 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 551 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 571 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 574 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 577 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 588 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 599 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 611 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 614 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 625 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 642 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 651 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 661 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 1110 | asserting | - | - | F03 |
| R-ARM | qa_release.sh | 95 | asserting | - | - | - |
| R-ARM1 | qa_release.sh | 88 | asserting | - | - | - |
| R-ARM1b | qa_release.sh | 89 | asserting | - | - | - |
| R-ARM2 | qa_release.sh | 91 | asserting | - | - | - |
| R-ENC | restore_enc_rows.sh | 312 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 314 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 316 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 337 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 339 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 341 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 343 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 351 | manual | - | - | - |
| R-ENC | restore_enc_rows.sh | 353 | asserting | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 513 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 518 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 524 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 527 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 546 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 549 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 552 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 555 | manual | - | - | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 579 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 583 | manual | - | CSMARK (proximity) | - |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 585 | asserting | - | CSMARK (proximity) | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 445 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 448 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 451 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 454 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 457 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 460 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 463 | manual | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 466 | asserting | - | - | - |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 470 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 397 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 406 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 409 | manual | - | - | - |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 412 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 482 | manual | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 489 | asserting | - | - | - |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 492 | manual | - | - | - |
| R-ENC-STATUS | restore_enc_rows.sh | 368 | manual | - | RS | - |
| R-ENC-STATUS | restore_enc_rows.sh | 370 | manual | - | RS (proximity) | - |
| R-ENC-STATUS | restore_enc_rows.sh | 372 | asserting | - | RS (proximity) | - |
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
| R01-SAF-12MB | run_f01_f22.sh | 1611 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1617 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1619 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1589 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1524 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1526 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1528 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2144 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2146 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2085 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2109 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2117 | manual | - | ANRC0 (proximity) | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2119 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2086 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2112 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2125 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 2024 | manual | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2026 | asserting | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2028 | manual | - | - | R01b |
| R01B-MODE | run_f01_f22.sh | 2033 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2188 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2190 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2192 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2061 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2063 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2065 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2067 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2156 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2158 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2038 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2040 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1652 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 291 | asserting | - | - | - |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 299 | asserting | - | - | - |
| R03-EXPAND | r03_tab_rows.sh | 256 | asserting | - | - | - |
| R03-TABRENAME | r03_tab_rows.sh | 245 | asserting | - | - | - |
| R04 | run_f01_f22.sh | 1677 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1235 | asserting | - | - | R05 |
| R05-COPYMODE | run_f01_f22.sh | 1233 | asserting | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1253 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1255 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1275 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1277 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1279 | control | - | - | R05 |
| R05-SECOND | run_f01_f22.sh | 1229 | asserting | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 132 | manual | - | - | - |
| R05-SEL | r05_copy_rows.sh | 142 | asserting | - | - | - |
| R05-SWITCH | run_f01_f22.sh | 1231 | asserting | - | - | R05 |
| R06-CARET | caret_rows.sh | 1241 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1244 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1247 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1274 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1004 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1027 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1029 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1031 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 1034 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1058 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1060 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1062 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 973 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 980 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 982 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 984 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 174 | manual | - | - | - |
| R06-FOCUS | r06_focus_rows.sh | 177 | asserting | - | - | - |
| R06-RESET-CTL | caret_rows.sh | 945 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-ROTATE | caret_rows.sh | 1087 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1089 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1091 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1093 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1095 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 1097 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 928 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 930 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 932 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 934 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 936 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 938 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 940 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 942 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 944 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1215 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1217 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1219 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1221 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1223 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1127 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1142 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1144 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1146 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1152 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1105 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1107 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1109 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1111 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1297 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1242 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1245 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1248 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1269 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1287 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1289 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1291 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1293 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1295 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1277 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1279 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1281 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1283 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 946 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-UNDO | caret_rows.sh | 1045 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1047 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1049 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 1051 | control | - | - | R06 |
| R07-BACKSPACE | r07_rows.sh | 91 | asserting | - | - | R07 |
| R07-CTRL-D | r07_rows.sh | 101 | control | - | - | R07 |
| R07-CTRL-D-UNDO | r07_rows.sh | 103 | control | - | - | R07 |
| R07-ESC | r07_rows.sh | 98 | asserting | - | - | R07 |
| R07-MULTI-TYPE | r07_rows.sh | 86 | asserting | - | - | R07 |
| R07-MULTI-UNDO | r07_rows.sh | 88 | asserting | - | - | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2408 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2412 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2417 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2439 | manual | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2441 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2444 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2453 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2455 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2419 | asserting | - | - | R08 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 118 | manual | - | - | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 212 | manual | - | A0 (proximity) | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 219 | manual | - | A0 (proximity) | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 220 | asserting | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 121 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 275 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 276 | asserting | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 120 | manual | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 252 | asserting | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 119 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 237 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 238 | asserting | - | - | R09 |
| R09-REPLACE | run_f01_f22.sh | 2399 | asserting | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 124 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 403 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 410 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 411 | asserting | - | B0 | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 125 | manual | - | - | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 192 | manual | - | C2 (proximity) | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 194 | asserting | - | A0 | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 122 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 157 | manual | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 158 | asserting | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 123 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 173 | manual | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 174 | asserting | - | C2 | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 126 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 355 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 362 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 363 | asserting | - | K0 | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 127 | manual | - | - | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 371 | manual | - | K0 (proximity) | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 373 | asserting | - | K0 (proximity) | R09 |
| R09-UNDO | run_f01_f22.sh | 2401 | asserting | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 128 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 299 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 313 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 314 | asserting | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 129 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 300 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 324 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 536 | control | - | - | R11 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 545 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 353 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 399 | control | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 408 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 435 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 451 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 458 | asserting | - | - | R11 |
| R11A-KEY | r11a_hunk_rows.sh | 252 | asserting | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 303 | control | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 307 | manual | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 282 | asserting | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 287 | manual | - | - | R11 |
| R11A-NEW-KEY | r11a_newfile_rows.sh | 164 | asserting | - | - | R11 |
| R11A-NEW-LIST | r11a_newfile_rows.sh | 270 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 254 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 258 | manual | - | - | R11 |
| R11A-NEW-SSH | r11a_newfile_rows.sh | 167 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 239 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 243 | manual | - | - | R11 |
| R11A-NEW-START | r11a_newfile_rows.sh | 159 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 492 | manual | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 533 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 543 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 351 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 397 | asserting | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 406 | manual | - | - | R11 |
| R11A-PART-CTL | r11a_partial_rows.sh | 288 | control | - | - | R11 |
| R11A-PART-CTL | r11a_partial_rows.sh | 292 | manual | - | - | R11 |
| R11A-PART-KEY | r11a_partial_rows.sh | 194 | asserting | - | - | R11 |
| R11A-PART-MODE | r11a_partial_rows.sh | 252 | asserting | - | - | R11 |
| R11A-PART-MODE | r11a_partial_rows.sh | 256 | manual | - | - | R11 |
| R11A-PART-NEW | r11a_partial_rows.sh | 269 | asserting | - | - | R11 |
| R11A-PART-NEW | r11a_partial_rows.sh | 273 | manual | - | - | R11 |
| R11A-PART-SSH | r11a_partial_rows.sh | 197 | asserting | - | - | R11 |
| R11A-PART-STAGE | r11a_partial_rows.sh | 231 | asserting | - | - | R11 |
| R11A-PART-STAGE | r11a_partial_rows.sh | 235 | manual | - | - | R11 |
| R11A-PART-START | r11a_partial_rows.sh | 189 | asserting | - | - | R11 |
| R11A-SSH | r11a_hunk_rows.sh | 257 | asserting | - | - | R11 |
| R12-COMP | r12_rows.sh | 435 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 401 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 381 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 422 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 458 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 450 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 393 | asserting | - | R_CALL (proximity) | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 165 | control | - | - | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 167 | control | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 258 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 260 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 263 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 268 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 271 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 272 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 273 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 274 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 275 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 291 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 293 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 295 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 297 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 299 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 198 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 202 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 204 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 212 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 230 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 233 | asserting | - | - | R12 |
| R12-OUTLINE | r12_rows.sh | 345 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 366 | manual | - | - | R12 |
| R12-RENAME | r12_rows.sh | 368 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 327 | asserting | - | - | R12 |
| R12PRE | r12_rows.sh | 326 | asserting | - | - | R12 |
| R15-FIXTURE | tablet_rows.sh | 129 | asserting | - | - | R15 |
| R15-LAYOUT-LINE | tablet_rows.sh | 170 | asserting | - | ANY | R15 |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 241 | asserting | - | OFF | R15 |
| R15MENU-411-VIS | tablet_rows.sh | 242 | manual | - | OFF | R15 |
| R15MENU-LAND-ROW | tablet_rows.sh | 224 | asserting | - | CW | R15 |
| R15MENU-LAND-VIS | tablet_rows.sh | 225 | manual | - | CW | R15 |
| R15SHORT-ALIVE | tablet_rows.sh | 196 | asserting | - | - | R15 |
| R15SHORT-LAYOUT | tablet_rows.sh | 197 | manual | - | - | R15 |
| R15SHORT-LINE | tablet_rows.sh | 194 | asserting | - | ANY | R15 |
| R15SHORT-SPLIT | tablet_rows.sh | 195 | asserting | - | - | R15 |
| R15TAB-ALIVE | tablet_rows.sh | 173 | asserting | - | ANY | R15 |
| R15TAB-DOCK | tablet_rows.sh | 171 | asserting | - | ANY | R15 |
| R15TAB-LAYOUT | tablet_rows.sh | 174 | manual | - | ANY | R15 |
| R15TAB-RESTORE | tablet_rows.sh | 232 | asserting | - | CW | R15 |
| R15TAB-SPLIT | tablet_rows.sh | 172 | asserting | - | ANY | R15 |
| R15a-ARABIC-CARET | r15a_rows.sh | 150 | asserting | - | - | R15 |
| R15a-ARABIC-WRAP | r15a_rows.sh | 147 | asserting | - | - | R15 |
| R15a-BACK | r15a_rows.sh | 140 | manual | - | - | R15 |
| R15a-COLD | r15a_rows.sh | 125 | asserting | - | - | R15 |
| R15a-PYSTATUS | r15a_rows.sh | 137 | asserting | - | - | R15 |
| R15a-REOPEN | r15a_rows.sh | 133 | asserting | - | - | R15 |
| R15a-SPLIT | r15a_rows.sh | 173 | asserting | - | - | R15 |
| R15a-VIEW-FILE | r15a_rows.sh | 119 | asserting | - | - | R15 |
| R15a-VIEW-TEXT | r15a_rows.sh | 117 | asserting | - | - | R15 |
| R15a-WARM | r15a_rows.sh | 129 | asserting | - | - | R15 |
| R15a-WIDTH | r15a_rows.sh | 158 | asserting | - | - | R15 |
| R16a-COLD-MEDIAN | r16_rows.sh | 148 | asserting | - | - | R16 |
| R16a-COLD-STATUSBAR | r16_rows.sh | 152 | asserting | - | - | R16 |
| R16a-QUICKOPEN | r16_rows.sh | 220 | asserting | - | HIT | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-100 | r16_rows.sh | 277 | manual | - | - | R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 266 | manual | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 269 | asserting | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-1S-CTL | r16_rows.sh | 273 | control | - | - | CONFLICT: F03 and R16 |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 221 | control | - | HIT | R16 |
| R16a-SOAK | r16_rows.sh | 373 | asserting | - | P0 | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 344 | manual | - | - | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 346 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 353 | manual | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 355 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 357 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 359 | asserting | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 192 | manual | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 194 | asserting | - | - | R16 |
| R16a-TREE-5000-CTL | r16_rows.sh | 196 | control | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 323 | manual | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 325 | asserting | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 328 | asserting | - | - | R16 |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 330 | control | - | - | R16 |
| RCLOSE-ARM | reopen_rows.sh | 147 | manual | - | - | F01 |
| RCLOSE-ARM | reopen_rows.sh | 167 | asserting | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 210 | manual | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 220 | asserting | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 182 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 185 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 200 | asserting | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 231 | manual | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 239 | asserting | - | - | F01 |
| RD-DIRTY | subfolder_restart_dirty.sh | 439 | asserting | - | LAYOUT_N | R18 |
| RD-RESTART | subfolder_restart_dirty.sh | 278 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 256 | asserting | - | - | R18 |
| RD-SWITCH | subfolder_restart_dirty.sh | 260 | manual | - | - | R18 |
| REMOTE-LIST | remote_open_probe.sh | 270 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 281 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 283 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 288 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 293 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 295 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 299 | asserting | - | - | F06 |
| REMOTE-LIST | remote_open_probe.sh | 301 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 271 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 289 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 296 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 302 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 309 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 314 | asserting | - | - | F06 |
| REMOTE-OPEN | remote_open_probe.sh | 316 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 260 | asserting | - | - | F06 |
| REMOTE-SSH | remote_open_probe.sh | 269 | asserting | - | - | F06 |
| RESULT | preview_scale.sh | 69 | asserting | - | - | - |
| RESULT | preview_scale.sh | 224 | asserting | - | - | - |
| RESULT | preview_scale.sh | 229 | asserting | - | - | - |
| REVERT-ARM | revert_rows.sh | 181 | asserting | - | - | F01 |
| REVERT-DONE | revert_rows.sh | 162 | asserting | - | - | F01 |
| REVERT-OPEN | revert_rows.sh | 133 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| REVERT-OPEN | revert_rows.sh | 144 | asserting | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 196 | manual | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 202 | asserting | - | - | F01 |
| ROWHEIGHT | diff_frames.sh | 334 | asserting | - | - | F12 |
| RT-MC | split_rows.sh | 284 | manual | - | POK4 (proximity) | R07 |
| RT-MC | split_rows.sh | 291 | manual | - | POK4 (proximity) | R07 |
| RT-MC | split_rows.sh | 293 | asserting | - | POK4 | R07 |
| RT-MC-LTR | split_rows.sh | 305 | manual | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 307 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 155 | asserting | - | - | - |
| RT6 | qa_features.sh | 158 | asserting | - | - | - |
| SA2-NOOP | save_all_rows.sh | 155 | asserting | - | NAMED (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 107 | manual | - | ROW_EXPECT_DEAD (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 112 | manual | - | - | F19 |
| SA2-OPEN | save_all_rows.sh | 118 | asserting | - | - | F19 |
| SA2-SAVES-ALL | save_all_rows.sh | 131 | asserting | - | - | F19 |
| SA2-SKIPS-UNTITLED | save_all_rows.sh | 145 | asserting | - | - | F19 |
| SB1 | qa_touch.sh | 1188 | asserting | - | AB3R (proximity) | F03 |
| SB1 | qa_touch.sh | 1190 | manual | - | - | F03 |
| SB2 | qa_touch.sh | 1197 | asserting | - | SB1H | F03 |
| SB2 | qa_touch.sh | 1199 | manual | - | SB1H (proximity) | F03 |
| SESSION-SAME | term_cwd_identity.sh | 247 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 999 | asserting | - | NAV2NODES (proximity) | UX1 |
| SET2 | qa_touch.sh | 1004 | asserting | - | - | UX1 |
| SET3 | qa_touch.sh | 1011 | asserting | - | - | - |
| SET3 | qa_touch.sh | 1013 | manual | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 713 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 715 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 717 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 719 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 721 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 723 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 725 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 731 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 579 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 581 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 586 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 531 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 533 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 441 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 443 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 445 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 447 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 451 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 453 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 772 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 774 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 440 | manual | - | - | F06 |
| SH-1-ssh | split_rows.sh | 437 | asserting | - | - | F06 |
| SH-2 | split_rows.sh | 434 | asserting | - | - | F06 |
| SHIM | split_rows.sh | 427 | asserting | - | - | F06 |
| SP1 | split_rows.sh | 172 | asserting | - | - | R06 |
| SP10 | split_rows.sh | 334 | manual | - | - | R06 |
| SP11 | split_rows.sh | 208 | asserting | - | - | R06 |
| SP12 | split_rows.sh | 328 | asserting | - | - | R06 |
| SP12pre | split_rows.sh | 321 | asserting | - | - | R06 |
| SP13 | split_rows.sh | 204 | asserting | - | - | R06 |
| SP16 | split_rows.sh | 420 | manual | - | - | R06 |
| SP2 | split_rows.sh | 176 | asserting | - | - | R06 |
| SP3 | split_rows.sh | 180 | manual | - | - | R06 |
| SP4 | split_rows.sh | 182 | manual | - | - | R06 |
| SP4b | split_rows.sh | 196 | manual | - | - | R06 |
| SP5 | split_rows.sh | 185 | asserting | - | - | R06 |
| SP6 | split_rows.sh | 189 | asserting | - | - | R06 |
| SP8 | split_rows.sh | 200 | asserting | - | - | R06 |
| SP9 | split_rows.sh | 212 | manual | - | - | R06 |
| SPISO | split_rows.sh | 193 | asserting | - | - | R06 |
| SPLIT-FOLD-14 | split_rows.sh | 223 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 227 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 275 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 249 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 271 | asserting | - | - | R18 |
| SYMBOL-CTRL | symbol_rows.sh | 244 | manual | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 255 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 271 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 278 | control | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 326 | control | - | POSOF | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 243 | manual | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 254 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 270 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 277 | asserting | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 296 | asserting | - | - | F03 |
| T03-COLLIDE | tree_rows.sh | 155 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 182 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 198 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 214 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 206 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 146 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 163 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 128 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 133 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 223 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 189 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 172 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 224 | manual | - | - | R03 |
| T04-COLLIDE | r04_rows.sh | 173 | asserting | - | - | R04 |
| T04-DEL | r04_rows.sh | 208 | asserting | - | - | R04 |
| T04-DELCANCEL | r04_rows.sh | 232 | asserting | - | - | R04 |
| T04-DELDIR | r04_rows.sh | 216 | asserting | - | - | R04 |
| T04-EXPAND | r04_rows.sh | 187 | asserting | - | - | R04 |
| T04-NEW | r04_rows.sh | 163 | asserting | - | - | R04 |
| T04-NEWFOLDER | r04_rows.sh | 181 | asserting | - | - | R04 |
| T04-OPEN | r04_rows.sh | 148 | manual | - | - | R04 |
| T04-OPEN | r04_rows.sh | 151 | asserting | - | - | R04 |
| T04-REFRESH | r04_rows.sh | 224 | asserting | - | - | R04 |
| T04-RENAME | r04_rows.sh | 196 | asserting | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 206 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 235 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 606 | asserting | - | - | F06 |
| TA2 | qa_touch.sh | 610 | asserting | - | - | F06 |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2506 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2472 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2502 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2502 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 585 | asserting | - | - | F06 |
| TEP-ACCESS | terminal_exec_probe.sh | 261 | asserting | - | - | F06 |
| TEP-CWD-ROOT | terminal_exec_probe.sh | 274 | asserting | - | - | F06 |
| TEP-CWD-SUB | terminal_exec_probe.sh | 320 | asserting | - | - | F06 |
| TEP-WITNESS | terminal_exec_probe.sh | 250 | asserting | - | - | F06 |
| TERM-BAND-DEBUGKEY | term_band_rows.sh | 164 | asserting | - | - | F06c |
| TERM-BAND-DEBUGKEY | term_band_rows.sh | 166 | asserting | - | - | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 258 | manual | - | FULLF | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 269 | asserting | - | BANDF | F06c |
| TERM-BAND-DEBUGKEY-FULL | term_band_rows.sh | 271 | asserting | - | BANDF | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 220 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 223 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 233 | manual | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 236 | asserting | - | - | F06c |
| TERM-BAND-DRAWER | term_band_rows.sh | 238 | asserting | - | - | F06c |
| TERM-BAND-EDITOR | term_band_rows.sh | 132 | asserting | - | BAND | F06c |
| TERM-BAND-EDITOR | term_band_rows.sh | 134 | asserting | - | BAND | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 185 | manual | - | - | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 188 | asserting | - | FULL2 | F06c |
| TERM-BAND-FULL | term_band_rows.sh | 190 | asserting | - | FULL2 | F06c |
| TERM-BAND-GEOMETRY | term_band_rows.sh | 124 | asserting | - | BAND | F06c |
| TERM-BAND-GEOMETRY | term_band_rows.sh | 126 | asserting | - | BAND (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 205 | manual | - | FULL2 (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 208 | asserting | - | FULL2 (proximity) | F06c |
| TERM-BAND-IME | term_band_rows.sh | 210 | asserting | - | FULL2 (proximity) | F06c |
| TERM-BAND-STATUS | term_band_rows.sh | 139 | asserting | - | BAND (proximity) | F06c |
| TERM-BAND-STATUS | term_band_rows.sh | 141 | asserting | - | BAND | F06c |
| TERM-CONTINUES | term_newroot_explicit.sh | 455 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 456 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 190 | manual | - | - | - |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 192 | control | - | - | - |
| TERM-DEATH-CTL | pty_rows.sh | 685 | control | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 656 | manual | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 659 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 600 | manual | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 602 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 613 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 592 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 594 | asserting | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 618 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 625 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 628 | asserting | - | DMARK | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 637 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 646 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 648 | asserting | - | DMARK (proximity) | F06 |
| TERM-EXPLICIT | term_newroot_explicit.sh | 423 | asserting | - | KEY_MARK (proximity) | R18 |
| TERM-F5-LOCAL | term_f5_rows.sh | 125 | asserting | - | - | R10 |
| TERM-FS-READ | term_probe_rows.sh | 174 | asserting | - | - | - |
| TERM-NEWROOT | term_newroot_explicit.sh | 506 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 203 | asserting | - | LSP_N (proximity) | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 166 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 177 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 181 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 187 | asserting | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 191 | asserting | - | - | F06 |
| TERM-RUN-LOCAL | term_run_local_rows.sh | 225 | asserting | - | - | R10 |
| TERM-SHELL-TOY | pty_rows.sh | 703 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 741 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 769 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 771 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 773 | asserting | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 704 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 742 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 782 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 796 | control | - | CTLMARK (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 181 | manual | - | - | - |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 182 | asserting | - | - | - |
| TERM-ZOOM | term_zoom_rows.sh | 74 | asserting | - | - | F06 |
| TERMCHORD-CTRL | term_chords_rows.sh | 96 | control | - | - | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 164 | manual | - | BASE (proximity) | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 166 | control | - | COPYC | F06 |
| TERMCHORD-CTRLP | term_chords_rows.sh | 141 | control | - | SZ | F06 |
| TERMCHORD-E | term_chords_rows.sh | 172 | manual | - | COPYC (proximity) | F06 |
| TERMCHORD-G | term_chords_rows.sh | 113 | asserting | - | SZ | F06 |
| TERMCHORD-P | term_chords_rows.sh | 105 | asserting | - | SZ | F06 |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 119 | asserting | - | SZ | F06 |
| TERMRESIZE1 | qa_touch.sh | 630 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 632 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 634 | asserting | - | - | F06 |
| TERMRESIZE1-CTL | qa_touch.sh | 636 | control | - | - | F06 |
| TERMSCROLL-DOWN | term_scroll_rows.sh | 91 | asserting | - | - | F06 |
| TERMSCROLL-UP | term_scroll_rows.sh | 96 | asserting | - | - | F06 |
| TREE | run_f01_f22.sh | 2473 | manual | - | TREE_ROW | F03 |
| TREE | run_f01_f22.sh | 2503 | asserting | - | P5 | F03 |
| TS-COMPLETE | ts_rows.sh | 241 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 243 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 245 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 208 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 179 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 186 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 167 | asserting | - | - | R02 |
| TS-INSTALL | ts_rows.sh | 170 | asserting | - | - | R02 |
| TS-RESTART | ts_rows.sh | 256 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 261 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 159 | asserting | - | - | R02 |
| TSPRE | ts_rows.sh | 161 | asserting | - | - | R02 |
| TSS-ESC-TAB | ts_settings_popup.sh | 229 | manual | - | - | - |
| TSS-ESC-TAB | ts_settings_popup.sh | 231 | asserting | - | - | - |
| TSS-FILE | ts_settings_popup.sh | 238 | asserting | - | - | - |
| TSS-INSTALL | ts_settings_popup.sh | 155 | asserting | - | - | - |
| TSS-PRE | ts_settings_popup.sh | 146 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 162 | asserting | - | - | - |
| TSS-WARMUP | ts_settings_popup.sh | 240 | asserting | - | - | - |
| TSW-AFTER | terminal_switch_control.sh | 282 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 219 | asserting | - | - | F06 |
| TSW-DRAW | terminal_switch_control.sh | 239 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 247 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 248 | manual | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 249 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 266 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 641 | asserting | - | - | F06 |
| TT1 | qa_touch.sh | 644 | asserting | - | B1 | F06 |
| TT1b | qa_touch.sh | 656 | manual | - | B1 (proximity) | F06 |
| TT1b | qa_touch.sh | 658 | asserting | - | B1 (proximity) | F06 |
| TT2 | qa_touch.sh | 674 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 675 | asserting | - | B2 | F06 |
| TT3 | qa_touch.sh | 678 | asserting | - | B2 | F06 |
| TT4 | qa_touch.sh | 707 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 709 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 720 | asserting | - | T4W | F06 |
| TT4 | qa_touch.sh | 722 | asserting | - | T4W | F06 |
| TT5 | qa_touch.sh | 746 | manual | - | T4W (proximity) | F06 |
| TT5 | qa_touch.sh | 748 | manual | - | - | F06 |
| TT5 | qa_touch.sh | 750 | asserting | - | - | F06 |
| TT6 | qa_touch.sh | 755 | asserting | - | B6 | F06 |
| TV0 | qa_touch.sh | 431 | asserting | - | - | F06 |
| TV1 | qa_touch.sh | 436 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 437 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 438 | asserting | - | TAP_SENT | F01 |
| TV1d | qa_touch.sh | 530 | asserting | - | VIEWDOC_OK (proximity) | F06 |
| TV1d | qa_touch.sh | 532 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV2 | qa_touch.sh | 459 | asserting | - | CHOOSER_STUCK | F01 |
| TV2 | qa_touch.sh | 460 | asserting | - | LAUNCHED | F01 |
| TV2 | qa_touch.sh | 461 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 466 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 467 | asserting | - | LAUNCHED | F01 |
| TV3 | qa_touch.sh | 468 | asserting | - | TAP_SENT | F01 |
| TV3d | qa_touch.sh | 544 | asserting | - | VIEWDOC_OK | F06 |
| TV3d | qa_touch.sh | 546 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV4 | qa_touch.sh | 484 | manual | - | TAP_SENT (proximity) | F06 |
| TV4 | qa_touch.sh | 485 | manual | - | TAP_SENT (proximity) | F06 |
| TV5 | qa_touch.sh | 451 | asserting | - | LAUNCHED | F06 |
| TV5 | qa_touch.sh | 452 | asserting | - | CHOOSER_STUCK | F06 |
| TV5 | qa_touch.sh | 453 | asserting | - | CHOOSER_STUCK | F06 |
| TV5d | qa_touch.sh | 539 | manual | - | N1D | F06 |
| TV5d | qa_touch.sh | 540 | asserting | - | N1D | F06 |
| TXT-OPEN | term_text_rows.sh | 261 | asserting | - | - | F06 |
| TXT-OPEN | term_text_rows.sh | 262 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 95 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 117 | asserting | - | - | F06 |
| TXT-OPEN | term_text_selftest.sh | 119 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 282 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 283 | manual | - | - | F06 |
| TXT-ROUTE | term_text_rows.sh | 284 | asserting | - | - | F06 |
| TXT-ROUTE | term_text_selftest.sh | 109 | asserting | - | - | F06 |
| TXT0 | term_text_rows.sh | 293 | asserting | - | - | F06 |
| TXT0 | term_text_selftest.sh | 123 | asserting | - | - | F06 |
| TXT1 | term_text_rows.sh | 301 | asserting | - | - | F06 |
| TXT2 | term_text_rows.sh | 308 | asserting | - | - | F06 |
| TXT3 | term_text_rows.sh | 321 | asserting | - | - | F06 |
| TXT3 | term_text_selftest.sh | 106 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 385 | asserting | - | - | F06 |
| TXT4 | term_text_rows.sh | 391 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 101 | asserting | - | - | F06 |
| TXT4 | term_text_selftest.sh | 121 | asserting | - | - | F06 |
| TXT5 | term_text_rows.sh | 334 | manual | - | - | F06 |
| TXT5 | term_text_rows.sh | 335 | asserting | - | - | F06 |
| UX1-BINARY | ux1_rows.sh | 234 | manual | - | U2 (proximity) | UX1 |
| UX1-LINK | ux1_rows.sh | 237 | manual | - | U2 (proximity) | UX1 |
| UX1-MENU | ux1_rows.sh | 178 | manual | - | UX1_W | UX1 |
| UX1-MENU | ux1_rows.sh | 180 | asserting | - | UX1_N | UX1 |
| UX1-MENU | ux1_rows.sh | 182 | manual | - | UX1_N (proximity) | UX1 |
| UX1-MENU-BAR | ux1_rows.sh | 146 | asserting | - | MG | UX1 |
| UX1-SETTINGS | ux1_rows.sh | 187 | manual | - | UX1_N (proximity) | UX1 |
| UX1-WELCOME | ux1_rows.sh | 210 | manual | - | - | UX1 |
| UX1-WELCOME | ux1_rows.sh | 212 | asserting | - | T3 | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 220 | asserting | - | U2 | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 222 | manual | - | U2 | UX1 |
| UX1-WELCOME2 | ux1_rows.sh | 227 | manual | - | U2 (proximity) | UX1 |
| UX2-CHROME | ux2_rows.sh | 209 | asserting | - | - | UX2 |
| UX2-CLIPARROW | ux2_rows.sh | 261 | manual | - | - | UX2 |
| UX2-EXITS | ux2_rows.sh | 158 | asserting | - | - | UX2 |
| UX2-KBSHIFT | ux2_rows.sh | 196 | asserting | - | MOPEN (proximity) | UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 174 | asserting | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 176 | manual | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 172 | asserting | - | MOPEN | CONFLICT: F10 and UX2 |
| UX2-SETTINGS | ux2_rows.sh | 266 | manual | - | - | UX2 |
| W01 | gate_walk.sh | 170 | asserting | - | - | R20 |
| W01-NODES | gate_walk.sh | 172 | asserting | - | - | R20 |
| W02 | gate_walk.sh | 173 | asserting | - | - | R20 |
| W02-NODES | gate_walk.sh | 175 | asserting | - | - | R20 |
| W03 | gate_walk.sh | 176 | asserting | - | - | R20 |
| W03-NODES | gate_walk.sh | 178 | asserting | - | - | R20 |
| W04 | gate_walk.sh | 179 | asserting | - | - | R20 |
| W04-NODES | gate_walk.sh | 181 | asserting | - | - | R20 |
| W05 | gate_walk.sh | 197 | asserting | - | - | R20 |
| W05-NODES | gate_walk.sh | 199 | asserting | - | - | R20 |
| W05-NODES | gate_walk.sh | 205 | manual | - | - | R20 |
| W06 | gate_walk.sh | 200 | asserting | - | - | R20 |
| W06-NODES | gate_walk.sh | 203 | asserting | - | - | R20 |
| W06-NODES | gate_walk.sh | 206 | manual | - | - | R20 |
| W07 | gate_walk.sh | 208 | asserting | - | - | R20 |
| W07-NODES | gate_walk.sh | 210 | asserting | - | - | R20 |
| W08 | gate_walk.sh | 212 | asserting | - | - | R20 |
| W08-SETTINGS-CLOSED | gate_walk.sh | 216 | asserting | - | - | R20 |
| W08-THEME-PIXELS | gate_walk.sh | 214 | asserting | - | - | R20 |
| W10 | gate_walk.sh | 225 | asserting | - | - | R20 |
| W10-BANNER-IME | gate_walk.sh | 227 | asserting | - | - | R20 |
| W10-BANNER-IME | gate_walk.sh | 245 | manual | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 235 | manual | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 238 | asserting | - | - | R20 |
| W10-PTY-NONEWLINE | gate_walk.sh | 246 | manual | - | - | R20 |
| W11 | gate_walk.sh | 251 | asserting | - | - | R20 |
| W11-NODES | gate_walk.sh | 253 | asserting | - | - | R20 |
| W11-TERMINAL-CLOSED | gate_walk.sh | 249 | asserting | - | - | R20 |
| W12 | gate_walk.sh | 260 | asserting | - | - | R20 |
| W12-ARABIC-SAVED | gate_walk.sh | 269 | asserting | - | ARN | R20 |
| W12-EDITOR-FOCUS | gate_walk.sh | 256 | asserting | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 360 | manual | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 362 | asserting | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 365 | asserting | - | - | R20 |
| W14-REGRESSION | gate_walk.sh | 343 | asserting | - | - | R20 |
| WEL1 | qa_touch.sh | 553 | asserting | - | VIEWDOC_OK (proximity) | UX1 |
| WEL2 | qa_touch.sh | 572 | asserting | - | - | UX1 |
| WELCOME-TAB | r12_rows.sh | 134 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 161 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 163 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 165 | asserting | - | BOOT_ROWS | - |
| WELROW1 | qa_touch.sh | 1205 | asserting | - | SB1H (proximity) | UX1 |
