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

Counts, computed from the rows below: 765 carry a guard, 327 derived, 438 proximity (57%), and 20 of the proximity rows name the default the row does read. Of the derived rows, 50 are derived only because the walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says proximity for those, and that count is the size of the tightening this label is waiting on.
The Step column is a lookup: the step whose feature row declares this id as the asserting row for one of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the 2341 rows below, 2150 name a step, 0 say ambiguous with the rows that name the id and no step, 0 say CONFLICT, and 191 are "-" because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to the nearest step.

| Row | Script | Line | Kind | Mutation | Guard | Step |
| --- | --- | --- | --- | --- | --- | --- |
| AB1 | qa_touch.sh | 1173 | asserting | - | - | F03 |
| AB1 | qa_touch.sh | 1175 | manual | - | - | F03 |
| AB2 | qa_touch.sh | 1181 | asserting | - | AB2N | F03 |
| AB2 | qa_touch.sh | 1183 | manual | - | AB2N (proximity) | F03 |
| AB3 | qa_touch.sh | 1190 | asserting | - | AB3N | F03 |
| AB3 | qa_touch.sh | 1192 | manual | - | AB3N (proximity) | F03 |
| AB4 | qa_touch.sh | 1199 | asserting | - | AB3R | F03 |
| AB4 | qa_touch.sh | 1201 | manual | - | AB3R (proximity) | F03 |
| AB5 | qa_touch.sh | 1205 | asserting | - | AB3R (proximity) | F03 |
| ACCEPT-AL | accept_rows.sh | 211 | asserting | - | - | R02 |
| ACCEPT-CLEAN | accept_rows.sh | 161 | asserting | - | - | R02 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 999 | manual | - | - | F13 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 1001 | manual | - | - | F13 |
| ACCEPT-DOTENV-SCOPE | completion_ime_rows.sh | 1003 | asserting | - | - | F13 |
| ACCEPT-ESC | accept_rows.sh | 183 | asserting | - | - | R02 |
| ACCEPT-ESC-CLOSED | accept_rows.sh | 192 | asserting | - | - | R02 |
| ACCEPT-ESC-FLIP | merged_flip_rows.sh | 333 | asserting | - | - | R02 |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 820 | manual | - | - | R02 |
| ACCEPT-ESC-TAP | merged_flip_rows.sh | 822 | asserting | - | - | R02 |
| ACCEPT-FILE | accept_rows.sh | 282 | manual | - | - | R02 |
| ACCEPT-FILE | accept_rows.sh | 284 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 291 | asserting | - | - | R02 |
| ACCEPT-FILE-FOO-DOT | accept_rows.sh | 293 | manual | - | - | R02 |
| ACCEPT-FILE-NO-SUBJECT | accept_rows.sh | 311 | manual | - | - | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 247 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-KEYS | completion_ime_rows.sh | 249 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 271 | asserting | - | POPUP_OK | R02 |
| ACCEPT-FLIP-ONE | completion_ime_rows.sh | 273 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-FUZZY | accept_rows.sh | 221 | asserting | - | - | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 229 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-EOF | completion_ime_rows.sh | 231 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-IME-EOF-LAND | completion_ime_rows.sh | 327 | asserting | - | - | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 361 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 363 | manual | - | IMEV_WINTOP (proximity) | R02 |
| ACCEPT-IME-EOF-LAND-VIS | completion_ime_rows.sh | 365 | asserting | - | IMEV_WINTOP | R02 |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 386 | asserting | - | G1 (proximity) | R02 |
| ACCEPT-IME-FILE | completion_ime_rows.sh | 388 | asserting | - | G1 | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 315 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 317 | manual | - | - | R02 |
| ACCEPT-IME-FLUSH | completion_ime_rows.sh | 319 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 212 | asserting | - | - | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 220 | asserting | - | POPUP_OK | R02 |
| ACCEPT-IME-MID | completion_ime_rows.sh | 222 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-IN-FIDELITY | completion_ime_rows.sh | 463 | manual | - | INF_PFX (proximity; the row reads INF_KP) | R02 |
| ACCEPT-IN-FIDELITY | completion_ime_rows.sh | 465 | asserting | - | INF_PFX (proximity) | R02 |
| ACCEPT-MID | accept_rows.sh | 250 | asserting | - | - | R02 |
| ACCEPT-MID-OTHER | accept_rows.sh | 266 | asserting | - | - | R02 |
| ACCEPT-NEG | completion_ime_rows.sh | 237 | asserting | - | POPUP_OK (proximity) | F05 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 1039 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 1041 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 1043 | manual | - | - | R02 |
| ACCEPT-PALETTE-RANK | completion_ime_rows.sh | 1047 | asserting | - | PAL_DECOY | R02 |
| ACCEPT-PALETTE-RANK-CTRL | completion_ime_rows.sh | 1059 | manual | fuzzy-rank-by-length.patch | PR_NS | R02 |
| ACCEPT-PALETTE-RANK-CTRL | completion_ime_rows.sh | 1061 | control | fuzzy-rank-by-length.patch | PR_FUZZY | R02 |
| ACCEPT-PALETTE-RANK-CTRL | completion_ime_rows.sh | 1065 | manual | fuzzy-rank-by-length.patch | PR_FUZZY (proximity) | R02 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 190 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS | completion_ime_rows.sh | 192 | manual | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 396 | asserting | - | - | R02 |
| ACCEPT-POPUP-ITEMS-FLIP | merged_flip_rows.sh | 398 | manual | - | - | R02 |
| ACCEPT-PY | accept_rows.sh | 361 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 377 | manual | - | PYL2 (proximity) | F05 |
| ACCEPT-PY | accept_rows.sh | 379 | asserting | - | PYL2 (proximity) | F05 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 529 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 531 | manual | - | PY_J (proximity) | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 534 | asserting | - | CKC | R02 |
| ACCEPT-PY-COUNT | completion_ime_rows.sh | 536 | manual | - | CKC (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 853 | manual | - | OCT_END (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 855 | manual | - | OCT_END (proximity) | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 857 | asserting | - | - | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 859 | asserting | - | - | R02 |
| ACCEPT-PY-FUZZY | completion_ime_rows.sh | 861 | asserting | - | PFZ_FZN | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 772 | manual | - | MDT_POP1_RC | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 777 | manual | - | MDT_POP1_RC (proximity) | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 779 | manual | - | MDT_POP1_RC (proximity) | R02 |
| ACCEPT-PY-MEMBER-DOT | completion_ime_rows.sh | 786 | asserting | - | MDT_J1 | R02 |
| ACCEPT-PY-OK | accept_rows.sh | 362 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 394 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK | accept_rows.sh | 396 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 408 | manual | - | POPUP_OK | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 410 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-OK-FLIP | merged_flip_rows.sh | 412 | asserting | - | POPUP_OK (proximity) | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 825 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 827 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 829 | manual | - | - | R02 |
| ACCEPT-PY-OVER-CAP | completion_ime_rows.sh | 831 | asserting | - | OCT_END | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 522 | manual | - | - | R02 |
| ACCEPT-PY-PUBLISHED | completion_ime_rows.sh | 524 | asserting | - | PY_J | R02 |
| ACCEPT-PY-SIG-CTRL | completion_ime_rows.sh | 960 | manual | - | C_NS | R02 |
| ACCEPT-PY-SIG-CTRL | completion_ime_rows.sh | 962 | control | - | C_ROOT | R02 |
| ACCEPT-PY-SIG-CTRL | completion_ime_rows.sh | 970 | manual | - | C_ROOT (proximity) | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 935 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 937 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 939 | manual | - | - | R02 |
| ACCEPT-PY-SIG-PATH | completion_ime_rows.sh | 941 | asserting | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 896 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 898 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 900 | manual | - | - | R02 |
| ACCEPT-PY-SIG-ROOT | completion_ime_rows.sh | 903 | asserting | - | - | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 662 | manual | - | - | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 665 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 668 | asserting | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 680 | asserting | - | TPUB_J | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 682 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 685 | asserting | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 690 | asserting | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE | completion_ime_rows.sh | 692 | asserting | - | TPUB_J | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 663 | manual | - | - | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 666 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 669 | manual | - | PYT_KP | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 687 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 695 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 700 | manual | - | TPUB_J (proximity) | R02 |
| ACCEPT-PY-THROTTLE-COMMIT | completion_ime_rows.sh | 704 | asserting | - | TK_HN | R02 |
| ACCEPT-PY-Z | accept_rows.sh | 363 | manual | - | AFG (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 407 | manual | - | PYK2 (proximity) | F05 |
| ACCEPT-PY-Z | accept_rows.sh | 409 | asserting | - | PYK2 (proximity) | F05 |
| ACCEPT-RESTART | accept_rows.sh | 174 | asserting | - | - | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 651 | manual | - | RP_UP (proximity) | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 653 | asserting | - | RP_POS_AFTER | R02 |
| ACCEPT-ROTATE-POPUP | merged_flip_rows.sh | 658 | manual | - | RP_POS_AFTER (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 796 | manual | - | FM1 (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 798 | manual | - | FM1 (proximity) | R02 |
| ACCEPT-ROTATE-POPUP-RETRIGGER | merged_flip_rows.sh | 800 | asserting | - | FM1 (proximity) | R02 |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 279 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEDOWN | stack_restore_rows.sh | 281 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 254 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP | stack_restore_rows.sh | 256 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 267 | manual | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-IMEUP-MID | stack_restore_rows.sh | 269 | asserting | - | - | F17b |
| ACCEPT-SETTINGS-POPUP-TS | ts_settings_popup.sh | 142 | asserting | - | - | F17b |
| ACCEPT-SIDE-BELOW | merged_flip_rows.sh | 438 | asserting | - | - | R02 |
| ACCEPT-SIDE-RIGHT | merged_flip_rows.sh | 458 | asserting | - | - | R02 |
| ACCEPT-STICKY-ROWS | merged_flip_rows.sh | 575 | asserting | - | FLOORPX | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 639 | asserting | - | TALLIDX (proximity) | R02 |
| ACCEPT-STICKY-ROWS-TALL | merged_flip_rows.sh | 641 | manual | - | TALLIDX (proximity) | R02 |
| ACCEPT-TAB | accept_rows.sh | 238 | asserting | - | - | R02 |
| ACCEPT-TAB-FLIP | merged_flip_rows.sh | 350 | asserting | - | - | R02 |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 258 | asserting | - | POPUP_OK | R02 |
| ACCEPT-TAB-LIVE | completion_ime_rows.sh | 260 | manual | - | POPUP_OK (proximity) | R02 |
| ACCEPT-Z | accept_rows.sh | 202 | asserting | - | - | R02 |
| ACCEPT-ZZ | accept_rows.sh | 230 | asserting | - | - | R02 |
| AF-FIRSTOPEN | r03_tab_rows.sh | 152 | asserting | - | - | F03 |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 210 | manual | - | - | F03 |
| AF-FIRSTOPEN-EXPLAIN | r03_tab_rows.sh | 213 | asserting | - | - | F03 |
| ALL | run_f01_f22.sh | 2626 | manual | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2628 | asserting | - | ANRN | - |
| ALL | run_f01_f22.sh | 2630 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2632 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2634 | asserting | - | ANRN (proximity) | - |
| ALL | run_f01_f22.sh | 2636 | asserting | - | ANRN (proximity) | - |
| ANR-INDUCE | run_f01_f22.sh | 615 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 617 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 633 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 640 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 644 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 763 | asserting | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 765 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 767 | manual | - | - | R16 |
| ANR-INDUCE | run_f01_f22.sh | 776 | manual | - | - | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2819 | asserting | - | ANR_C | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2823 | manual | - | ANR_C (proximity) | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2825 | asserting | - | INJS | R16 |
| ANR-REPLAY | run_f01_f22.sh | 2827 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2837 | manual | - | INJS | R16 |
| ANR-SAMPLE | run_f01_f22.sh | 2839 | asserting | - | ANR_C | R16 |
| ANR-STALL | anr_stall_cell.sh | 73 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2866 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2870 | manual | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2880 | asserting | - | - | R16 |
| ANR-STALL | run_f01_f22.sh | 2882 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 365 | manual | - | - | R16 |
| ANR-TRACE | run_f01_f22.sh | 386 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 387 | manual | - | ANR_TRACE_OLDER (proximity) | R16 |
| ANR-TRACE | run_f01_f22.sh | 388 | asserting | - | ANR_TRACE_OLDER (proximity) | R16 |
| APPLET-CORE | term_applets_rows.sh | 79 | asserting | - | - | F06 |
| APPLET-HASH | term_applets_rows.sh | 88 | asserting | - | - | F06 |
| APPLET-TEXT | term_applets_rows.sh | 83 | asserting | - | - | F06 |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 381 | manual | - | - | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 389 | manual | - | - | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 391 | manual | - | ARPRE | - |
| AR-ARROW-OFFSET | arabic_ime_rows.sh | 393 | asserting | - | ARPRE (proximity) | - |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 440 | manual | - | - | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 442 | manual | - | - | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 444 | manual | - | MCPRE | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 446 | asserting | - | MC_ENX | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 448 | manual | - | MC_ENX (proximity) | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 450 | asserting | - | MC_ENX (proximity) | R07 |
| AR-ARROW-OFFSET-MC | arabic_ime_rows.sh | 452 | asserting | - | MC_ENX | R07 |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 333 | manual | - | - | - |
| AR-BACKSPACE-LAND | arabic_ime_rows.sh | 335 | asserting | - | BD3 | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 275 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 280 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 300 | manual | - | - | - |
| AR-CARET-LAND | arabic_ime_rows.sh | 302 | asserting | - | ARX | - |
| AR-FIXTURE | arabic_ime_rows.sh | 211 | asserting | - | ARDEV | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 467 | manual | - | ARS (proximity) | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 469 | manual | - | ARS (proximity) | - |
| AR-LAND-VIS | arabic_ime_rows.sh | 472 | manual | - | ARS (proximity) | - |
| AR-SAVE-ARABIC | arabic_ime_rows.sh | 454 | asserting | - | ARS | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 471 | manual | - | ARS (proximity) | - |
| AR-SOFTKEY-HAND | arabic_ime_rows.sh | 473 | manual | - | ARS (proximity) | - |
| ASP-ESC-GUARD | stack_restore_rows.sh | 332 | manual | - | - | F17b |
| ASP-ESC-GUARD | stack_restore_rows.sh | 334 | asserting | - | - | F17b |
| ASP-FILE | stack_restore_rows.sh | 352 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 354 | manual | - | PYN2 (proximity) | F17b |
| ASP-FILE | stack_restore_rows.sh | 356 | asserting | - | PYN2 (proximity) | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 341 | manual | - | - | F17b |
| ASP-TAB-GUARD | stack_restore_rows.sh | 343 | asserting | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 241 | manual | - | - | F17b |
| ASP-WARMUP | stack_restore_rows.sh | 243 | asserting | - | - | F17b |
| AUTOSAVE-AFTER-DELAY | qa_features.sh | 250 | asserting | - | DLY (proximity) | F17b |
| AUTOSAVE-AFTER-DELAY | qa_features.sh | 253 | manual | - | DLY (proximity) | F17b |
| AUTOSAVE-REMOTE-ARMED | qa_features.sh | 258 | asserting | - | DLY (proximity) | F17b |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 76 | manual | - | - | F08 |
| BAR-CLIP-COPY | bar_clipboard_rows.sh | 268 | asserting | - | CC2 | F08 |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 77 | manual | - | - | F08 |
| BAR-CLIP-PASTE | bar_clipboard_rows.sh | 277 | asserting | - | CC2 | F08 |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 81 | manual | - | - | F08 |
| BAR-EDITOR-SEL-UNTOUCHED | bar_clipboard_rows.sh | 325 | asserting | - | - | F08 |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 79 | manual | - | - | F04 |
| BAR-FIND-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 296 | control | - | - | F04 |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 78 | manual | - | - | F04 |
| BAR-FIND-SEL | bar_clipboard_rows.sh | 285 | asserting | - | CC2 | F04 |
| BAR-FIXTURE | bar_clipboard_rows.sh | 212 | asserting | - | - | F08 |
| BAR-FIXTURE-OPEN | bar_clipboard_rows.sh | 72 | manual | - | - | F08 |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 80 | manual | - | - | F04 |
| BAR-GOTO-SEL | bar_clipboard_rows.sh | 315 | asserting | - | - | F04 |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 82 | manual | - | - | F08 |
| BAR-IME-LAND-SEL | bar_clipboard_rows.sh | 356 | asserting | - | - | F08 |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 74 | manual | - | - | F08 |
| BAR-SEL-CTRL-A-BACKSPACE | bar_clipboard_rows.sh | 237 | control | - | - | F08 |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 73 | manual | - | - | F08 |
| BAR-SEL-CTRL-A-TYPE | bar_clipboard_rows.sh | 226 | control | - | - | F08 |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 75 | manual | - | - | F08 |
| BAR-SEL-DRAWN | bar_clipboard_rows.sh | 243 | manual | - | - | F08 |
| BC0 | breadcrumb_rows.sh | 188 | manual | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 200 | asserting | - | - | R13 |
| BC0 | breadcrumb_rows.sh | 206 | asserting | - | - | R13 |
| BC1 | breadcrumb_rows.sh | 163 | asserting | - | - | R13 |
| BC2 | breadcrumb_rows.sh | 168 | asserting | - | - | R13 |
| BC3 | breadcrumb_rows.sh | 173 | asserting | - | - | R13 |
| BC4 | breadcrumb_rows.sh | 178 | asserting | - | - | R13 |
| BC5 | breadcrumb_rows.sh | 213 | asserting | - | - | R13 |
| BCPRE | breadcrumb_rows.sh | 158 | asserting | - | - | R13 |
| BIG-CAP | bigfile_rows.sh | 652 | asserting | - | BIG_SIZE | R01a |
| BIG-CAP-GOTO | bigfile_rows.sh | 1065 | asserting | - | KENTER (proximity; the row reads BIG_SIZE) | R01a |
| BIG-NO-EDIT | bigfile_rows.sh | 904 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 811 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 828 | asserting | - | - | R01a |
| BIG-SCROLL | bigfile_rows.sh | 833 | asserting | - | - | R01a |
| BOOT | r12_rows.sh | 114 | asserting | - | - | - |
| BOOT | r12_rows.sh | 152 | asserting | - | - | - |
| BRACKET-AUTOCLOSE | bracket_rows.sh | 357 | asserting | - | - | - |
| BRACKET-ENCLOSE | bracket_rows.sh | 390 | asserting | - | - | - |
| BRACKET-ENTER | bracket_rows.sh | 371 | asserting | - | - | - |
| BRACKET-FIXTURE | bracket_rows.sh | 247 | asserting | - | PRE | - |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 325 | manual | - | CH (proximity) | F18 |
| BRACKET-JUMP-CHANNEL | bracket_rows.sh | 327 | asserting | - | CH | F18 |
| BRACKET-JUMP-COMMENT | bracket_rows.sh | 344 | asserting | - | - | F18 |
| BRACKET-JUMP-NONE | bracket_rows.sh | 348 | asserting | - | - | F18 |
| BRACKET-JUMP-SAME | bracket_rows.sh | 336 | asserting | - | CH (proximity) | F18 |
| BRACKET-JUMP-STRING | bracket_rows.sh | 340 | asserting | - | CH (proximity) | F18 |
| BRACKET-NOSTRING | bracket_rows.sh | 399 | asserting | - | - | - |
| BRACKET-ONECHAR | bracket_rows.sh | 406 | asserting | - | - | - |
| BRACKET-PLAINCLOSE | bracket_rows.sh | 412 | asserting | - | - | - |
| BRACKET-SOFTKEY-HAND | bracket_rows.sh | 414 | manual | - | - | - |
| BRACKET-SURROUND | bracket_rows.sh | 379 | asserting | - | - | - |
| CARET-READY | caret_rows.sh | 507 | asserting | - | ED00 (proximity; the row reads ANRROW) | F08 |
| CLOBBER-CTRL | clobber_rows.sh | 115 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 126 | control | - | - | F19 |
| CLOBBER-CTRL | clobber_rows.sh | 174 | control | - | - | F19 |
| CLOBBER-NOSAVE | clobber_rows.sh | 142 | asserting | - | - | F19 |
| CLOBBER-OPEN | clobber_rows.sh | 130 | asserting | - | - | F19 |
| CLOBBER-PUSH | clobber_rows.sh | 112 | asserting | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 157 | manual | - | - | F19 |
| CLOBBER-SAVE | clobber_rows.sh | 168 | asserting | - | - | F19 |
| CLOSE1 | qa_touch.sh | 590 | asserting | - | - | F01 |
| COLD-TYPE-CTL | caret_rows.sh | 1238 | control | - | - | R06 |
| COLD-TYPE-NOWAIT | caret_rows.sh | 1246 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1240 | asserting | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1242 | manual | - | - | R06 |
| COLD-TYPE-WAIT | caret_rows.sh | 1244 | asserting | - | - | R06 |
| COPY-FENCE | symbol_rows.sh | 348 | manual | - | POSOF (proximity) | F03 |
| COPY-FENCE | symbol_rows.sh | 355 | manual | - | - | F03 |
| COPY-FENCE | symbol_rows.sh | 377 | asserting | - | - | F03 |
| COPY-FENCE | symbol_rows.sh | 379 | manual | - | - | F03 |
| COPY-FENCE-CTL | symbol_rows.sh | 387 | manual | - | - | F03 |
| COPY-FENCE-CTL | symbol_rows.sh | 389 | manual | - | - | F03 |
| COPY-FENCE-CTL | symbol_rows.sh | 404 | control | - | - | F03 |
| COPY-FENCE-CTL | symbol_rows.sh | 406 | manual | - | - | F03 |
| COPY-FILE-FOLDER | landing_rows.sh | 265 | manual | - | - | F01 |
| COPY-FILE-FOLDER | landing_rows.sh | 267 | manual | - | - | F01 |
| COPY-FILE-FOLDER | landing_rows.sh | 281 | asserting | - | - | F01 |
| COPY-FILE-FOLDER | landing_rows.sh | 283 | manual | - | - | F01 |
| COPY-FILE-STEM | landing_rows.sh | 291 | manual | - | - | F01 |
| COPY-FILE-STEM | landing_rows.sh | 293 | manual | - | - | F01 |
| COPY-FILE-STEM | landing_rows.sh | 305 | asserting | - | - | F01 |
| COPY-FILE-STEM | landing_rows.sh | 307 | manual | - | - | F01 |
| COPY-FILE-STEM-CTL | landing_rows.sh | 316 | manual | - | - | F01 |
| COPY-FILE-STEM-CTL | landing_rows.sh | 318 | manual | - | - | F01 |
| COPY-FILE-STEM-CTL | landing_rows.sh | 333 | control | - | - | F01 |
| COPY-FILE-STEM-CTL | landing_rows.sh | 335 | manual | - | - | F01 |
| COPY-OUTLINE | symbol_rows.sh | 417 | manual | - | - | F03 |
| COPY-OUTLINE | symbol_rows.sh | 419 | manual | - | - | F03 |
| COPY-OUTLINE | symbol_rows.sh | 434 | asserting | - | OCN | F03 |
| COPY-OUTLINE | symbol_rows.sh | 436 | manual | - | OCN (proximity) | F03 |
| COPYCTL | r05_copy_rows.sh | 127 | control | - | COPY_OFF (proximity) | R05 |
| COPYCTL | r05_copy_rows.sh | 130 | manual | - | COPY_OFF (proximity) | R05 |
| CT-ALL | close_tabs_rows.sh | 144 | asserting | - | - | F01 |
| CT-ARM | close_tabs_rows.sh | 119 | asserting | - | - | F01 |
| CT-CLOSED | close_tabs_rows.sh | 132 | asserting | - | - | F01 |
| CT-OPEN | close_tabs_rows.sh | 103 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CT-OPEN | close_tabs_rows.sh | 108 | asserting | - | ROW_EXPECT_DEAD (proximity) | F01 |
| CWD-AFTER | term_cwd_identity.sh | 256 | asserting | - | - | F06 |
| D00 | diff_frames.sh | 197 | asserting | - | - | F12 |
| D01 | diff_frames.sh | 199 | asserting | - | - | F12 |
| D02 | diff_frames.sh | 203 | asserting | - | - | F12 |
| D03 | diff_frames.sh | 205 | asserting | - | - | F12 |
| D04 | diff_frames.sh | 216 | asserting | - | - | F12 |
| D05 | diff_frames.sh | 378 | asserting | - | - | F12 |
| D06 | diff_frames.sh | 383 | asserting | - | - | F12 |
| D06P | diff_frames.sh | 386 | asserting | - | - | F12 |
| D08 | diff_frames.sh | 394 | asserting | - | - | F12 |
| D09 | diff_frames.sh | 396 | asserting | - | - | F12 |
| D10 | diff_frames.sh | 398 | asserting | - | - | - |
| D11 | diff_frames.sh | 400 | asserting | - | - | - |
| D13 | diff_frames.sh | 402 | asserting | - | - | - |
| D14 | diff_frames.sh | 436 | asserting | - | DJFULL (proximity) | - |
| D15 | diff_frames.sh | 438 | asserting | - | DJFULL (proximity) | F12 |
| DBG-IMEUP | ime_dbg.sh | 112 | asserting | - | - | F17b |
| DBG-IMEUP | ime_dbg.sh | 124 | manual | - | - | F17b |
| DBG-POST-SETTINGS | ime_dbg.sh | 122 | asserting | - | - | F17b |
| DBG-POST-SETTINGS | ime_dbg.sh | 126 | manual | - | - | F17b |
| DBG-TOGGLE | ime_dbg.sh | 117 | asserting | - | - | F17b |
| DBG-TOGGLE | ime_dbg.sh | 125 | manual | - | - | F17b |
| DBG0 | debug_rows.sh | 151 | manual | - | L1 (proximity) | R14 |
| DBG0 | debug_rows.sh | 205 | asserting | - | - | R14 |
| DBG1 | debug_rows.sh | 152 | manual | - | L1 (proximity) | R14 |
| DBG1 | debug_rows.sh | 405 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 408 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1 | debug_rows.sh | 453 | manual | - | - | R14 |
| DBG1 | debug_rows.sh | 454 | asserting | - | - | R14 |
| DBG1-CONTROL | debug_rows.sh | 153 | manual | - | DBG_EXPECT_RED | R14 |
| DBG1-CONTROL | debug_rows.sh | 406 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG1-CONTROL | debug_rows.sh | 409 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG2 | debug_rows.sh | 154 | manual | - | DBG_EXPECT_RED | R14 |
| DBG2 | debug_rows.sh | 456 | manual | - | - | R14 |
| DBG2 | debug_rows.sh | 457 | asserting | - | - | R14 |
| DBG3 | debug_rows.sh | 155 | manual | - | DBG_EXPECT_RED | R14 |
| DBG3 | debug_rows.sh | 411 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 413 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG3 | debug_rows.sh | 459 | manual | - | - | R14 |
| DBG3 | debug_rows.sh | 460 | asserting | - | - | R14 |
| DBG3-CONTROL | debug_rows.sh | 414 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 156 | manual | - | DBG_EXPECT_RED | R14 |
| DBG4 | debug_rows.sh | 418 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 421 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG4 | debug_rows.sh | 463 | manual | - | - | R14 |
| DBG4 | debug_rows.sh | 466 | asserting | - | - | R14 |
| DBG4-CONTROL | debug_rows.sh | 422 | asserting | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 157 | manual | - | DBG_EXPECT_RED | R14 |
| DBG5 | debug_rows.sh | 419 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG5 | debug_rows.sh | 447 | asserting | - | - | R14 |
| DBG5 | debug_rows.sh | 464 | manual | - | - | R14 |
| DBG5 | debug_rows.sh | 479 | asserting | - | - | R14 |
| DBG5-CONTROL | debug_rows.sh | 448 | asserting | - | - | R14 |
| DBG6 | debug_rows.sh | 158 | manual | - | DBG_EXPECT_RED | R14 |
| DBG6 | debug_rows.sh | 424 | manual | - | DBG_EXPECT_RED (proximity) | R14 |
| DBG6 | debug_rows.sh | 426 | asserting | - | DBG_EXPECT_RED (proximity; the row reads N1) | R14 |
| DBG6 | debug_rows.sh | 468 | manual | - | - | R14 |
| DBG6 | debug_rows.sh | 469 | asserting | - | - | R14 |
| DBG6-CONTROL | debug_rows.sh | 427 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 159 | manual | - | DBG_EXPECT_RED | R14 |
| DBG7 | debug_rows.sh | 430 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 432 | asserting | - | - | R14 |
| DBG7 | debug_rows.sh | 471 | manual | - | - | R14 |
| DBG7 | debug_rows.sh | 472 | asserting | - | - | R14 |
| DBG7-CONTROL | debug_rows.sh | 433 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 160 | manual | - | DBG_EXPECT_RED | R14 |
| DBG8 | debug_rows.sh | 436 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 438 | asserting | - | - | R14 |
| DBG8 | debug_rows.sh | 474 | manual | - | - | R14 |
| DBG8 | debug_rows.sh | 475 | asserting | - | - | R14 |
| DBG8-CONTROL | debug_rows.sh | 439 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 161 | manual | - | DBG_EXPECT_RED | R14 |
| DBG9 | debug_rows.sh | 442 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 444 | asserting | - | - | R14 |
| DBG9 | debug_rows.sh | 477 | manual | - | - | R14 |
| DBG9 | debug_rows.sh | 478 | asserting | - | - | R14 |
| DBG9-CONTROL | debug_rows.sh | 445 | asserting | - | - | R14 |
| DEND | diff_frames.sh | 460 | asserting | - | - | F12 |
| DF-KEY | diff_frames.sh | 143 | asserting | - | - | F12 |
| DF-SSH | diff_frames.sh | 148 | asserting | - | - | F12 |
| DFIT | diff_frames.sh | 326 | asserting | - | - | F12 |
| DFS13A | diff_frames.sh | 372 | asserting | - | - | F12 |
| DFS13B | diff_frames.sh | 367 | asserting | - | - | F12 |
| DIMS | diff_frames.sh | 193 | asserting | - | - | F12 |
| DIRTY1 | qa_touch.sh | 1155 | asserting | - | - | - |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 560 | manual | - | - | R11 |
| DISCARD-ROUTE | r11a_hunk_rows.sh | 571 | asserting | - | - | R11 |
| DJSTEP | diff_frames.sh | 433 | asserting | - | DJFULL | F12 |
| DLAND | diff_frames.sh | 359 | asserting | - | - | F12 |
| DMENU | diff_frames.sh | 211 | asserting | - | - | F12 |
| DOC-INTENT | doc_intent_rows.sh | 61 | asserting | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 66 | manual | - | - | F03 |
| DOC-INTENT | doc_intent_rows.sh | 69 | manual | - | - | F03 |
| DOPEN | lib/openfile.inc.sh | 205 | asserting | - | DOPEN_WRITTEN (proximity) | R13 |
| DPAGE | diff_frames.sh | 453 | asserting | - | - | F12 |
| DSTATE1 | diff_frames.sh | 468 | asserting | - | - | F12 |
| DSTATE2 | diff_frames.sh | 470 | asserting | - | - | F12 |
| DSTATE3 | diff_frames.sh | 476 | asserting | - | - | F12 |
| DSTATE4 | diff_frames.sh | 479 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 175 | asserting | - | - | F12 |
| DTERM | diff_frames.sh | 176 | asserting | - | - | F12 |
| EF01 | qa_features.sh | 78 | asserting | - | - | F10 |
| EF02 | qa_features.sh | 80 | asserting | - | - | F10 |
| EF03 | qa_features.sh | 82 | asserting | - | - | F10 |
| EF05 | qa_features.sh | 86 | asserting | - | - | F04 |
| EF06 | qa_features.sh | 88 | asserting | - | - | F10 |
| EF07 | qa_features.sh | 90 | asserting | - | - | F10 |
| EF08c | qa_features.sh | 95 | asserting | - | - | F10 |
| EF08e | qa_features.sh | 99 | asserting | - | - | F10 |
| EF08s | qa_features.sh | 101 | asserting | - | - | F10 |
| EF08t | qa_features.sh | 103 | asserting | - | - | F10 |
| EF08u | qa_features.sh | 93 | asserting | - | - | F10 |
| EF08x | qa_features.sh | 97 | asserting | - | - | F10 |
| EF09 | qa_features.sh | 187 | manual | - | - | F10 |
| EF09 | qa_features.sh | 189 | asserting | - | - | F10 |
| EF09 | qa_features.sh | 191 | asserting | - | - | F10 |
| EF09-CTL | qa_features.sh | 193 | control | - | - | F10 |
| EF10 | qa_features.sh | 196 | manual | - | - | F10 |
| EF11 | qa_features.sh | 198 | asserting | - | - | - |
| EF12 | qa_features.sh | 201 | asserting | - | - | F08 |
| EF13 | qa_features.sh | 203 | asserting | - | - | F08 |
| EF14 | qa_features.sh | 205 | asserting | - | - | F11 |
| EF15 | qa_features.sh | 207 | manual | - | - | F08 |
| EF16 | qa_features.sh | 217 | asserting | - | - | - |
| EF17 | qa_features.sh | 219 | asserting | - | - | F17 |
| EF18 | qa_features.sh | 221 | asserting | - | - | F17 |
| EF19 | qa_features.sh | 224 | asserting | - | - | F01 |
| EF20 | qa_features.sh | 226 | asserting | - | - | F01 |
| EF24 | qa_features.sh | 107 | asserting | - | - | - |
| EF24-CTL | qa_features.sh | 117 | control | - | - | F20 |
| EF24-hot | qa_features.sh | 119 | asserting | - | - | - |
| EF24-pre | qa_features.sh | 114 | asserting | - | - | - |
| EF25 | qa_features.sh | 126 | asserting | - | - | - |
| EF26 | qa_features.sh | 128 | asserting | - | - | - |
| ENC-ROUNDTRIP | bigfile_rows.sh | 985 | asserting | - | - | F19 |
| ENV-ADB | lib/env_precondition.inc.sh | 104 | asserting | - | - | - |
| ENV-APP | lib/env_precondition.inc.sh | 123 | asserting | - | - | - |
| ENV-KVM | lib/env_precondition.inc.sh | 77 | asserting | - | - | - |
| ENV-SSHD | lib/env_precondition.inc.sh | 193 | asserting | - | - | - |
| ERR-SHOWN | term_pane_facts.sh | 252 | asserting | - | - | F06 |
| EXTERNAL-CHANGE | bigfile_rows.sh | 589 | asserting | - | - | R01a |
| F01-CLEAN-START | run_f01_f22.sh | 871 | manual | - | FRESH_RC | F01 |
| F01-CLEAN-START | run_f01_f22.sh | 873 | asserting | - | FRESH_RC (proximity) | F01 |
| F01-CLOSETAB | run_f01_f22.sh | 908 | asserting | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 261 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 263 | manual | - | - | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 269 | manual | - | NE | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 273 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 281 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 283 | manual | - | NE (proximity) | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 294 | manual | - | NEC | F01 |
| F01-LASTTAB-EMPTY | paste_rows.sh | 296 | asserting | - | NEC | F01 |
| F01-LASTTAB-EMPTY-CTL | paste_rows.sh | 302 | control | - | NEC (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 963 | manual | - | NT1 | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 965 | asserting | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE | run_f01_f22.sh | 967 | manual | - | NT1 (proximity) | F01 |
| F01-LASTTAB-NOTE-CTL | run_f01_f22.sh | 969 | control | - | NT1 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 192 | manual | - | - | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 200 | manual | - | NT9 | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 206 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 208 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 210 | manual | - | NT9 (proximity) | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 214 | manual | - | NTP | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 226 | manual | - | NTF | F01 |
| F01-LASTTAB-PASTE | paste_rows.sh | 231 | asserting | - | NTF (proximity) | F01 |
| F01-LASTTAB-PASTE-CTL | paste_rows.sh | 237 | control | - | NTF (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 925 | manual | - | FRESH_RC | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 927 | manual | - | FRESH_RC (proximity) | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 929 | manual | - | NT1 | F01 |
| F01-LASTTAB-REFUSE | run_f01_f22.sh | 931 | asserting | - | NT1 | F01 |
| F01-LASTTAB-REFUSE-CTL | run_f01_f22.sh | 933 | control | - | NT1 (proximity) | F01 |
| F01-NEWTAB | run_f01_f22.sh | 906 | asserting | - | - | F01 |
| F01-NEWTAB-STATUS | run_f01_f22.sh | 2443 | asserting | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 899 | manual | - | - | F01 |
| F01-TYPING | run_f01_f22.sh | 901 | asserting | - | - | F01 |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 882 | manual | - | FRESH_RC (proximity) | - |
| F01-WELCOME-CLOSE | run_f01_f22.sh | 884 | asserting | - | FRESH_RC (proximity) | - |
| F02-THEME-PALETTE | f02_theme_rows.sh | 181 | manual | - | - | F02 |
| F02-THEME-PALETTE | f02_theme_rows.sh | 183 | asserting | - | - | F02 |
| F02-THEME-PALETTE | f02_theme_rows.sh | 185 | asserting | - | - | F02 |
| F02-THEME-PALETTE-CTL | f02_theme_rows.sh | 196 | control | - | - | F02 |
| F02-THEME-SETTING | f02_theme_rows.sh | 130 | manual | - | - | F02 |
| F02-THEME-SETTING | f02_theme_rows.sh | 132 | asserting | - | - | F02 |
| F02-THEME-SETTING | f02_theme_rows.sh | 134 | asserting | - | - | F02 |
| F02-THEME-TOKENS | f02_theme_rows.sh | 155 | manual | - | - | F02 |
| F02-THEME-TOKENS | f02_theme_rows.sh | 156 | manual | - | - | F02 |
| F02-THEME-TOKENS | f02_theme_rows.sh | 157 | manual | - | - | F02 |
| F02-THEME-TOKENS | f02_theme_rows.sh | 161 | asserting | - | - | F02 |
| F02-THEME-TOKENS | f02_theme_rows.sh | 163 | asserting | - | - | F02 |
| F03 | run_f01_f22.sh | 2413 | asserting | - | - | F03 |
| F03-RESTART-CTL | folder_open_rows.sh | 1007 | control | - | WSET_F (proximity) | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 967 | manual | - | - | F03 |
| F03-RESTART-WELCOME-DOOR | folder_open_rows.sh | 969 | asserting | - | - | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 989 | manual | - | WSET_F | F03 |
| F03-RESTART-WELCOME-NEVER | folder_open_rows.sh | 991 | asserting | - | WSET_F | F03 |
| F03-TREE-KB-CTL | folder_open_rows.sh | 903 | control | - | - | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 762 | manual | - | IA (proximity) | F03 |
| F03-TREE-KB-ENTER | folder_open_rows.sh | 765 | asserting | - | IA | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 808 | manual | - | - | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 815 | manual | - | - | F03 |
| F03-TREE-KB-EXPAND | folder_open_rows.sh | 817 | asserting | - | - | F03 |
| F03-TREE-KB-FOCUS | folder_open_rows.sh | 707 | asserting | - | - | F03 |
| F03-TREE-KB-HIDE | folder_open_rows.sh | 842 | asserting | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 735 | manual | - | - | F03 |
| F03-TREE-KB-MOVE | folder_open_rows.sh | 738 | asserting | - | - | F03 |
| F03-TREE-KB-SHOW | folder_open_rows.sh | 684 | asserting | - | - | F03 |
| F04-FIND | run_f01_f22.sh | 1966 | asserting | - | - | F04 |
| F04-FIND-REQUERY | run_f01_f22.sh | 988 | manual | - | RQB1 | - |
| F04-FIND-REQUERY | run_f01_f22.sh | 990 | asserting | - | RQB2 | - |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 1004 | manual | - | TQB1 | F04 |
| F04-FIND-REQUERY-TAB | run_f01_f22.sh | 1006 | asserting | - | TQB1 (proximity) | F04 |
| F04-FIND-REQUERY-TAB-CTL | run_f01_f22.sh | 1008 | control | - | TQB1 (proximity) | F04 |
| F04-GOTO | caret_rows.sh | 826 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 828 | manual | - | TY | F04 |
| F04-GOTO | caret_rows.sh | 873 | manual | - | - | F04 |
| F04-GOTO | caret_rows.sh | 875 | asserting | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 887 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 906 | manual | - | - | F04 |
| F04-GOTO-TAB | caret_rows.sh | 908 | manual | - | TFB | F04 |
| F04-GOTO-TAB | caret_rows.sh | 910 | manual | - | TFB (proximity) | F04 |
| F04-GOTO-TAB | caret_rows.sh | 912 | asserting | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-GOTO-TAB-CTL | caret_rows.sh | 915 | control | - | TFB (proximity; the row reads ANRROW) | F04 |
| F04-REPLACE-ALL | run_f01_f22.sh | 1961 | asserting | - | - | F04 |
| F05 | run_f01_f22.sh | 1755 | asserting | - | PG | F05 |
| F06-FOCUS | run_f01_f22.sh | 1042 | asserting | - | - | F06 |
| F06-KEYGEN | run_f01_f22.sh | 1054 | asserting | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1073 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1076 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1119 | manual | - | - | F06 |
| F06-SSH | run_f01_f22.sh | 1121 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1123 | asserting | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1125 | manual | - | SSHREC | F06 |
| F06-SSH | run_f01_f22.sh | 1127 | manual | - | SSHREC (proximity) | F06 |
| F06-SSH | run_f01_f22.sh | 1129 | asserting | - | SSHREC (proximity) | F06 |
| F06B-TERM-CLIP | f06b_term_font_rows.sh | 184 | manual | - | - | F06b |
| F06B-TERM-CLIP | f06b_term_font_rows.sh | 186 | asserting | - | - | F06b |
| F06B-TERM-FONT-SIZE | f06b_term_font_rows.sh | 166 | manual | - | - | F06b |
| F06B-TERM-FONT-SIZE | f06b_term_font_rows.sh | 168 | asserting | - | - | F06b |
| F06B-TERM-FONT-SIZE | f06b_term_font_rows.sh | 170 | asserting | - | - | F06b |
| F06B-TERM-FONT-SIZE | f06b_term_font_rows.sh | 172 | asserting | - | - | F06b |
| F06B-TERM-MONOSPACE | f06b_term_font_rows.sh | 177 | manual | - | - | F06b |
| F06B-TERM-MONOSPACE | f06b_term_font_rows.sh | 179 | asserting | - | - | F06b |
| F07-SFTP-LIST | run_f01_f22.sh | 1646 | asserting | - | - | F07 |
| F07-SFTP-SAVE | run_f01_f22.sh | 1658 | asserting | - | - | F07 |
| F08-PALETTE | caret_rows.sh | 564 | manual | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-PALETTE | caret_rows.sh | 571 | manual | - | WN0 (proximity) | F08 |
| F08-PALETTE | caret_rows.sh | 573 | asserting | - | WN0 (proximity; the row reads PN0) | F08 |
| F08-RECENT | caret_rows.sh | 1387 | manual | - | PU (proximity) | F08 |
| F08-RECENT | caret_rows.sh | 1398 | asserting | - | - | F08 |
| F08-RECENT-CTL | caret_rows.sh | 1388 | manual | - | PU (proximity) | F08 |
| F08-RECENT-CTL | caret_rows.sh | 1401 | control | - | - | F08 |
| F08-RUN | caret_rows.sh | 676 | manual | - | TMARK | F08 |
| F08-RUN | caret_rows.sh | 682 | manual | - | TMARK (proximity) | F08 |
| F08-RUN | caret_rows.sh | 684 | asserting | - | TMARK (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 727 | manual | - | ROWS0 (proximity) | F08 |
| F08-RUN | caret_rows.sh | 729 | asserting | - | ROWS0 (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 746 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 748 | manual | - | QF | F08 |
| F08-RUN | caret_rows.sh | 758 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 760 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 765 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 767 | asserting | - | QF (proximity; the row reads ANRROW) | F08 |
| F08-RUN | caret_rows.sh | 769 | asserting | - | - | F08 |
| F08-RUN | caret_rows.sh | 777 | manual | - | - | F08 |
| F08-RUN-CTL | caret_rows.sh | 780 | control | - | - | F08 |
| F09-FIND-FILES | run_f01_f22.sh | 2417 | asserting | - | - | F09 |
| F09-FROM-TREE | run_f01_f22.sh | 1725 | manual | - | GT (proximity) | - |
| F09-FROM-TREE | run_f01_f22.sh | 1727 | asserting | - | TR | - |
| F09-GREP-ROW | run_f01_f22.sh | 1709 | manual | - | - | F09 |
| F09-GREP-ROW | run_f01_f22.sh | 1711 | asserting | - | GT | F09 |
| F09-SERVER-GREP | run_f01_f22.sh | 1700 | asserting | - | - | F09 |
| F09-TREE-RESTORE | run_f01_f22.sh | 1733 | asserting | - | PG | - |
| F10-DELETE-LINE | run_f01_f22.sh | 1892 | asserting | - | FB (proximity) | F10 |
| F10-DUPLICATE | run_f01_f22.sh | 1891 | asserting | - | FB (proximity) | F10 |
| F10-FONT | run_f01_f22.sh | 1947 | manual | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1949 | asserting | - | - | F10 |
| F10-FONT | run_f01_f22.sh | 1951 | asserting | - | - | F10 |
| F10-FONT-CTL | run_f01_f22.sh | 1953 | control | - | - | F10 |
| F10-INDENT | run_f01_f22.sh | 1956 | asserting | - | - | F10 |
| F10-MOVE-DOWN | run_f01_f22.sh | 1889 | asserting | - | FB (proximity) | F10 |
| F10-MOVE-UNDO | run_f01_f22.sh | 1890 | asserting | - | FB (proximity) | F10 |
| F10-OUTDENT | run_f01_f22.sh | 1958 | asserting | - | - | F10 |
| F10-SAF-PICKER | run_f01_f22.sh | 1746 | asserting | - | PG | F10 |
| F10-WRAP | run_f01_f22.sh | 1923 | manual | - | TAPSET (proximity) | F10 |
| F10-WRAP | run_f01_f22.sh | 1925 | asserting | - | TAPSET (proximity) | F10 |
| F10-WRAP | run_f01_f22.sh | 1927 | asserting | - | TAPSET (proximity) | F10 |
| F10-WRAP-CTL | run_f01_f22.sh | 1929 | control | - | TAPSET (proximity) | F10 |
| F11-BRACKET | run_f01_f22.sh | 1795 | asserting | - | PRE | F11 |
| F11-JSON | run_f01_f22.sh | 1791 | asserting | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1777 | manual | - | PANEL | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1779 | manual | - | PRE | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1781 | asserting | - | PRE (proximity) | F11 |
| F11-UNDEFINED | run_f01_f22.sh | 1783 | asserting | - | PRE (proximity) | F11 |
| F12-REMOTE-CRLF | run_f01_f22.sh | 1675 | asserting | - | - | F19 |
| F12-REMOTE-END | run_f01_f22.sh | 1665 | asserting | - | - | F19 |
| F12-REMOTE-TYPE | run_f01_f22.sh | 1671 | asserting | - | - | F19 |
| F13-C | f13_grammar_rows.sh | 251 | asserting | - | - | F13 |
| F13-CPP | f13_grammar_rows.sh | 252 | asserting | - | - | F13 |
| F13-DOCKER | f13_grammar_rows.sh | 254 | asserting | - | - | F13 |
| F13-GIT-LIST | run_f01_f22.sh | 1686 | asserting | - | - | F12 |
| F13-GO | f13_grammar_rows.sh | 246 | asserting | - | - | F13 |
| F13-JSX | f13_grammar_rows.sh | 259 | asserting | - | - | F13 |
| F13-NOGRAMMAR | run_f01_f22.sh | 1806 | asserting | - | - | F12 |
| F13-RB-CMT | f13_grammar_rows.sh | 293 | asserting | - | - | F13 |
| F13-RB-CTRL | f13_grammar_rows.sh | 324 | control | comment-off.patch | CC_RUBY | F13 |
| F13-RB-SCOPE | f13_grammar_rows.sh | 276 | asserting | - | - | F13 |
| F13-RB-TOGGLE | f13_grammar_rows.sh | 297 | asserting | - | - | F13 |
| F13-REAPPLY | f13_grammar_rows.sh | 405 | asserting | - | - | F13 |
| F13-REAPPLY | f13_grammar_rows.sh | 408 | asserting | - | - | F13 |
| F13-RS | f13_grammar_rows.sh | 253 | asserting | - | - | F13 |
| F13-RUBY | f13_grammar_rows.sh | 255 | asserting | - | - | F13 |
| F13-SQL | f13_grammar_rows.sh | 250 | asserting | - | - | F13 |
| F13-TOML | f13_grammar_rows.sh | 249 | asserting | - | - | F13 |
| F13-TS | f13_grammar_rows.sh | 247 | asserting | - | - | F13 |
| F13-TSX | f13_grammar_rows.sh | 258 | asserting | - | - | F13 |
| F13-YAML | f13_grammar_rows.sh | 248 | asserting | - | - | F13 |
| F13ABSENT-CONTROL | f13_grammar_rows.sh | 364 | asserting | grammars-absent.patch | GRAMMARS_MISSING (proximity) | F13 |
| F13ABSENT-MISSING | f13_grammar_rows.sh | 360 | asserting | grammars-absent.patch | GRAMMARS_MISSING | F13 |
| F13BROKEN | f13_grammar_rows.sh | 340 | asserting | - | GRAMMARS_BROKEN | - |
| F13BROKEN | f13_grammar_rows.sh | 345 | asserting | - | GRAMMARS_BROKEN (proximity) | - |
| F13CTL | f13_grammar_rows.sh | 370 | control | grammars-absent.patch | GRAMMAR_OFF | - |
| F14-DEFINITION | run_f01_f22.sh | 1833 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-DEFINITION | run_f01_f22.sh | 1835 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1880 | manual | - | FM (proximity) | F14 |
| F14-FORMAT | run_f01_f22.sh | 1882 | manual | - | FB | F14 |
| F14-FORMAT | run_f01_f22.sh | 1884 | asserting | - | FB | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 305 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 321 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 332 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 348 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 355 | manual | - | - | F14 |
| F14-HIGHLIGHT | lsp_highlight_rows.sh | 361 | asserting | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 306 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 322 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 333 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 349 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 356 | manual | - | - | F14 |
| F14-HIGHLIGHT-CONTROL | lsp_highlight_rows.sh | 374 | asserting | - | - | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 334 | manual | - | TABFO (proximity) | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 350 | manual | - | - | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 357 | manual | - | - | F14 |
| F14-HIGHLIGHT-DRAWN | lsp_highlight_rows.sh | 381 | manual | - | - | F14 |
| F14-HOVER | run_f01_f22.sh | 1825 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-HOVER | run_f01_f22.sh | 1827 | asserting | - | SAF_NAMED (proximity) | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 342 | manual | - | - | F14 |
| F14-REFS-CROSS | lsp_refs_rows.sh | 397 | asserting | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 343 | manual | - | - | F14 |
| F14-REFS-NONE | lsp_refs_rows.sh | 455 | asserting | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 344 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 407 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 423 | manual | - | - | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 425 | manual | - | DRAWN_N | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 430 | asserting | - | DRAWN_N | F14 |
| F14-REFS-ORDER | lsp_refs_rows.sh | 432 | asserting | - | DRAWN_N (proximity) | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 345 | manual | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 482 | manual | - | - | F14 |
| F14-REFS-SAME | lsp_refs_rows.sh | 491 | asserting | - | SKIP_SAME | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 346 | manual | - | - | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 509 | asserting | - | COPIES | F14 |
| F14-REFS-STAGED | lsp_refs_rows.sh | 511 | manual | - | COPIES (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1839 | manual | - | SAF_NAMED (proximity) | F14 |
| F14-RENAME | run_f01_f22.sh | 1843 | manual | - | RDLG | F14 |
| F14-RENAME | run_f01_f22.sh | 1846 | asserting | - | RDLG | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 536 | asserting | - | TABFORC | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 552 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 571 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 592 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 604 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 622 | asserting | - | - | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 637 | asserting | - | R0RC | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 665 | asserting | - | R0 | F14 |
| F14-RENAME-CROSS | lsp_rename_cross_rows.sh | 667 | asserting | - | R0 (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 537 | asserting | - | TABFORC | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 553 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 572 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 593 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 605 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 623 | asserting | - | - | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 683 | asserting | - | TABFORC | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 693 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 707 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 722 | asserting | - | R1RC | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 740 | asserting | - | R1 | F14 |
| F14-RENAME-CROSS-CONTROL | lsp_rename_cross_rows.sh | 742 | asserting | - | R1 (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 538 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 554 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 573 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 594 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 606 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 624 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 684 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 694 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 760 | asserting | - | - | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 772 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 781 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 793 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 802 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 813 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 827 | asserting | - | R2RC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 840 | asserting | - | TB0RC | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 858 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 872 | asserting | - | T0 | F14 |
| F14-RENAME-TAB | lsp_rename_cross_rows.sh | 874 | asserting | - | T0 | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 539 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 555 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 574 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 595 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 607 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 625 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 685 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 695 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 761 | asserting | - | - | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 773 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 782 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 794 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 803 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 814 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 860 | asserting | - | TB0 (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 888 | asserting | - | T0 (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 899 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 907 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 919 | asserting | - | TABFORC | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 927 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 940 | asserting | - | TABFO (proximity) | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 966 | asserting | - | C0 | F14 |
| F14-RENAME-TAB-CONTROL | lsp_rename_cross_rows.sh | 968 | asserting | - | C0 | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 349 | manual | - | - | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 385 | manual | - | - | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 402 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 413 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF | lsp_typedef_rows.sh | 436 | asserting | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 350 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 386 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 403 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 414 | manual | - | TABFO (proximity) | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 449 | manual | - | - | F14 |
| F14-TYPEDEF-CONTROL | lsp_typedef_rows.sh | 463 | asserting | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 351 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 387 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 481 | manual | - | - | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 487 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 496 | manual | - | TDEFO (proximity) | F14 |
| F14-TYPEDEF-ELSEWHERE | lsp_typedef_rows.sh | 509 | asserting | - | - | F14 |
| F15-PREVIEW | run_f01_f22.sh | 1634 | asserting | - | - | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1858 | manual | - | RDLG (proximity) | F15 |
| F15-SNIPPET | run_f01_f22.sh | 1860 | asserting | - | RDLG (proximity) | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1866 | manual | - | - | F15 |
| F15-SNIPPET-B | run_f01_f22.sh | 1868 | asserting | - | - | F15 |
| F16 | run_f01_f22.sh | 1639 | asserting | - | - | R02 |
| F16-PREVIEW-A11Y | f16_preview_rows.sh | 363 | manual | - | - | F16 |
| F16-PREVIEW-A11Y | f16_preview_rows.sh | 365 | manual | - | - | F16 |
| F16-PREVIEW-A11Y | f16_preview_rows.sh | 367 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 598 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 606 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-ANCHOR | f16_preview_rows.sh | 613 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 693 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 698 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-EMOJI | f16_preview_rows.sh | 712 | asserting | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 666 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 672 | manual | - | - | F16 |
| F16-PREVIEW-ANCHOR-MISS | f16_preview_rows.sh | 680 | asserting | - | - | F16 |
| F16-PREVIEW-AUTOLINK | f16_preview_rows.sh | 457 | asserting | - | - | F16 |
| F16-PREVIEW-BLOCKS | f16_preview_rows.sh | 326 | asserting | - | - | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 648 | manual | - | SW (proximity) | F16 |
| F16-PREVIEW-COMMENT | f16_preview_rows.sh | 654 | asserting | - | SW (proximity) | F16 |
| F16-PREVIEW-CONTROL | f16_preview_rows.sh | 314 | asserting | - | - | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 741 | manual | - | - | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 743 | manual | - | ED_TAG | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 749 | manual | - | ED_TAG (proximity) | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 751 | manual | - | ED_TAG (proximity) | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 767 | asserting | - | CO_BODY | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 769 | manual | - | CO_BODY (proximity) | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 774 | manual | - | CO_BODY (proximity; the row reads PICK_SINCE) | F16 |
| F16-PREVIEW-COPY | f16_preview_rows.sh | 777 | manual | - | CO_BODY (proximity) | F16 |
| F16-PREVIEW-ESC | f16_preview_rows.sh | 334 | asserting | - | - | F16 |
| F16-PREVIEW-FENCE | f16_preview_rows.sh | 439 | asserting | - | - | F16 |
| F16-PREVIEW-FILE | f16_preview_rows.sh | 289 | manual | - | PICK_SINCE (proximity) | F16 |
| F16-PREVIEW-FILE | f16_preview_rows.sh | 292 | asserting | - | PICK_SINCE (proximity) | F16 |
| F16-PREVIEW-FIXTURE | f16_preview_rows.sh | 236 | manual | - | - | F16 |
| F16-PREVIEW-FIXTURE | f16_preview_rows.sh | 238 | asserting | - | - | F16 |
| F16-PREVIEW-HARDBREAK | f16_preview_rows.sh | 469 | asserting | - | - | F16 |
| F16-PREVIEW-HEADING | f16_preview_rows.sh | 320 | asserting | - | - | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 579 | manual | - | - | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 581 | asserting | - | IBAD | F16 |
| F16-PREVIEW-IMG-BLOCK | f16_preview_rows.sh | 584 | manual | - | IBAD (proximity) | F16 |
| F16-PREVIEW-INLINE | f16_preview_rows.sh | 464 | asserting | - | - | F16 |
| F16-PREVIEW-ORDERED | f16_preview_rows.sh | 448 | asserting | - | - | F16 |
| F16-PREVIEW-QUOTE | f16_preview_rows.sh | 444 | asserting | - | - | F16 |
| F16-PREVIEW-RAWHTML | f16_preview_rows.sh | 475 | asserting | - | - | F16 |
| F16-PREVIEW-REFLINK | f16_preview_rows.sh | 453 | asserting | - | - | F16 |
| F16-PREVIEW-RULE | f16_preview_rows.sh | 435 | asserting | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 488 | manual | - | - | F16 |
| F16-PREVIEW-SCROLL | f16_preview_rows.sh | 500 | asserting | - | - | F16 |
| F16-PREVIEW-SETEXT | f16_preview_rows.sh | 431 | asserting | - | - | F16 |
| F16-PREVIEW-SYNC | f16_preview_rows.sh | 533 | manual | - | SYNC_TOP1 | F16 |
| F16-PREVIEW-SYNC | f16_preview_rows.sh | 536 | asserting | - | SYNC_TOP1 | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 626 | manual | - | - | F16 |
| F16-PREVIEW-TABLE-WIDTH | f16_preview_rows.sh | 638 | asserting | - | SW | F16 |
| F17-SETTINGS | run_f01_f22.sh | 1013 | asserting | - | TQB1 (proximity) | F17 |
| F17-THEME | f02_theme_rows.sh | 148 | manual | - | - | F02 |
| F17-THEME | f02_theme_rows.sh | 150 | asserting | - | - | F02 |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1028 | manual | - | TQB1 (proximity) | F10 |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1030 | asserting | - | - | F10 |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1032 | asserting | - | - | F10 |
| F17-WRAP-ZOOM | run_f01_f22.sh | 1034 | asserting | - | - | F10 |
| F18-BRACKET | bracket_rows.sh | 273 | manual | - | BJ | F18 |
| F18-BRACKET | bracket_rows.sh | 275 | asserting | - | BJ (proximity) | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1984 | manual | - | - | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1986 | manual | - | OFP | F18 |
| F18-OUTLINE | run_f01_f22.sh | 1990 | asserting | - | OFP | F18 |
| F19-CRLF | f19_pair.inc.sh | 167 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 169 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 171 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 173 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 175 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 177 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 179 | manual | - | - | F19 |
| F19-CRLF | f19_pair.inc.sh | 181 | asserting | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 137 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 139 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 141 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 146 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 148 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 150 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 152 | manual | - | - | F19 |
| F19-LF | f19_pair.inc.sh | 154 | asserting | - | - | F19 |
| F19-LOCAL-CRLF | run_f01_f22.sh | 1995 | asserting | - | OFP (proximity) | - |
| F19-WIN1252 | run_f01_f22.sh | 2001 | asserting | - | OFP (proximity) | - |
| F20-HOTEXIT | run_f01_f22.sh | 1146 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1148 | manual | - | HT | F20 |
| F20-HOTEXIT | run_f01_f22.sh | 1150 | asserting | - | HT (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1167 | manual | - | FRESH_RC | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1169 | manual | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB | run_f01_f22.sh | 1171 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-HOTEXIT-TAB-CTL | run_f01_f22.sh | 1173 | control | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 308 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 310 | asserting | - | KP | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 312 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 314 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 316 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 324 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 330 | asserting | - | KP (proximity) | F20 |
| F20-ROTATE-RESUME | rotate_rows.sh | 336 | asserting | - | - | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 374 | asserting | - | FRESH_RC | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 376 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 378 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 380 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 382 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 385 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 389 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB | rotate_rows.sh | 391 | asserting | - | FRESH_RC (proximity) | F20 |
| F20-ROTATE-RESUME-TAB-CTL | rotate_rows.sh | 393 | control | - | FRESH_RC (proximity) | F20 |
| F20-SETTINGS-RESTORE | run_f01_f22.sh | 1016 | asserting | - | TQB1 (proximity) | F20 |
| F21-ABI | run_f01_f22.sh | 890 | asserting | - | FRESH_RC (proximity) | F21 |
| F21-LOGTAG | run_f01_f22.sh | 888 | asserting | - | FRESH_RC (proximity) | F21 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 85 | manual | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 91 | manual | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 94 | manual | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 101 | asserting | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 105 | asserting | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 110 | asserting | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 113 | asserting | - | - | F22 |
| F22-RELEASE-ARTIFACT | release_rows.sh | 116 | asserting | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 86 | manual | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 92 | manual | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 95 | manual | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 102 | asserting | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 106 | asserting | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 111 | manual | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 114 | manual | - | - | F22 |
| F22-RELEASE-CONTENT | release_rows.sh | 117 | asserting | - | - | F22 |
| F22-RELEASE-CTL | release_rows.sh | 122 | control | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 84 | manual | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 90 | manual | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 93 | manual | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 100 | asserting | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 104 | asserting | - | - | F22 |
| F22-RELEASE-RUN | release_rows.sh | 108 | asserting | - | - | F22 |
| FIXTURE | r11a_hunk_rows.sh | 230 | asserting | - | - | - |
| FIXTURE | r11a_hunk_rows.sh | 232 | asserting | - | - | - |
| FIXTURE | r11a_newfile_rows.sh | 131 | asserting | - | - | - |
| FIXTURE | r11a_partial_rows.sh | 161 | asserting | - | - | - |
| FIXTURE | viewer_fit.sh | 72 | manual | - | - | - |
| FIXTURE2 | r11a_hunk_rows.sh | 595 | asserting | - | - | - |
| FIXTURE3 | r11a_hunk_rows.sh | 543 | asserting | - | - | - |
| FO-FILE | folder_open_rows.sh | 418 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-FILE | folder_open_rows.sh | 422 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-FILE | folder_open_rows.sh | 436 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 440 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 449 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 487 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 495 | asserting | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 498 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 510 | manual | - | - | F03 |
| FO-FILE | folder_open_rows.sh | 518 | manual | - | - | F03 |
| FO-FIXTURE | folder_open_rows.sh | 386 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 417 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-OPEN | folder_open_rows.sh | 421 | manual | - | FO_LOG0 (proximity) | F03 |
| FO-OPEN | folder_open_rows.sh | 435 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 438 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 448 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 467 | manual | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 469 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 509 | asserting | - | - | F03 |
| FO-OPEN | folder_open_rows.sh | 517 | manual | - | - | F03 |
| FO-OPEN-CTL | folder_open_rows.sh | 531 | control | - | - | F03 |
| FOCUSCTL | r06_focus_rows.sh | 183 | control | - | FOCUS_OFF | R06 |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 86 | manual | - | AFG | R13 |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 92 | asserting | - | AFG | R13 |
| FOLD-OPEN-PROBE | fold_open_probe.sh | 93 | asserting | - | AFG | R13 |
| FOLD-SCROLL | fold_mc_rows.sh | 287 | manual | - | - | R13 |
| FOLD0 | fold_rows.sh | 241 | asserting | - | AFG (proximity) | R13 |
| FOLD1 | fold_rows.sh | 248 | asserting | - | AFG (proximity) | R13 |
| FOLD10 | fold_rows.sh | 302 | asserting | - | - | R13 |
| FOLD11 | fold_rows.sh | 307 | asserting | - | - | R13 |
| FOLD12-CARET | fold_rows.sh | 342 | asserting | - | - | R13 |
| FOLD12-DOWN | fold_rows.sh | 336 | asserting | - | FIXTAB | R13 |
| FOLD12-FOLD | fold_rows.sh | 331 | asserting | - | FIXTAB | R13 |
| FOLD12-MARKER | fold_rows.sh | 338 | asserting | - | FIXTAB | R13 |
| FOLD12-UNFOLD | fold_rows.sh | 333 | asserting | - | FIXTAB | R13 |
| FOLD13 | fold_rows.sh | 348 | asserting | - | - | R13 |
| FOLD14 | fold_rows.sh | 354 | asserting | - | - | R13 |
| FOLD2 | fold_rows.sh | 253 | asserting | - | AFG (proximity) | R13 |
| FOLD3-REPLACE | fold_rows.sh | 260 | asserting | - | - | R13 |
| FOLD3-TYPE | fold_rows.sh | 258 | asserting | - | - | R13 |
| FOLD4 | fold_rows.sh | 265 | asserting | - | - | R13 |
| FOLD5 | fold_rows.sh | 272 | asserting | - | - | R13 |
| FOLD6 | fold_rows.sh | 277 | asserting | - | - | R13 |
| FOLD7 | fold_rows.sh | 282 | asserting | - | - | R13 |
| FOLD8 | fold_rows.sh | 288 | asserting | - | - | R13 |
| FOLD9 | fold_rows.sh | 293 | asserting | - | - | R13 |
| FR-MC | fold_mc_rows.sh | 306 | asserting | - | - | R13 |
| G0 | qa_guest2.sh | 84 | asserting | - | - | - |
| G0 | qa_guest2.sh | 85 | asserting | - | - | - |
| G0b | qa_guest2.sh | 89 | asserting | - | - | - |
| G1 | qa_guest2.sh | 108 | asserting | - | - | - |
| G1b | qa_guest2.sh | 113 | asserting | - | - | - |
| G2 | qa_guest2.sh | 119 | asserting | - | - | - |
| G2 | qa_guest2.sh | 121 | asserting | - | - | - |
| G3 | qa_guest2.sh | 129 | asserting | - | - | - |
| G4 | qa_guest2.sh | 173 | asserting | - | - | - |
| GAP-APK-ABI | gap_rows.sh | 403 | asserting | - | FD2 (proximity) | - |
| GAP-APK-ABI | gap_rows.sh | 405 | manual | - | FD2 (proximity) | - |
| GAP-FLING | gap_rows.sh | 280 | manual | - | FL | - |
| GAP-FLING | gap_rows.sh | 282 | manual | - | MOVED | - |
| GAP-FLING | gap_rows.sh | 284 | asserting | - | MOVED | - |
| GAP-FLING-DRAG | gap_rows.sh | 389 | manual | - | FT2 | - |
| GAP-FLING-DRAG | gap_rows.sh | 391 | manual | - | FT2 (proximity) | - |
| GAP-FLING-DRAG | gap_rows.sh | 393 | asserting | - | FD2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 360 | manual | - | FT2 | - |
| GAP-FLING-MIDGLIDE | gap_rows.sh | 368 | asserting | - | MGOK | - |
| GAP-FLING-TWICE | gap_rows.sh | 335 | manual | - | FT2 | - |
| GAP-FLING-TWICE | gap_rows.sh | 337 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 339 | manual | - | FT2 (proximity) | - |
| GAP-FLING-TWICE | gap_rows.sh | 341 | asserting | - | LNT | - |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 870 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-BANNER-GRANTED | gap_rows.sh | 872 | asserting | - | FSCAT (proximity) | F23 |
| GAP-FS-DENIED | gap_rows.sh | 592 | manual | - | - | F23 |
| GAP-FS-DENIED | gap_rows.sh | 601 | manual | - | - | F23 |
| GAP-FS-DENIED | gap_rows.sh | 603 | asserting | - | FSTERM | F23 |
| GAP-FS-DENIED-PORT | gap_rows.sh | 668 | manual | - | - | F23 |
| GAP-FS-LAND-PANES | gap_rows.sh | 757 | asserting | - | - | F23 |
| GAP-FS-MANIFEST | gap_rows.sh | 559 | asserting | - | - | F23 |
| GAP-FS-PALETTE | gap_rows.sh | 798 | asserting | - | - | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 736 | asserting | - | PO_RET0 | F23 |
| GAP-FS-PORT-BANNER-WRAP | gap_rows.sh | 738 | manual | - | PO_RET0 (proximity) | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 789 | asserting | - | - | F23 |
| GAP-FS-PORT-F13 | gap_rows.sh | 791 | manual | - | - | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 747 | asserting | - | PO_RET0 (proximity) | F23 |
| GAP-FS-PORT-NOTERM | gap_rows.sh | 749 | manual | - | PO_RET0 (proximity) | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 775 | asserting | - | - | F23 |
| GAP-FS-PORT-OVERLAP | gap_rows.sh | 777 | manual | - | - | F23 |
| GAP-FS-PROMPT | gap_rows.sh | 580 | asserting | - | - | F23 |
| GAP-FS-PROMPT-ONCE | gap_rows.sh | 584 | asserting | - | - | F23 |
| GAP-FS-PROMPT-PORT | gap_rows.sh | 578 | manual | - | - | F23 |
| GAP-FS-READ | gap_rows.sh | 853 | manual | - | - | F23 |
| GAP-FS-READ | gap_rows.sh | 855 | asserting | - | FSCAT | F23 |
| GAP-FS-READ | gap_rows.sh | 861 | manual | - | FSCAT (proximity) | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 917 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 974 | asserting | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 976 | manual | - | - | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 978 | asserting | - | FSREVH | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 980 | asserting | - | FSREVZ | F23 |
| GAP-FS-REVOKE | gap_rows.sh | 984 | manual | - | FSREVZ (proximity) | F23 |
| GAP-LINE-JOIN | gap_rows.sh | 416 | asserting | - | CL1 | - |
| GAP-PTY-IME | gap_rows.sh | 437 | manual | - | CL1 (proximity) | - |
| GAP-PTY-IME | gap_rows.sh | 441 | asserting | - | CL1 (proximity) | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 202 | manual | - | - | - |
| GAP-SETTINGS-FULLSCREEN | gap_rows.sh | 204 | asserting | - | SAME | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 230 | manual | - | CS (proximity) | - |
| GAP-SPLIT-NONTEXT | gap_rows.sh | 232 | asserting | - | CS (proximity) | - |
| GAP-TERM-BASIC | gap_rows.sh | 460 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 467 | manual | - | - | - |
| GAP-TERM-BASIC | gap_rows.sh | 479 | asserting | - | TB_SKIP | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 218 | manual | - | CS | - |
| GAP-THEME-APPWIDE | gap_rows.sh | 220 | asserting | - | CS | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 179 | manual | - | - | - |
| GAP-WELCOME-CLOSE | gap_rows.sh | 181 | asserting | - | - | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 488 | manual | - | WA0 | - |
| GAP-WELCOME-RELAUNCH-CLOSED | gap_rows.sh | 489 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-NEVER | gap_rows.sh | 492 | asserting | - | WA1 | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 513 | manual | - | PALLEFT | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 516 | manual | - | PALLEFT (proximity) | - |
| GAP-WELCOME-RELAUNCH-REENABLE | gap_rows.sh | 518 | asserting | - | WC1 | - |
| GIT-SCROLL | split_rows.sh | 340 | manual | - | - | F12 |
| GIT-WRAP | split_rows.sh | 345 | manual | - | - | F12 |
| GIT-WRAP-CLIP | split_rows.sh | 417 | manual | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 384 | asserting | - | - | F12 |
| GIT-WRAP-PERF | split_rows.sh | 386 | manual | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 401 | asserting | - | - | F12 |
| GIT-WRAP-PERF-1000 | split_rows.sh | 403 | manual | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 411 | asserting | - | - | F12 |
| GIT-WRAP-PERF-ABS | split_rows.sh | 413 | manual | - | - | F12 |
| GIT-WRAP-PERF-CTRL | split_rows.sh | 362 | control | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 376 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 378 | manual | - | - | F12 |
| GIT-WRAP-PERF-FLOOR | split_rows.sh | 380 | asserting | - | - | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 309 | manual | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND | gitcmd_rows.sh | 318 | asserting | - | HEADHAS (proximity) | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 330 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 338 | manual | - | - | F12 |
| GITCMD-AMEND-PUSHED | gitcmd_rows.sh | 347 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 383 | manual | - | - | F12 |
| GITCMD-BRANCH-DELETE | gitcmd_rows.sh | 390 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-FORCE | gitcmd_rows.sh | 409 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UNMERGED | gitcmd_rows.sh | 399 | asserting | - | - | F12 |
| GITCMD-BRANCH-DELETE-UPSTREAM | gitcmd_rows.sh | 421 | asserting | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 286 | manual | - | - | F12 |
| GITCMD-COMMIT | gitcmd_rows.sh | 294 | asserting | - | - | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 550 | manual | - | CD_OK | F12 |
| GITCMD-FAILURE-DOC | gitcmd_rows.sh | 553 | asserting | - | CD_OK (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 579 | manual | - | FWORDS (proximity) | F12 |
| GITCMD-FETCH | gitcmd_rows.sh | 589 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 194 | asserting | - | - | F12 |
| GITCMD-FIXTURE | gitcmd_rows.sh | 197 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 398 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 399 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 400 | asserting | - | - | F12 |
| GITCMD-FIXTURE | row_cells_selftest.sh | 401 | asserting | - | - | F12 |
| GITCMD-KEY | gitcmd_rows.sh | 213 | asserting | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 240 | manual | - | - | F12 |
| GITCMD-LOG-NEWEST | gitcmd_rows.sh | 243 | asserting | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 241 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 254 | manual | - | - | F12 |
| GITCMD-LOG-ORDER | gitcmd_rows.sh | 257 | asserting | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 266 | manual | - | - | F12 |
| GITCMD-LOG-SHOW | gitcmd_rows.sh | 271 | asserting | - | - | F12 |
| GITCMD-SSH | gitcmd_rows.sh | 216 | asserting | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 486 | manual | - | - | F12 |
| GITCMD-STASH-APPLY | gitcmd_rows.sh | 495 | asserting | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 488 | manual | - | - | F12 |
| GITCMD-STASH-DROP | gitcmd_rows.sh | 509 | asserting | - | MARK | F12 |
| GITCMD-UNDO-COMMIT | gitcmd_rows.sh | 445 | asserting | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 460 | manual | - | - | F12 |
| GITCMD-UNDO-COMMIT-PUSHED | gitcmd_rows.sh | 473 | asserting | - | - | F12 |
| GT1 | qa_touch.sh | 805 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 807 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 809 | asserting | - | - | F01 |
| GT1 | qa_touch.sh | 811 | asserting | - | - | F01 |
| GT2 | qa_touch.sh | 821 | manual | - | CE2 | F01 |
| GT2 | qa_touch.sh | 823 | manual | - | CE2 (proximity) | F01 |
| GT2 | qa_touch.sh | 825 | asserting | - | CE2 | F01 |
| GT3 | qa_touch.sh | 843 | asserting | - | CE2 (proximity) | F01 |
| GT4 | qa_touch.sh | 848 | asserting | - | - | - |
| GT4 | qa_touch.sh | 850 | manual | - | - | - |
| GT5 | pty_rows.sh | 306 | asserting | - | - | F06 |
| GT5 | pty_rows.sh | 307 | manual | - | - | F06 |
| GT5 | qa_touch.sh | 868 | asserting | - | C1B (proximity) | F06 |
| GT5 | maestro/run_maestro.sh | 237 | manual | - | - | F06 |
| GT5 | maestro/run_maestro.sh | 239 | asserting | - | - | F06 |
| GT5b | maestro/run_maestro.sh | 242 | asserting | - | - | - |
| GT5c | qa_touch.sh | 857 | asserting | - | C1B | F06 |
| GT5c | qa_touch.sh | 860 | manual | - | C1B | F06 |
| GT5d | qa_touch.sh | 858 | asserting | - | C1B | F06 |
| GT5d | qa_touch.sh | 861 | manual | - | C1B | F06 |
| GT6 | qa_touch.sh | 877 | manual | - | TP6 | F06 |
| GT6 | qa_touch.sh | 879 | manual | - | TP6 (proximity) | F06 |
| GT6 | qa_touch.sh | 881 | asserting | - | TP6 | F06 |
| GT7 | qa_touch.sh | 885 | asserting | - | B7 | F06 |
| GT8 | qa_touch.sh | 887 | manual | - | B7 | F06b |
| GT8 | maestro/run_maestro.sh | 246 | manual | - | - | F06b |
| GUEST0 | qa_touch.sh | 600 | asserting | - | - | F24 |
| GUEST1 | qa_touch.sh | 608 | asserting | - | - | F24 |
| HF0 | qa_touch.sh | 891 | asserting | - | B7 | F01 |
| HF1 | qa_touch.sh | 893 | asserting | - | B7 | F01 |
| HF2 | qa_touch.sh | 896 | asserting | - | B7 | R15 |
| HF3 | qa_touch.sh | 898 | asserting | - | B7 | R15 |
| HF4 | pty_rows.sh | 313 | asserting | - | - | F06 |
| HF4 | pty_rows.sh | 314 | manual | - | - | F06 |
| HF4 | qa_touch.sh | 906 | manual | - | LB | F06 |
| HF4 | qa_touch.sh | 908 | asserting | - | LB | F06 |
| HF4 | maestro/run_maestro.sh | 241 | asserting | - | - | F06 |
| HF5 | qa_touch.sh | 911 | manual | - | LB (proximity) | F06 |
| HF6 | qa_touch.sh | 913 | asserting | - | LB (proximity) | F08 |
| IDENT-COMPLETE-CONTROL | md_ident_complete_rows.sh | 126 | asserting | - | - | F15 |
| IDENT-COMPLETE-NAME | md_ident_complete_rows.sh | 113 | asserting | - | - | F15 |
| IDENT-FIXTURE | md_ident_complete_rows.sh | 82 | manual | - | - | F15 |
| IDENT-FIXTURE | md_ident_complete_rows.sh | 84 | asserting | - | - | F15 |
| IDENT-PATH | md_ident_complete_rows.sh | 103 | asserting | - | - | F15 |
| IM-OVERLAY | ime_overlay_rows.sh | 86 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 90 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 91 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 118 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 125 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 128 | asserting | - | - | F17b |
| IM-OVERLAY | ime_overlay_rows.sh | 135 | asserting | - | - | F17b |
| IME-KEYS | fold_mc_rows.sh | 207 | manual | - | - | R13 |
| IME-KEYS | fold_mc_rows.sh | 209 | asserting | - | - | R13 |
| IME-MC | fold_mc_rows.sh | 186 | asserting | - | - | R13 |
| IME-MC | fold_mc_rows.sh | 189 | asserting | - | - | R13 |
| IME-MC2 | fold_mc_rows.sh | 226 | asserting | - | - | R13 |
| IME-MC2 | fold_mc_rows.sh | 228 | manual | - | - | R13 |
| IME-MC2 | fold_mc_rows.sh | 231 | manual | - | - | R13 |
| IME-STALE-COMPOSE | fold_mc_rows.sh | 272 | asserting | - | - | R13 |
| IME-STALE-HIDE | fold_mc_rows.sh | 265 | asserting | - | - | R13 |
| IME-STALE-KBKEYS | fold_mc_rows.sh | 268 | asserting | - | - | R13 |
| IME-STALE-TYPE | fold_mc_rows.sh | 251 | asserting | - | - | R13 |
| IME-TAB | fold_mc_rows.sh | 214 | manual | - | - | R13 |
| INDENT-SEL-CONTROL | indent_sel_rows.sh | 59 | asserting | - | - | F10 |
| INDENT-SEL-NOSEL | indent_sel_rows.sh | 74 | asserting | - | - | F10 |
| INDENT-SEL-SHIFTTAB | indent_sel_rows.sh | 68 | asserting | - | - | F10 |
| INDENT-SEL-TAB | indent_sel_rows.sh | 64 | asserting | - | - | F10 |
| JOBS-BG | term_jobs_rows.sh | 69 | asserting | - | - | F06 |
| JOBS-BG-RESUME | term_jobs_rows.sh | 80 | asserting | - | - | F06 |
| JOBS-CTRL-Z | term_jobs_rows.sh | 77 | control | - | - | F06 |
| JSON-UNWRAP | landing_rows.sh | 377 | manual | - | - | F01 |
| JSON-UNWRAP | landing_rows.sh | 379 | manual | - | - | F01 |
| JSON-UNWRAP | landing_rows.sh | 394 | asserting | - | - | F01 |
| JSON-UNWRAP | landing_rows.sh | 396 | manual | - | - | F01 |
| JSON-UNWRAP-CTL | landing_rows.sh | 408 | manual | - | - | F01 |
| JSON-UNWRAP-CTL | landing_rows.sh | 410 | manual | - | - | F01 |
| JSON-UNWRAP-CTL | landing_rows.sh | 425 | control | - | - | F01 |
| JSON-UNWRAP-CTL | landing_rows.sh | 427 | manual | - | - | F01 |
| KB | diff_frames.sh | 493 | asserting | - | - | - |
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
| KFLOW-GRANT | land_keyboard_flow.sh | 696 | asserting | - | - | F03 |
| KFLOW-OPEN | land_keyboard_flow.sh | 628 | asserting | - | - | F03 |
| KFLOW-RETURN | land_keyboard_flow.sh | 674 | asserting | - | - | F03 |
| KFLOW-SAVE | land_keyboard_flow.sh | 639 | asserting | - | - | F03 |
| KFLOW-TERM | land_keyboard_flow.sh | 659 | asserting | - | - | F06 |
| KPINSET-IME | stack_restore_rows.sh | 305 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 307 | manual | - | - | F17b |
| KPINSET-IME | stack_restore_rows.sh | 309 | asserting | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 314 | manual | - | - | F17b |
| KPINSET-IME-VIS | stack_restore_rows.sh | 316 | manual | - | - | F17b |
| L1 | landscape_rows.sh | 355 | manual | - | - | R15 |
| L1 | landscape_rows.sh | 357 | manual | - | - | R15 |
| L1 | landscape_rows.sh | 359 | asserting | - | - | R15 |
| L2 | landscape_rows.sh | 367 | manual | - | - | R15 |
| L2 | landscape_rows.sh | 369 | asserting | - | - | R15 |
| L3 | landscape_rows.sh | 375 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 390 | manual | - | - | R15 |
| L3-BAND | landscape_rows.sh | 392 | asserting | - | - | R15 |
| L3-BAND | landscape_rows.sh | 395 | manual | - | - | R15 |
| L3b | landscape_rows.sh | 406 | manual | - | - | - |
| L3b | landscape_rows.sh | 408 | manual | - | - | - |
| L3b | landscape_rows.sh | 410 | asserting | - | - | - |
| L4 | landscape_rows.sh | 415 | manual | - | - | R15 |
| L5 | landscape_rows.sh | 422 | manual | - | - | R13 |
| L5 | landscape_rows.sh | 424 | asserting | - | - | R13 |
| L6 | landscape_rows.sh | 249 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 254 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 259 | manual | - | LAND_H (proximity) | R15 |
| L6 | landscape_rows.sh | 277 | asserting | - | - | R15 |
| L6C | landscape_rows.sh | 534 | manual | - | - | R15 |
| L6C | landscape_rows.sh | 536 | manual | - | - | R15 |
| L7 | landscape_rows.sh | 430 | asserting | - | - | R15 |
| L8 | landscape_rows.sh | 485 | manual | - | WINLEFT (proximity) | R15 |
| L8 | landscape_rows.sh | 487 | manual | - | TR_EDGE | R15 |
| L8 | landscape_rows.sh | 489 | manual | - | TR_EDGE (proximity) | R15 |
| L8 | landscape_rows.sh | 493 | asserting | - | LANDLOG | R15 |
| L8CTL | landscape_rows.sh | 550 | control | - | - | - |
| L9 | landscape_rows.sh | 508 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 510 | manual | - | LANDLOG (proximity) | R15 |
| L9 | landscape_rows.sh | 512 | asserting | - | LANDLOG (proximity) | R15 |
| LINK0 | qa_touch.sh | 1062 | asserting | - | - | F24 |
| LINK0b | qa_touch.sh | 1066 | asserting | - | - | F24 |
| LINK0c | qa_touch.sh | 1070 | asserting | - | - | F24 |
| LINK1 | qa_touch.sh | 1130 | asserting | - | - | F24 |
| LINK10 | qa_touch.sh | 1137 | asserting | - | - | F24 |
| LINK2 | qa_touch.sh | 1131 | asserting | - | - | - |
| LINK3 | qa_touch.sh | 1132 | asserting | - | - | F24 |
| LINK4 | qa_touch.sh | 1133 | asserting | - | - | - |
| LINK5 | qa_touch.sh | 1134 | asserting | - | - | F24 |
| LINK6 | qa_touch.sh | 1135 | asserting | - | - | - |
| LINK7 | qa_touch.sh | 1138 | asserting | - | - | F24 |
| LINK8 | qa_touch.sh | 1071 | asserting | - | - | F24 |
| LINK9 | qa_touch.sh | 1077 | asserting | - | - | F24 |
| LS-SHOWN | term_pane_facts.sh | 240 | asserting | - | - | F06 |
| LSP-BEHIND | problems_rows.sh | 301 | manual | lsp-behind-version.patch | - | F14 |
| LSP-BEHIND | problems_rows.sh | 313 | manual | lsp-behind-version.patch | BEHCRC | F14 |
| LSP-BEHIND | problems_rows.sh | 315 | manual | lsp-behind-version.patch | BEHCRC | F14 |
| LSP-BEHIND | problems_rows.sh | 317 | manual | lsp-behind-version.patch | BEHCOUNT | F14 |
| LSP-BEHIND | problems_rows.sh | 322 | asserting | lsp-behind-version.patch | BEHCOUNT (proximity) | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 338 | manual | lsp-sync-throws.patch | BEHCOUNT (proximity) | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 343 | manual | lsp-sync-throws.patch | SYNCRC | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 349 | manual | lsp-sync-throws.patch | SYNCRC | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 351 | manual | lsp-sync-throws.patch | SYNCRC (proximity) | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 369 | manual | lsp-sync-throws.patch | PUSHCRC | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 371 | manual | lsp-sync-throws.patch | PUSHB | F14 |
| LSP-BEHIND-SYNC | problems_rows.sh | 376 | asserting | lsp-sync-throws.patch | PUSHB (proximity) | F14 |
| LSP-STALE-REFUSE | lsp_rename_cross_rows.sh | 987 | asserting | lsp-answer-window.patch | C0 (proximity) | F14 |
| LSP-STALE-REFUSE | lsp_rename_cross_rows.sh | 995 | asserting | lsp-answer-window.patch | - | F14 |
| LSP-STALE-REFUSE | lsp_rename_cross_rows.sh | 1003 | asserting | lsp-answer-window.patch | - | F14 |
| LSP-STALE-REFUSE | lsp_rename_cross_rows.sh | 1020 | manual | - | SAYRC | F14 |
| LSP-STALE-REFUSE | lsp_rename_cross_rows.sh | 1034 | asserting | lsp-answer-window.patch | OKALL | F14 |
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
| MB1 | qa_touch.sh | 933 | asserting | - | LB (proximity) | UX1 |
| MB2 | qa_touch.sh | 941 | asserting | - | - | UX1 |
| MB3-CLOSE | qa_touch.sh | 955 | asserting | - | - | F06 |
| MB3-OPEN | qa_touch.sh | 950 | asserting | - | - | F06 |
| MC-SCROLL | fold_mc_rows.sh | 280 | asserting | - | - | R13 |
| MD-COPY-HTML | md_link_rows.sh | 180 | asserting | - | - | F14c |
| MD-COPY-HTML | md_link_rows.sh | 183 | manual | - | - | F14c |
| MD-EXPORT-HTML | md_link_rows.sh | 235 | asserting | - | LKB (proximity) | F14c |
| MD-EXPORT-HTML | md_link_rows.sh | 238 | manual | - | LKB (proximity) | F14c |
| MD-EXPORT-HTML-ASK | md_link_rows.sh | 250 | asserting | - | - | F14c |
| MD-EXPORT-HTML-ASK | md_link_rows.sh | 254 | manual | - | - | F14c |
| MD-IMG-CONTROL | md_image_rows.sh | 222 | asserting | - | - | F16 |
| MD-IMG-DRAWN | md_image_rows.sh | 226 | asserting | - | - | F16 |
| MD-IMG-EDITOR-TEXT | md_image_rows.sh | 240 | asserting | - | - | F16 |
| MD-IMG-ESC | md_image_rows.sh | 294 | asserting | - | - | F16 |
| MD-IMG-FIXTURE | md_image_rows.sh | 161 | asserting | - | MD_B | F16 |
| MD-IMG-MISSING | md_image_rows.sh | 284 | asserting | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 247 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 249 | manual | - | - | F16 |
| MD-IMG-PERCENT | md_image_rows.sh | 271 | asserting | - | - | F16 |
| MD-INSERT-TOC | md_link_rows.sh | 193 | asserting | - | - | F14c |
| MD-INSERT-TOC | md_link_rows.sh | 196 | manual | - | - | F14c |
| MD-LINK-CHECK | md_link_rows.sh | 219 | asserting | - | - | F14c |
| MD-LINK-CHECK | md_link_rows.sh | 222 | manual | - | LKB (proximity) | F14c |
| MD-LINK-CONTROL | md_link_rows.sh | 125 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-CONTROL | md_link_rows.sh | 139 | asserting | - | REFUSED (proximity) | F16 |
| MD-LINK-FIXTURE | md_link_rows.sh | 79 | manual | - | - | F16 |
| MD-LINK-FIXTURE | md_link_rows.sh | 81 | asserting | - | - | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 126 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-OPENS | md_link_rows.sh | 147 | asserting | - | - | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 117 | manual | - | PICK_SINCE (proximity) | F16 |
| MD-LINK-PICKER | md_link_rows.sh | 119 | asserting | - | REFUSED | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 127 | manual | - | REFUSED (proximity) | F16 |
| MD-LINK-UNSUPPORTED | md_link_rows.sh | 154 | asserting | - | - | F16 |
| MD-LINKCHECK | md_linkcheck_rows.sh | 158 | manual | - | - | F16 |
| MD-LINKCHECK | md_linkcheck_rows.sh | 163 | manual | - | - | F16 |
| MD-LINKCHECK | md_linkcheck_rows.sh | 174 | manual | - | - | F16 |
| MD-LINKCHECK | md_linkcheck_rows.sh | 177 | asserting | - | - | F16 |
| MD-LINKCHECK-CTL | md_linkcheck_rows.sh | 187 | manual | - | - | F16 |
| MD-LINKCHECK-CTL | md_linkcheck_rows.sh | 193 | manual | - | - | F16 |
| MD-LINKCHECK-CTL | md_linkcheck_rows.sh | 196 | control | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 138 | manual | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 156 | manual | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 158 | manual | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 164 | manual | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 173 | manual | - | - | F16 |
| MD-RENAME | md_rename_rows.sh | 175 | asserting | - | - | F16 |
| MD-RENAME-CTL | md_rename_rows.sh | 187 | manual | - | - | F16 |
| MD-RENAME-CTL | md_rename_rows.sh | 193 | manual | - | - | F16 |
| MD-RENAME-CTL | md_rename_rows.sh | 218 | manual | - | - | F16 |
| MD-RENAME-CTL | md_rename_rows.sh | 220 | control | - | - | F16 |
| MD-RENAME-HEADING | md_link_rows.sh | 208 | asserting | - | - | F14c |
| MD-RENAME-HEADING | md_link_rows.sh | 211 | manual | - | - | F14c |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 277 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 283 | asserting | - | - | F15 |
| MD-SNIPPET-CONTROL | md_snippet_rows.sh | 286 | manual | - | - | F15 |
| MD-SNIPPET-EDITOR-TEXT | md_snippet_rows.sh | 238 | asserting | - | - | F15 |
| MD-SNIPPET-EXT | md_snippet_rows.sh | 575 | asserting | - | - | F15 |
| MD-SNIPPET-EXT | md_snippet_rows.sh | 577 | manual | - | - | F15 |
| MD-SNIPPET-EXT | md_snippet_rows.sh | 579 | asserting | - | - | F15 |
| MD-SNIPPET-FIXTURE | md_snippet_rows.sh | 171 | asserting | - | DEV | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 254 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 262 | asserting | - | - | F15 |
| MD-SNIPPET-KT | md_snippet_rows.sh | 265 | manual | - | - | F15 |
| MD-SNIPPET-OPEN | md_snippet_rows.sh | 227 | asserting | - | - | F15 |
| MD-SNIPPET-PACKS | md_snippet_rows.sh | 513 | asserting | - | - | F15 |
| MD-SNIPPET-PACKS | md_snippet_rows.sh | 515 | manual | - | - | F15 |
| MD-SNIPPET-PACKS | md_snippet_rows.sh | 517 | asserting | - | - | F15 |
| MD-SNIPPET-PACKS-POPUP | md_snippet_rows.sh | 590 | manual | - | - | F15 |
| MD-SNIPPET-PACKS-POPUP | md_snippet_rows.sh | 602 | asserting | - | - | F15 |
| MD-SNIPPET-PACKS-POPUP | md_snippet_rows.sh | 616 | manual | - | - | F15 |
| MD-SNIPPET-PACKS-POPUP | md_snippet_rows.sh | 618 | asserting | - | - | F15 |
| MD-SNIPPET-PACKS-POPUP | md_snippet_rows.sh | 620 | asserting | - | - | F15 |
| MD-SNIPPET-PICKER | md_snippet_rows.sh | 199 | asserting | - | REFUSED | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 299 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 306 | asserting | - | - | F15 |
| MD-SNIPPET-TABSTOP | md_snippet_rows.sh | 309 | manual | - | - | F15 |
| MD-SNIPPET-TABWALK | md_snippet_rows.sh | 323 | asserting | - | - | F15 |
| MD-SNIPPET-TABWALK | md_snippet_rows.sh | 346 | asserting | - | N5 | F15 |
| MD-SNIPPET-TABWALK | md_snippet_rows.sh | 349 | manual | - | N5 (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 395 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 400 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 411 | asserting | - | - | F15 |
| MD-SNIPPET-WORD | md_snippet_rows.sh | 413 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 422 | manual | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 427 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 438 | control | - | - | F15 |
| MD-SNIPPET-WORD-CTRL | md_snippet_rows.sh | 440 | manual | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 367 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 378 | asserting | - | - | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 380 | asserting | - | PY_ITEMS | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 382 | asserting | - | PY_ITEMS (proximity) | F15 |
| MD-SNIPPET-WORD-PY | md_snippet_rows.sh | 386 | manual | - | PY_ITEMS (proximity) | F15 |
| MD-TASK-BOX | md_task_rows.sh | 183 | manual | - | - | F16 |
| MD-TASK-BOX | md_task_rows.sh | 185 | asserting | - | - | F16 |
| MD-TASK-EDITOR-TEXT | md_task_rows.sh | 143 | asserting | - | - | F16 |
| MD-TASK-FIXTURE | md_task_rows.sh | 101 | asserting | - | DEV_MD | F16 |
| MD-TASK-NEST | md_task_rows.sh | 193 | manual | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 197 | asserting | - | - | F16 |
| MD-TASK-NEST | md_task_rows.sh | 200 | asserting | - | - | F16 |
| MD-TASK-OPEN | md_task_rows.sh | 156 | asserting | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 228 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 230 | manual | - | - | F16 |
| MD-TASK-TICK | md_task_rows.sh | 232 | asserting | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 220 | manual | - | - | F16 |
| MD-TASK-TICK-PANE | md_task_rows.sh | 222 | asserting | - | - | F16 |
| MD-TOC | md_toc_rows.sh | 153 | manual | - | - | F16 |
| MD-TOC | md_toc_rows.sh | 159 | manual | - | - | F16 |
| MD-TOC | md_toc_rows.sh | 176 | manual | - | - | F16 |
| MD-TOC | md_toc_rows.sh | 184 | asserting | - | - | F16 |
| MD-TOC-CTL | md_toc_rows.sh | 128 | manual | - | - | F16 |
| MD-TOC-CTL | md_toc_rows.sh | 133 | manual | - | - | F16 |
| MD-TOC-CTL | md_toc_rows.sh | 140 | manual | - | - | F16 |
| MD-TOC-CTL | md_toc_rows.sh | 142 | control | - | - | F16 |
| MULTI-BACKSPACE-CLUSTER | arabic_ime_rows.sh | 558 | manual | - | - | F14d |
| MULTI-BACKSPACE-CLUSTER | arabic_ime_rows.sh | 560 | asserting | - | - | F14d |
| MULTI-BACKSPACE-CLUSTER | arabic_ime_rows.sh | 564 | manual | - | - | F14d |
| MULTI-RTL-CONTINUATION | arabic_ime_rows.sh | 520 | asserting | - | ALLRC (proximity) | F14e |
| MULTI-RTL-CONTINUATION | arabic_ime_rows.sh | 522 | manual | - | ALLRC | F14e |
| MULTI-RTL-CONTINUATION | arabic_ime_rows.sh | 524 | manual | - | ALLRC | F14e |
| MULTI-RTL-CONTINUATION | arabic_ime_rows.sh | 526 | asserting | - | ALLRC (proximity) | F14e |
| NAV1 | qa_touch.sh | 971 | manual | - | P2 | - |
| NAV1 | qa_touch.sh | 973 | asserting | - | P3 | - |
| NAV2 | qa_touch.sh | 1004 | asserting | - | - | - |
| NAV2 | qa_touch.sh | 1006 | manual | - | NAV2NODES | - |
| NAV2 | qa_touch.sh | 1008 | asserting | - | NAV2NODES (proximity) | - |
| NAV2 | qa_touch.sh | 1011 | manual | - | NAV2NODES (proximity) | - |
| NAV3 | qa_touch.sh | 1021 | asserting | - | NAV2NODES (proximity) | - |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 642 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 660 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 663 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 666 | manual | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 670 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 673 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 677 | asserting | - | - | R11 |
| PALETTE-COMMIT-ROW | r11a_hunk_rows.sh | 693 | manual | - | - | R11 |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 609 | asserting | - | - | R11 |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 610 | asserting | - | - | R11 |
| PALETTE-ENTRY | r11a_hunk_rows.sh | 611 | manual | - | - | R11 |
| PALETTE-REACH | palette_reach_rows.sh | 51 | manual | - | - | F08 |
| PALETTE-REACH | palette_reach_rows.sh | 57 | manual | - | - | F08 |
| PALETTE-REACH | palette_reach_rows.sh | 105 | manual | - | - | F08 |
| PALETTE-REACH | palette_reach_rows.sh | 109 | asserting | - | - | F08 |
| PALETTE-REACH | palette_reach_rows.sh | 112 | asserting | - | - | F08 |
| PALETTE-REACH | palette_reach_rows.sh | 115 | asserting | - | - | F08 |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 622 | asserting | - | - | R11 |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 623 | asserting | - | - | R11 |
| PALETTE-ROUTE | r11a_hunk_rows.sh | 624 | manual | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 633 | asserting | - | - | R11 |
| PALETTE-STAGE | r11a_hunk_rows.sh | 691 | manual | - | - | R11 |
| PALRAIL-CTRL | pal_rail_rows.sh | 184 | control | - | S1 | - |
| PALRAIL-ESC | pal_rail_rows.sh | 215 | manual | - | - | - |
| PALRAIL-ESC | pal_rail_rows.sh | 226 | asserting | - | S1 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 256 | manual | - | W0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 258 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 262 | asserting | - | N0 | - |
| PALRAIL-IME411 | pal_rail_rows.sh | 265 | asserting | - | N0 | - |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 476 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 499 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 502 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 505 | manual | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 509 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 512 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 516 | asserting | - | - | R11 |
| PANEL-COMMIT-ROW | r11a_hunk_rows.sh | 531 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 417 | asserting | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 426 | manual | - | - | R11 |
| PANEL-ENTRY | r11a_hunk_rows.sh | 430 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 419 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 421 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 423 | asserting | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 427 | manual | - | - | R11 |
| PANEL-ROUTE | r11a_hunk_rows.sh | 431 | manual | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 446 | asserting | - | - | R11 |
| PANEL-STAGE | r11a_hunk_rows.sh | 450 | manual | - | - | R11 |
| PARSE-NOTICE | parse_notice_rows.sh | 227 | manual | - | - | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 238 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 250 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE | parse_notice_rows.sh | 265 | asserting | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 228 | manual | - | - | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 239 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 251 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 273 | manual | - | TABFO (proximity) | F14 |
| PARSE-NOTICE-CTRL | parse_notice_rows.sh | 293 | control | - | TABFO (proximity) | F14 |
| PERSIST-KILL-KIND | persist_rows.sh | 296 | manual | - | - | F20 |
| PERSIST-KILL-KIND | persist_rows.sh | 312 | asserting | - | - | F20 |
| PERSIST-REOPEN | persist_rows.sh | 344 | asserting | - | LSP_N | F20 |
| PERSIST-UNSAVED | persist_rows.sh | 376 | asserting | - | - | F20 |
| PICKER-CANCEL-RELEASE | picker_guard_rows.sh | 98 | asserting | - | - | F03 |
| PICKER-FILE-CANCEL-RELEASE | picker_guard_rows.sh | 113 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 76 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 82 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 84 | asserting | - | - | F03 |
| PICKER-ONE-LAUNCH | picker_guard_rows.sh | 87 | asserting | - | - | F03 |
| PICKER-RESTORE-STRANDED | picker_guard_rows.sh | 151 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 101 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 118 | manual | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 120 | asserting | - | - | F03 |
| PICKER-URI-ENTER | picker_initial_uri_probe.sh | 124 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 92 | manual | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 97 | asserting | - | - | F03 |
| PICKER-URI-OPEN | picker_initial_uri_probe.sh | 99 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 100 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 107 | manual | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 114 | asserting | - | - | F03 |
| PICKER-URI-USE | picker_initial_uri_probe.sh | 123 | manual | - | - | F03 |
| PREREQ-SSH | run_f01_f22.sh | 1644 | asserting | - | - | - |
| PROBLEM-NEXT | problems_rows.sh | 241 | manual | - | - | F11 |
| PROBLEM-NEXT | problems_rows.sh | 253 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 265 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT | problems_rows.sh | 287 | asserting | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 242 | manual | - | - | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 254 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 266 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NEXT-WRAP | problems_rows.sh | 401 | asserting | lsp-sync-throws.patch | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 243 | manual | - | - | F11 |
| PROBLEM-NONE | problems_rows.sh | 255 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 267 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 411 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 420 | manual | - | TABFO (proximity) | F11 |
| PROBLEM-NONE | problems_rows.sh | 433 | asserting | - | TABFO (proximity) | F11 |
| PTY0 | pty_rows.sh | 222 | asserting | - | - | F06 |
| PTY0a | pty_rows.sh | 263 | manual | - | T0GOK | F06 |
| PTY0a-hw | pty_rows.sh | 266 | manual | - | T0GOK | F06 |
| PTY0b | pty_rows.sh | 283 | asserting | - | T0GOK (proximity) | F06 |
| PTY0b | pty_rows.sh | 285 | manual | - | - | F06 |
| PTY0f | pty_rows.sh | 239 | asserting | - | HN | F06 |
| PTY0g | pty_rows.sh | 259 | asserting | - | T0GOK | F06 |
| PTY1 | pty_rows.sh | 291 | asserting | - | - | F06 |
| PTY1 | pty_rows.sh | 292 | manual | - | - | F06 |
| PTY10 | pty_rows.sh | 377 | manual | - | - | F06 |
| PTY11-CLOSE | pty_rows.sh | 384 | asserting | - | - | F06 |
| PTY11-REOPEN | pty_rows.sh | 387 | asserting | - | - | F06 |
| PTY12-EXPLORER | pty_rows.sh | 484 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 436 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 438 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 440 | manual | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 442 | asserting | - | - | F06 |
| PTY12-GIT | pty_rows.sh | 467 | manual | - | - | F06 |
| PTY12-KEEP | pty_rows.sh | 488 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 420 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 422 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 424 | manual | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 426 | asserting | - | - | F06 |
| PTY12-PALETTE | pty_rows.sh | 466 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 454 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 456 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 458 | manual | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 460 | asserting | - | - | F06 |
| PTY12-SETTINGS | pty_rows.sh | 468 | manual | - | - | F06 |
| PTY2 | pty_rows.sh | 299 | asserting | - | - | F06 |
| PTY2 | pty_rows.sh | 300 | manual | - | - | F06 |
| PTY5 | pty_rows.sh | 320 | asserting | - | - | F06 |
| PTY5 | pty_rows.sh | 321 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 333 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 336 | asserting | - | - | F06 |
| PTY6 | pty_rows.sh | 337 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 339 | manual | - | - | F06 |
| PTY6 | pty_rows.sh | 341 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 364 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 366 | asserting | - | - | F06 |
| PTY8 | pty_rows.sh | 368 | manual | - | - | F06 |
| PTY8 | pty_rows.sh | 370 | manual | - | - | F06 |
| PTY9 | pty_rows.sh | 376 | asserting | - | - | F06 |
| PY-DOCSTRING | python_tools_rows.sh | 262 | manual | - | REASON (proximity) | F05 |
| PY-DOCSTRING | python_tools_rows.sh | 268 | manual | - | REASON (proximity) | F05 |
| PY-DOCSTRING | python_tools_rows.sh | 278 | manual | - | - | F05 |
| PY-DOCSTRING | python_tools_rows.sh | 282 | asserting | - | - | F05 |
| PY-DOCSTRING-CTL | python_tools_rows.sh | 217 | manual | - | - | F05 |
| PY-DOCSTRING-CTL | python_tools_rows.sh | 223 | manual | - | - | F05 |
| PY-DOCSTRING-CTL | python_tools_rows.sh | 249 | manual | - | - | F05 |
| PY-DOCSTRING-CTL | python_tools_rows.sh | 251 | control | - | - | F05 |
| PY-FORMAT-ON-SAVE | python_lsp_rows.sh | 742 | asserting | - | - | F14b |
| PY-FORMAT-ON-SAVE | python_lsp_rows.sh | 746 | asserting | - | - | F14b |
| PY-FORMAT-SAVE | python_tools_rows.sh | 181 | manual | - | - | F19 |
| PY-FORMAT-SAVE | python_tools_rows.sh | 185 | manual | - | - | F19 |
| PY-FORMAT-SAVE | python_tools_rows.sh | 192 | manual | - | - | F19 |
| PY-FORMAT-SAVE | python_tools_rows.sh | 206 | asserting | - | - | F19 |
| PY-FORMAT-SAVE-CTL | python_tools_rows.sh | 156 | manual | - | - | F19 |
| PY-FORMAT-SAVE-CTL | python_tools_rows.sh | 160 | manual | - | - | F19 |
| PY-FORMAT-SAVE-CTL | python_tools_rows.sh | 167 | manual | - | - | F19 |
| PY-FORMAT-SAVE-CTL | python_tools_rows.sh | 169 | control | - | - | F19 |
| PY-INSERT-DOCSTRING | python_lsp_rows.sh | 707 | asserting | - | - | F14b |
| PY-INSERT-DOCSTRING | python_lsp_rows.sh | 710 | asserting | - | - | F14b |
| PY-INSERT-DOCSTRING | python_lsp_rows.sh | 713 | asserting | - | - | F14b |
| PY-ORGANIZE-IMPORTS | python_lsp_rows.sh | 688 | asserting | - | - | F14b |
| PY-ORGANIZE-IMPORTS | python_lsp_rows.sh | 691 | asserting | - | - | F14b |
| PY-ORGANIZE-IMPORTS | python_lsp_rows.sh | 694 | asserting | - | - | F14b |
| PY-RUN-NEAREST-TEST | python_lsp_rows.sh | 723 | asserting | - | - | F14b |
| PY-RUN-NEAREST-TEST | python_lsp_rows.sh | 726 | asserting | - | - | F14b |
| PY-RUN-NEAREST-TEST | python_lsp_rows.sh | 729 | asserting | - | - | F14b |
| PY0 | python_lsp_rows.sh | 475 | asserting | - | - | - |
| PY1 | python_lsp_rows.sh | 484 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 501 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 504 | asserting | - | - | - |
| PY2 | python_lsp_rows.sh | 507 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 545 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 548 | asserting | - | - | - |
| PY2N | python_lsp_rows.sh | 552 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 572 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 575 | asserting | - | - | - |
| PY3 | python_lsp_rows.sh | 578 | asserting | - | - | - |
| PY4 | python_lsp_rows.sh | 589 | asserting | - | - | - |
| PY4C | python_lsp_rows.sh | 600 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 612 | asserting | - | - | - |
| PY5 | python_lsp_rows.sh | 615 | asserting | - | - | - |
| PY6 | python_lsp_rows.sh | 626 | asserting | - | - | - |
| PY6C | python_lsp_rows.sh | 643 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 150 | asserting | - | - | - |
| PY6C | python_lsp_selftest.sh | 154 | asserting | - | - | - |
| PY7 | python_lsp_rows.sh | 652 | asserting | - | - | - |
| PYCTL | python_lsp_rows.sh | 756 | control | - | LSP_OFF | - |
| QP1 | qa_touch.sh | 1146 | asserting | - | - | F03 |
| R-ARM | qa_release.sh | 107 | asserting | - | - | R21 |
| R-ARM1 | qa_release.sh | 100 | asserting | - | - | R21 |
| R-ARM1b | qa_release.sh | 101 | asserting | - | - | R21 |
| R-ARM2 | qa_release.sh | 103 | asserting | - | - | R21 |
| R-ENC | restore_enc_rows.sh | 313 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 315 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 317 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 338 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 340 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 342 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 344 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 352 | manual | - | - | F19 |
| R-ENC | restore_enc_rows.sh | 354 | asserting | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 514 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 519 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 525 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 528 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 547 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 550 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 553 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 556 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 607 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 609 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 614 | manual | - | - | F19 |
| R-ENC-16LE-BOM-AFTER-RESTORE | restore_enc_rows.sh | 616 | asserting | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 446 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 449 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 452 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 455 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 458 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 461 | asserting | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 464 | manual | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 467 | asserting | - | - | F19 |
| R-ENC-16LE-FILE-GONE | restore_enc_rows.sh | 471 | manual | - | - | F19 |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 398 | manual | - | - | F19 |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 407 | manual | - | - | F19 |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 410 | manual | - | - | F19 |
| R-ENC-16LE-OPEN | restore_enc_rows.sh | 413 | asserting | - | - | F19 |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 483 | manual | - | - | F19 |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 490 | asserting | - | - | F19 |
| R-ENC-16LE-STATUS | restore_enc_rows.sh | 493 | manual | - | - | F19 |
| R-ENC-STATUS | restore_enc_rows.sh | 369 | manual | - | RS | F19 |
| R-ENC-STATUS | restore_enc_rows.sh | 371 | manual | - | RS (proximity) | F19 |
| R-ENC-STATUS | restore_enc_rows.sh | 373 | asserting | - | RS (proximity) | F19 |
| R-FRESH | qa_release.sh | 57 | asserting | - | FRESH_OK | R21 |
| R-FRESH | qa_release.sh | 62 | asserting | - | FRESH_OK (proximity) | R21 |
| R-REL1 | qa_release.sh | 91 | asserting | - | - | R21 |
| R-REL1 | qa_release.sh | 95 | asserting | - | - | R21 |
| R-REL2 | qa_release.sh | 92 | asserting | - | - | R21 |
| R-REL3 | qa_release.sh | 93 | asserting | - | - | R21 |
| R-UPG1 | qa_release.sh | 80 | asserting | - | FRESH_OK (proximity) | R21 |
| R-UPG1 | qa_release.sh | 84 | asserting | - | - | R21 |
| R-UPG1 | qa_release.sh | 86 | asserting | - | - | R21 |
| R-UPG2 | qa_release.sh | 81 | asserting | - | FRESH_OK (proximity) | R21 |
| R-UPG3 | qa_release.sh | 82 | asserting | - | - | R21 |
| R01-SAF-12MB | run_f01_f22.sh | 1616 | asserting | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1622 | manual | - | - | R01a |
| R01-SAF-12MB-TEXT | run_f01_f22.sh | 1624 | manual | - | - | R01a |
| R01-SAF-2MB | run_f01_f22.sh | 1594 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1529 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1531 | asserting | - | - | R01a |
| R01-SAF-OPEN | run_f01_f22.sh | 1533 | manual | - | - | R01a |
| R01B-FIND | run_f01_f22.sh | 2163 | manual | - | FBF (proximity) | R01b |
| R01B-FIND | run_f01_f22.sh | 2165 | asserting | - | VFLN | R01b |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2094 | manual | - | - | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2118 | manual | - | ANRC0 | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2126 | manual | - | ANRC0 (proximity) | - |
| R01B-FIND-ANSWER | run_f01_f22.sh | 2128 | asserting | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2095 | manual | - | - | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2121 | manual | - | ANRC0 | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2141 | manual | - | ANRC0 (proximity) | - |
| R01B-FIND-FLOOR | run_f01_f22.sh | 2143 | asserting | - | FBF | - |
| R01B-GOTO | run_f01_f22.sh | 2021 | manual | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2023 | asserting | - | - | R01b |
| R01B-GOTO | run_f01_f22.sh | 2025 | manual | - | - | R01b |
| R01B-MODE | run_f01_f22.sh | 2030 | asserting | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2209 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2211 | manual | - | - | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2213 | manual | - | RO1 | R01b |
| R01B-REFUSED | run_f01_f22.sh | 2215 | asserting | - | RFCH | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2068 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2070 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2072 | manual | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2074 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-SCROLL | run_f01_f22.sh | 2076 | asserting | - | SC_MARK (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2175 | manual | - | VFLN (proximity) | R01b |
| R01B-TAIL | run_f01_f22.sh | 2177 | asserting | - | VFLN (proximity) | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2035 | manual | - | - | R01b |
| R01B-TRUNC | run_f01_f22.sh | 2037 | asserting | - | - | R01b |
| R01a | run_f01_f22.sh | 1657 | asserting | - | - | - |
| R03-DELOPEN | r03_tab_rows.sh | 285 | asserting | - | - | F01 |
| R03-DELOPEN-SAY | r03_tab_rows.sh | 293 | asserting | - | - | F01 |
| R03-EXPAND | r03_tab_rows.sh | 250 | asserting | - | - | F03 |
| R03-OPEN | r03_tab_rows.sh | 225 | manual | - | - | R03 |
| R03-TABRENAME | r03_tab_rows.sh | 239 | asserting | - | - | F01 |
| R04 | run_f01_f22.sh | 1688 | asserting | - | - | - |
| R05-CLOSE | run_f01_f22.sh | 1240 | asserting | - | - | R05 |
| R05-COPYMODE | run_f01_f22.sh | 1238 | asserting | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1258 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1260 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1280 | control | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1282 | manual | - | - | R05 |
| R05-CTRLC | run_f01_f22.sh | 1284 | control | - | - | R05 |
| R05-SECOND | run_f01_f22.sh | 1234 | asserting | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 108 | manual | - | - | R05 |
| R05-SEL | r05_copy_rows.sh | 118 | asserting | - | - | R05 |
| R05-SWITCH | run_f01_f22.sh | 1236 | asserting | - | - | R05 |
| R06-CARET | caret_rows.sh | 1279 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1282 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1285 | manual | - | EP (proximity) | R06 |
| R06-CARET | caret_rows.sh | 1312 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1039 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1065 | manual | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1067 | asserting | - | - | R06 |
| R06-CARET-PANES | caret_rows.sh | 1069 | asserting | - | - | R06 |
| R06-CARET-PANES-CTL | caret_rows.sh | 1072 | control | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1096 | manual | - | - | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1098 | asserting | - | TC1 | R06 |
| R06-CLOSE-PANE | caret_rows.sh | 1100 | asserting | - | TC1 | R06 |
| R06-CURSOR | caret_rows.sh | 1008 | manual | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 1015 | asserting | - | - | R06 |
| R06-CURSOR | caret_rows.sh | 1017 | asserting | - | - | R06 |
| R06-CURSOR-CTL | caret_rows.sh | 1019 | control | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 175 | manual | - | - | R06 |
| R06-FOCUS | r06_focus_rows.sh | 178 | asserting | - | - | R06 |
| R06-RESET-CTL | caret_rows.sh | 980 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-ROTATE | caret_rows.sh | 1125 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1127 | manual | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1129 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1131 | asserting | - | - | R06 |
| R06-ROTATE | caret_rows.sh | 1133 | asserting | - | - | R06 |
| R06-ROTATE-CTL | caret_rows.sh | 1135 | control | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 963 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 965 | manual | - | - | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 967 | manual | - | EDZ | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 969 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 971 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 973 | manual | - | EDZ (proximity) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 975 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR | caret_rows.sh | 977 | asserting | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-CTL | caret_rows.sh | 979 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1220 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1222 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1224 | manual | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1226 | asserting | - | - | R06 |
| R06-SPLIT-MIRROR-TAB | run_f01_f22.sh | 1228 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1165 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1180 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1182 | manual | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1184 | asserting | - | - | R06 |
| R06-TERMINAL | caret_rows.sh | 1190 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1143 | manual | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1145 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1147 | asserting | - | - | R06 |
| R06-TOGGLE-RAPID | caret_rows.sh | 1149 | asserting | - | - | R06 |
| R06-TYPE-AFTER-CLOSE | caret_rows.sh | 1335 | asserting | - | - | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1280 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1283 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1286 | manual | - | EP (proximity) | R06 |
| R06-TYPE-AFTER-TOGGLE | caret_rows.sh | 1307 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1325 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1327 | manual | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1329 | asserting | - | - | R06 |
| R06-TYPE-LEFT | caret_rows.sh | 1331 | asserting | - | - | R06 |
| R06-TYPE-PANE-CTL | caret_rows.sh | 1333 | control | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1315 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1317 | manual | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1319 | asserting | - | - | R06 |
| R06-TYPE-RIGHT | caret_rows.sh | 1321 | asserting | - | - | R06 |
| R06-TYPED-CTL | caret_rows.sh | 981 | control | - | EDZ (proximity; the row reads ANRROW) | R06 |
| R06-UNDO | caret_rows.sh | 1083 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1085 | manual | - | - | R06 |
| R06-UNDO | caret_rows.sh | 1087 | asserting | - | - | R06 |
| R06-UNDO-CTL | caret_rows.sh | 1089 | control | - | - | R06 |
| R07-BACKSPACE | r07_rows.sh | 91 | asserting | - | - | R07 |
| R07-CTRL-D | r07_rows.sh | 101 | control | - | - | R07 |
| R07-CTRL-D-UNDO | r07_rows.sh | 103 | control | - | - | R07 |
| R07-ESC | r07_rows.sh | 98 | asserting | - | - | R07 |
| R07-MULTI-TYPE | r07_rows.sh | 86 | asserting | - | - | R07 |
| R07-MULTI-UNDO | r07_rows.sh | 88 | asserting | - | - | R07 |
| R08-CTRLK-SHELL | run_f01_f22.sh | 2431 | control | - | - | R08 |
| R08-KEYBINDINGS | run_f01_f22.sh | 2435 | asserting | - | - | R08 |
| R08-KEYBINDINGS-PRE | run_f01_f22.sh | 2440 | asserting | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2462 | manual | - | - | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2464 | asserting | - | R8NB | R08 |
| R08-REMOVE-DEFAULT | run_f01_f22.sh | 2467 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2486 | manual | - | R8NB (proximity) | R08 |
| R08-RESTORED | run_f01_f22.sh | 2488 | asserting | - | R8RB | R08 |
| R08-RESTORED | run_f01_f22.sh | 2491 | manual | - | R8RB (proximity) | R08 |
| R08-USER-BINDING | run_f01_f22.sh | 2442 | asserting | - | - | R08 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 121 | manual | - | - | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 215 | manual | - | A0 (proximity) | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 222 | manual | - | A0 (proximity) | R09 |
| R09-BYTES-CRLF | replace_bytes_rows.sh | 227 | asserting | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 124 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 286 | manual | - | - | R09 |
| R09-CASE | replace_bytes_rows.sh | 290 | asserting | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 123 | manual | - | - | R09 |
| R09-MULTI | replace_bytes_rows.sh | 263 | asserting | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 122 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 245 | manual | - | - | R09 |
| R09-NOMATCH | replace_bytes_rows.sh | 248 | asserting | - | - | R09 |
| R09-REPLACE | run_f01_f22.sh | 2422 | asserting | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 127 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 420 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 427 | manual | - | - | R09 |
| R09-REPLACE-AGAIN | replace_bytes_rows.sh | 428 | asserting | - | B0 | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 128 | manual | - | - | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 195 | manual | - | C2 (proximity) | R09 |
| R09-REPLACE-AGAIN-CONTROL | replace_bytes_rows.sh | 197 | asserting | - | A0 | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 125 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 160 | manual | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL | replace_bytes_rows.sh | 161 | asserting | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 126 | manual | - | - | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 176 | manual | - | C0 (proximity) | R09 |
| R09-REPLACE-FROM-SEL-CONTROL | replace_bytes_rows.sh | 177 | asserting | - | C2 | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 129 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 369 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 376 | manual | - | - | R09 |
| R09-SKIP-NAMED | replace_bytes_rows.sh | 380 | asserting | - | K0 | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 130 | manual | - | - | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 388 | manual | - | K0 (proximity) | R09 |
| R09-SKIP-NAMED-CONTROL | replace_bytes_rows.sh | 390 | asserting | - | K0 (proximity) | R09 |
| R09-UNDO | run_f01_f22.sh | 2424 | asserting | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 131 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 313 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 327 | manual | - | - | R09 |
| R09-UNDO-STACK | replace_bytes_rows.sh | 328 | asserting | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 132 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 314 | manual | - | - | R09 |
| R09-UNDO-STACK-CONTROL | replace_bytes_rows.sh | 338 | asserting | - | - | R09 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 688 | control | - | - | R11 |
| R11A-CTL-PALETTE | r11a_hunk_rows.sh | 697 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 480 | manual | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 526 | control | - | - | R11 |
| R11A-CTL-PANEL | r11a_hunk_rows.sh | 535 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 562 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 578 | manual | - | - | R11 |
| R11A-DISCARD | r11a_hunk_rows.sh | 585 | asserting | - | - | R11 |
| R11A-KEY | r11a_hunk_rows.sh | 251 | asserting | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 315 | control | - | - | R11 |
| R11A-NEW-CTL | r11a_newfile_rows.sh | 319 | manual | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 294 | asserting | - | - | R11 |
| R11A-NEW-DISCARD | r11a_newfile_rows.sh | 299 | manual | - | - | R11 |
| R11A-NEW-KEY | r11a_newfile_rows.sh | 164 | asserting | - | - | R11 |
| R11A-NEW-LIST | r11a_newfile_rows.sh | 282 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 266 | asserting | - | - | R11 |
| R11A-NEW-REOPEN | r11a_newfile_rows.sh | 270 | manual | - | - | R11 |
| R11A-NEW-SSH | r11a_newfile_rows.sh | 167 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 251 | asserting | - | - | R11 |
| R11A-NEW-STAGE | r11a_newfile_rows.sh | 255 | manual | - | - | R11 |
| R11A-NEW-START | r11a_newfile_rows.sh | 159 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 644 | manual | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 685 | asserting | - | - | R11 |
| R11A-PALETTE | r11a_hunk_rows.sh | 695 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 478 | manual | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 524 | asserting | - | - | R11 |
| R11A-PANEL | r11a_hunk_rows.sh | 533 | manual | - | - | R11 |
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
| R11A-REMOTE | r11a_hunk_rows.sh | 309 | manual | - | - | R11 |
| R11A-REMOTE | r11a_hunk_rows.sh | 333 | manual | - | - | R11 |
| R11A-REMOTE | r11a_hunk_rows.sh | 336 | asserting | - | - | R11 |
| R11A-REMOTE | r11a_hunk_rows.sh | 350 | manual | - | - | R11 |
| R11A-REMOTE | r11a_hunk_rows.sh | 353 | manual | - | - | R11 |
| R11A-REMOTE | r11a_hunk_rows.sh | 371 | asserting | - | - | R11 |
| R11A-SSH | r11a_hunk_rows.sh | 256 | asserting | - | - | R11 |
| R12-COMP | r12_rows.sh | 458 | asserting | - | F1 (proximity) | R12 |
| R12-DEF | r12_rows.sh | 407 | asserting | - | - | R12 |
| R12-DIAG | r12_rows.sh | 384 | asserting | - | R_CALL (proximity) | R12 |
| R12-FORMAT | r12_rows.sh | 439 | manual | - | - | R12 |
| R12-FORMAT | r12_rows.sh | 441 | asserting | - | F1 | R12 |
| R12-GO-DEF | r12_rows.sh | 487 | asserting | - | - | R12 |
| R12-GO-DIAG | r12_rows.sh | 476 | asserting | - | - | R12 |
| R12-HOVER | r12_rows.sh | 396 | asserting | - | R_CALL (proximity) | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 165 | control | - | - | R12 |
| R12-KT-CTL | r12_kotlin_rows.sh | 167 | control | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 261 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 263 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 266 | manual | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 271 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 274 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 275 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 276 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 277 | asserting | - | - | R12 |
| R12-KT-DEF | r12_kotlin_rows.sh | 278 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 294 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 296 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 298 | manual | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 300 | asserting | - | - | R12 |
| R12-KT-DIAG | r12_kotlin_rows.sh | 302 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 198 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 202 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 204 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 214 | asserting | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 233 | manual | - | - | R12 |
| R12-KT-PRE | r12_kotlin_rows.sh | 236 | asserting | - | - | R12 |
| R12-OUTLINE | r12_rows.sh | 345 | asserting | - | - | R12 |
| R12-RENAME | r12_rows.sh | 369 | manual | - | - | R12 |
| R12-RENAME | r12_rows.sh | 371 | asserting | - | R_CALL | R12 |
| R12INSTALL | r12_rows.sh | 324 | asserting | - | - | R12 |
| R12PRE | r12_rows.sh | 323 | asserting | - | - | R12 |
| R15-FIXTURE | tablet_rows.sh | 143 | asserting | - | - | R15 |
| R15-LAYOUT-LINE | tablet_rows.sh | 188 | manual | - | - | R15 |
| R15-LAYOUT-LINE | tablet_rows.sh | 190 | asserting | - | - | R15 |
| R15MENU-411-OVERFLOW | tablet_rows.sh | 262 | asserting | - | OFF | R15 |
| R15MENU-411-VIS | tablet_rows.sh | 263 | manual | - | OFF | R15 |
| R15MENU-LAND-ROW | tablet_rows.sh | 245 | asserting | - | CW | R15 |
| R15MENU-LAND-VIS | tablet_rows.sh | 246 | manual | - | CW | R15 |
| R15SHORT-ALIVE | tablet_rows.sh | 217 | asserting | - | - | R15 |
| R15SHORT-LAYOUT | tablet_rows.sh | 218 | manual | - | - | R15 |
| R15SHORT-LINE | tablet_rows.sh | 215 | asserting | - | - | R15 |
| R15SHORT-SPLIT | tablet_rows.sh | 216 | asserting | - | - | R15 |
| R15TAB-ALIVE | tablet_rows.sh | 194 | asserting | - | - | R15 |
| R15TAB-DOCK | tablet_rows.sh | 192 | asserting | - | - | R15 |
| R15TAB-LAYOUT | tablet_rows.sh | 195 | manual | - | - | R15 |
| R15TAB-RESTORE | tablet_rows.sh | 253 | asserting | - | CW | R15 |
| R15TAB-SPLIT | tablet_rows.sh | 193 | asserting | - | - | R15 |
| R15a-ARABIC-CARET | r15a_rows.sh | 123 | asserting | - | - | R15 |
| R15a-ARABIC-WRAP | r15a_rows.sh | 120 | asserting | - | - | R15 |
| R15a-BACK | r15a_rows.sh | 113 | manual | - | - | R15 |
| R15a-COLD | r15a_rows.sh | 98 | asserting | - | - | R15 |
| R15a-PYSTATUS | r15a_rows.sh | 110 | asserting | - | - | R15 |
| R15a-REOPEN | r15a_rows.sh | 106 | asserting | - | - | R15 |
| R15a-SPLIT | r15a_rows.sh | 146 | asserting | - | - | R15 |
| R15a-VIEW-FILE | r15a_rows.sh | 92 | asserting | - | - | R15 |
| R15a-VIEW-TEXT | r15a_rows.sh | 90 | asserting | - | - | R15 |
| R15a-WARM | r15a_rows.sh | 102 | asserting | - | - | R15 |
| R15a-WIDTH | r15a_rows.sh | 131 | asserting | - | - | R15 |
| R16a-COLD-MEDIAN | r16_rows.sh | 122 | asserting | - | - | R16 |
| R16a-COLD-STATUSBAR | r16_rows.sh | 126 | asserting | - | - | R16 |
| R16a-QUICKOPEN | r16_rows.sh | 194 | asserting | - | HIT | R16 |
| R16a-QUICKOPEN-100 | r16_rows.sh | 251 | manual | - | - | R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 240 | manual | - | - | R16 |
| R16a-QUICKOPEN-1S | r16_rows.sh | 243 | asserting | - | - | R16 |
| R16a-QUICKOPEN-1S-CTL | r16_rows.sh | 247 | control | - | - | R16 |
| R16a-QUICKOPEN-CTL | r16_rows.sh | 195 | control | - | HIT | R16 |
| R16a-SOAK | r16_rows.sh | 347 | asserting | - | P0 | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 318 | manual | - | - | R16 |
| R16a-THEME-CYCLE | r16_rows.sh | 320 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 327 | manual | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 329 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 331 | asserting | - | - | R16 |
| R16a-THEME-SURVIVE | r16_rows.sh | 333 | asserting | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 166 | manual | - | - | R16 |
| R16a-TREE-5000 | r16_rows.sh | 168 | asserting | - | - | R16 |
| R16a-TREE-5000-CTL | r16_rows.sh | 170 | control | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 297 | manual | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 299 | asserting | - | - | R16 |
| R16a-TREE-SCROLL | r16_rows.sh | 302 | asserting | - | - | R16 |
| R16a-TREE-SCROLL-CTL | r16_rows.sh | 304 | control | - | - | R16 |
| RCLOSE-ARM | reopen_rows.sh | 147 | manual | - | - | F01 |
| RCLOSE-ARM | reopen_rows.sh | 167 | asserting | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 210 | manual | - | - | F01 |
| RCLOSE-CLEAN | reopen_rows.sh | 220 | asserting | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 182 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 185 | manual | - | - | F01 |
| RCLOSE-DIRTY | reopen_rows.sh | 200 | asserting | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 231 | manual | - | - | F01 |
| RCLOSE-EMPTY | reopen_rows.sh | 239 | asserting | - | - | F01 |
| RD-DIRTY | subfolder_restart_dirty.sh | 449 | asserting | - | LAYOUT_N | R18 |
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
| REVERT-ARM | revert_rows.sh | 181 | asserting | - | - | F01 |
| REVERT-DONE | revert_rows.sh | 162 | asserting | - | - | F01 |
| REVERT-OPEN | revert_rows.sh | 133 | manual | - | ROW_EXPECT_DEAD (proximity) | F01 |
| REVERT-OPEN | revert_rows.sh | 144 | asserting | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 196 | manual | - | - | F01 |
| REVERT-REFUSE | revert_rows.sh | 202 | asserting | - | - | F01 |
| RFILE-FOCUS-COMP | r12_rows.sh | 449 | asserting | - | F1 (proximity) | R12 |
| RFILE-FOCUS-DEF | r12_rows.sh | 402 | asserting | - | - | R12 |
| RFILE-FOCUS-FORMAT | r12_rows.sh | 413 | asserting | - | - | R12 |
| RFILE-FOCUS-GO-DEF | r12_rows.sh | 481 | asserting | - | - | R12 |
| RFILE-FOCUS-GO-DIAG | r12_rows.sh | 468 | asserting | - | - | R12 |
| RFILE-FOCUS-KT-PRE | r12_kotlin_rows.sh | 212 | asserting | - | - | R12 |
| RFILE-FOCUS-OUTLINE | r12_rows.sh | 340 | asserting | - | - | R12 |
| RFILE-FOCUS-RENAME | r12_rows.sh | 352 | asserting | - | - | R12 |
| ROWHEIGHT | diff_frames.sh | 325 | asserting | - | - | F12 |
| RT-MC | split_rows.sh | 285 | manual | - | POK4 (proximity) | R07 |
| RT-MC | split_rows.sh | 292 | manual | - | POK4 (proximity) | R07 |
| RT-MC | split_rows.sh | 294 | asserting | - | POK4 | R07 |
| RT-MC-LTR | split_rows.sh | 306 | manual | - | - | R07 |
| RT-MC-LTR | split_rows.sh | 308 | asserting | - | - | R07 |
| RT5 | qa_features.sh | 161 | asserting | - | - | - |
| RT6 | qa_features.sh | 164 | asserting | - | - | - |
| SA2-NOOP | save_all_rows.sh | 155 | asserting | - | NAMED (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 107 | manual | - | ROW_EXPECT_DEAD (proximity) | F19 |
| SA2-OPEN | save_all_rows.sh | 112 | manual | - | - | F19 |
| SA2-OPEN | save_all_rows.sh | 118 | asserting | - | - | F19 |
| SA2-SAVES-ALL | save_all_rows.sh | 131 | asserting | - | - | F19 |
| SA2-SKIPS-UNTITLED | save_all_rows.sh | 145 | asserting | - | - | F19 |
| SAVE-OWN-WRITE | bigfile_rows.sh | 1124 | asserting | - | - | F19 |
| SAVE-OWN-WRITE | bigfile_rows.sh | 1126 | manual | - | - | F19 |
| SAVE-OWN-WRITE | bigfile_rows.sh | 1128 | asserting | - | - | F19 |
| SB1 | qa_touch.sh | 1224 | asserting | - | AB3R (proximity) | F03 |
| SB1 | qa_touch.sh | 1226 | manual | - | - | F03 |
| SB2 | qa_touch.sh | 1233 | asserting | - | SB1H | F03 |
| SB2 | qa_touch.sh | 1235 | manual | - | SB1H (proximity) | F03 |
| SEARCH-PATTERN | landing_rows.sh | 441 | manual | - | - | F01 |
| SEARCH-PATTERN | landing_rows.sh | 443 | manual | - | - | F01 |
| SEARCH-PATTERN | landing_rows.sh | 471 | asserting | - | - | F01 |
| SEARCH-PATTERN | landing_rows.sh | 473 | manual | - | - | F01 |
| SELECT-WHOLE-LINES | landing_rows.sh | 348 | manual | - | - | F01 |
| SELECT-WHOLE-LINES | landing_rows.sh | 350 | manual | - | - | F01 |
| SELECT-WHOLE-LINES | landing_rows.sh | 362 | asserting | - | - | F01 |
| SELECT-WHOLE-LINES | landing_rows.sh | 364 | manual | - | - | F01 |
| SESSION-SAME | term_cwd_identity.sh | 247 | asserting | - | - | F06 |
| SET1 | qa_touch.sh | 1028 | asserting | - | NAV2NODES (proximity) | UX1 |
| SET2 | qa_touch.sh | 1033 | asserting | - | - | UX1 |
| SET3 | qa_touch.sh | 1045 | manual | - | - | - |
| SET3 | qa_touch.sh | 1047 | asserting | - | - | - |
| SET3 | qa_touch.sh | 1049 | asserting | - | - | - |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 690 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 692 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 694 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 696 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 698 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 700 | manual | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB | stack_restore_rows.sh | 702 | asserting | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-NOKB-CTL | stack_restore_rows.sh | 708 | control | - | NZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 556 | manual | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-PANEL | stack_restore_rows.sh | 558 | asserting | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-RESTORE-CTL | stack_restore_rows.sh | 563 | control | - | PZQ (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 508 | manual | - | ZQT (proximity) | F17b |
| SETTINGS-FOCUS-TREE | stack_restore_rows.sh | 510 | asserting | - | ZQT (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 418 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 420 | manual | - | DROP (proximity) | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 422 | manual | - | TSET | F17b |
| SETTINGS-IME-TERM | stack_restore_rows.sh | 424 | asserting | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 428 | manual | - | TSET (proximity) | F17b |
| SETTINGS-IME-TERM-VIS | stack_restore_rows.sh | 430 | manual | - | TSET (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 749 | manual | - | PR (proximity) | F17b |
| SETTINGS-PANEL-OPEN | stack_restore_rows.sh | 751 | asserting | - | PR (proximity) | F17b |
| SH-1-key | split_rows.sh | 443 | manual | - | - | F06 |
| SH-1-ssh | split_rows.sh | 441 | asserting | - | - | F06 |
| SH-2 | split_rows.sh | 435 | asserting | - | - | F06 |
| SHIM | split_rows.sh | 428 | asserting | - | - | F06 |
| SNIPPET-YAML-TOML-JSON | md_snippet_rows.sh | 653 | asserting | - | - | F14d |
| SP1 | split_rows.sh | 173 | asserting | - | - | R06 |
| SP10 | split_rows.sh | 335 | manual | - | - | R06 |
| SP11 | split_rows.sh | 209 | asserting | - | - | R06 |
| SP12 | split_rows.sh | 329 | asserting | - | - | R06 |
| SP12pre | split_rows.sh | 322 | asserting | - | - | R06 |
| SP13 | split_rows.sh | 205 | asserting | - | - | R06 |
| SP16 | split_rows.sh | 421 | manual | - | - | R06 |
| SP2 | split_rows.sh | 177 | asserting | - | - | R06 |
| SP3 | split_rows.sh | 181 | manual | - | - | R06 |
| SP4 | split_rows.sh | 183 | manual | - | - | R06 |
| SP4b | split_rows.sh | 197 | manual | - | - | R06 |
| SP5 | split_rows.sh | 186 | asserting | - | - | R06 |
| SP6 | split_rows.sh | 190 | asserting | - | - | R06 |
| SP8 | split_rows.sh | 201 | asserting | - | - | R06 |
| SP9 | split_rows.sh | 213 | manual | - | - | R06 |
| SPISO | split_rows.sh | 194 | asserting | - | - | R06 |
| SPLIT-FOLD-14 | split_rows.sh | 224 | asserting | - | - | R13 |
| SPLIT-FOLD-15 | split_rows.sh | 228 | asserting | - | - | R13 |
| SUB-BACK | subfolder_back_to_root.sh | 275 | asserting | - | - | R18 |
| SUB-OPEN | subfolder_switch.sh | 249 | asserting | - | - | R18 |
| SUB-SWITCH | subfolder_switch.sh | 271 | asserting | - | - | R18 |
| SYMBOL-CTRL | symbol_rows.sh | 248 | manual | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 259 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 275 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 282 | control | - | - | F03 |
| SYMBOL-CTRL | symbol_rows.sh | 330 | control | - | POSOF | F03 |
| SYMBOL-NEXT | symbol_rows.sh | 449 | manual | - | OCN (proximity) | F03 |
| SYMBOL-NEXT | symbol_rows.sh | 451 | manual | - | OCN (proximity) | F03 |
| SYMBOL-NEXT | symbol_rows.sh | 463 | asserting | - | - | F03 |
| SYMBOL-NEXT | symbol_rows.sh | 465 | manual | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 247 | manual | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 258 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 274 | manual | - | TABFO (proximity) | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 281 | asserting | - | - | F03 |
| SYMBOL-OPEN | symbol_rows.sh | 300 | asserting | - | - | F03 |
| SYMBOL-PREV | symbol_rows.sh | 470 | manual | - | - | F03 |
| SYMBOL-PREV | symbol_rows.sh | 472 | manual | - | - | F03 |
| SYMBOL-PREV | symbol_rows.sh | 482 | asserting | - | - | F03 |
| SYMBOL-PREV | symbol_rows.sh | 484 | manual | - | - | F03 |
| T03-COLLIDE | tree_rows.sh | 133 | asserting | - | OPKG | R03 |
| T03-COPY | tree_rows.sh | 160 | asserting | - | - | R03 |
| T03-DEL | tree_rows.sh | 176 | asserting | - | - | R03 |
| T03-DELCANCEL | tree_rows.sh | 192 | asserting | - | - | R03 |
| T03-DELDIR | tree_rows.sh | 184 | asserting | - | - | R03 |
| T03-NEW | tree_rows.sh | 124 | asserting | - | OPKG | R03 |
| T03-NEWFOLDER | tree_rows.sh | 141 | asserting | - | - | R03 |
| T03-OPEN | tree_rows.sh | 106 | manual | - | - | R03 |
| T03-OPEN | tree_rows.sh | 111 | asserting | - | OPKG | R03 |
| T03-RECENT | tree_rows.sh | 201 | asserting | - | - | R03 |
| T03-REFRESH | tree_rows.sh | 167 | asserting | - | - | R03 |
| T03-RENAME | tree_rows.sh | 150 | asserting | - | - | R03 |
| T03-VISUAL | tree_rows.sh | 202 | manual | - | - | R03 |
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
| T04-SSH | r04_rows.sh | 96 | manual | - | - | R04 |
| T04-TREEFOCUS | r04_rows.sh | 188 | asserting | - | - | R04 |
| T04-VISUAL | r04_rows.sh | 217 | manual | - | - | R04 |
| TA1 | qa_touch.sh | 617 | asserting | - | - | F06 |
| TA2 | qa_touch.sh | 621 | asserting | - | - | F06 |
| TABS-NEW-IN-VIEW | run_f01_f22.sh | 2542 | asserting | - | P5 (proximity) | F01 |
| TABS-NINTH | run_f01_f22.sh | 2508 | manual | - | TREE_ROW | F01 |
| TABS-NINTH | run_f01_f22.sh | 2538 | manual | - | P5 | F01 |
| TABS-NINTH | run_f01_f22.sh | 2538 | asserting | - | P5 | F01 |
| TABX1 | qa_touch.sh | 596 | asserting | - | - | F06 |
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
| TERM-CONTINUES | term_newroot_explicit.sh | 476 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CONTINUES | term_newroot_explicit.sh | 477 | asserting | - | SUB_T (proximity) | R18 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 171 | manual | - | - | F06 |
| TERM-CTRLF-BYTES | term_probe_rows.sh | 173 | control | - | - | F06 |
| TERM-DEATH-CTL | pty_rows.sh | 690 | control | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 661 | manual | - | - | F06 |
| TERM-DEATH-DELIBERATE | pty_rows.sh | 664 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 605 | manual | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 607 | asserting | - | - | F06 |
| TERM-DEATH-HEADER | pty_rows.sh | 618 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 597 | manual | - | - | F06 |
| TERM-DEATH-NOTICE | pty_rows.sh | 599 | asserting | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 623 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 630 | manual | - | - | F06 |
| TERM-DEATH-RESTART | pty_rows.sh | 633 | asserting | - | DMARK | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 642 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 651 | manual | - | DMARK (proximity) | F06 |
| TERM-DEATH-SPENT | pty_rows.sh | 653 | asserting | - | DMARK (proximity) | F06 |
| TERM-EXPLICIT | term_newroot_explicit.sh | 444 | asserting | - | KEY_MARK (proximity) | R18 |
| TERM-F5-LOCAL | term_f5_rows.sh | 126 | asserting | - | - | R10 |
| TERM-FS-READ | term_probe_rows.sh | 155 | asserting | - | - | F06 |
| TERM-NEWROOT | term_newroot_explicit.sh | 527 | asserting | - | - | R18 |
| TERM-NOTICE-UNGRANTED | term_notice_ungranted.sh | 203 | asserting | - | LSP_N (proximity) | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 167 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 178 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 182 | manual | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 188 | asserting | - | - | F06 |
| TERM-OPEN-PICKER | term_run_local_rows.sh | 192 | asserting | - | - | F06 |
| TERM-RUN-LOCAL | term_run_local_rows.sh | 226 | asserting | - | - | R10 |
| TERM-SHELL-TOY | pty_rows.sh | 708 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 746 | manual | - | - | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 774 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 776 | manual | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY | pty_rows.sh | 778 | asserting | - | TOYMARK (proximity) | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 709 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 747 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 787 | manual | - | - | F06 |
| TERM-SHELL-TOY-CTL | pty_rows.sh | 801 | control | - | CTLMARK (proximity) | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 162 | manual | - | - | F06 |
| TERM-TYPE-INTEGRITY | term_probe_rows.sh | 163 | asserting | - | - | F06 |
| TERM-ZOOM | term_zoom_rows.sh | 74 | asserting | - | - | F06 |
| TERMCHORD-CTRL | term_chords_rows.sh | 75 | control | - | - | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 177 | manual | - | BASE (proximity) | F06 |
| TERMCHORD-CTRLC | term_chords_rows.sh | 179 | control | - | COPYC | F06 |
| TERMCHORD-CTRLP | term_chords_rows.sh | 120 | control | - | SZ | F06 |
| TERMCHORD-E | term_chords_rows.sh | 185 | manual | - | COPYC (proximity) | F06 |
| TERMCHORD-G | term_chords_rows.sh | 92 | asserting | - | SZ | F06 |
| TERMCHORD-P | term_chords_rows.sh | 84 | asserting | - | SZ | F06 |
| TERMCHORD-SETTINGS | term_chords_rows.sh | 98 | asserting | - | SZ | F06 |
| TERMCHORD-UP | term_chords_rows.sh | 149 | manual | - | PALUP | F06 |
| TERMCHORD-UP | term_chords_rows.sh | 151 | manual | - | SZ | F06 |
| TERMCHORD-UP | term_chords_rows.sh | 153 | asserting | - | SZ | F06 |
| TERMRESIZE1 | qa_touch.sh | 641 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 643 | manual | - | - | F06 |
| TERMRESIZE1 | qa_touch.sh | 645 | asserting | - | - | F06 |
| TERMRESIZE1-CTL | qa_touch.sh | 647 | control | - | - | F06 |
| TERMSCROLL-DOWN | term_scroll_rows.sh | 92 | asserting | - | - | F06 |
| TERMSCROLL-UP | term_scroll_rows.sh | 97 | asserting | - | - | F06 |
| TREE | run_f01_f22.sh | 2509 | manual | - | TREE_ROW | F03 |
| TREE | run_f01_f22.sh | 2539 | asserting | - | P5 | F03 |
| TS-COMPLETE | ts_rows.sh | 214 | manual | - | - | - |
| TS-COMPLETE | ts_rows.sh | 216 | asserting | - | RHIT | - |
| TS-COMPLETE | ts_rows.sh | 218 | asserting | - | RHIT (proximity) | - |
| TS-COMPLETE-FAST | ts_rows.sh | 181 | asserting | - | - | - |
| TS-DIAG | ts_rows.sh | 152 | asserting | - | - | - |
| TS-HOVER | ts_rows.sh | 159 | asserting | - | - | - |
| TS-INSTALL | accept_rows.sh | 141 | asserting | - | - | R02 |
| TS-INSTALL | ts_rows.sh | 143 | asserting | - | - | R02 |
| TS-RESTART | ts_rows.sh | 229 | asserting | - | RHIT (proximity) | - |
| TS-RESTART-COMPLETE | ts_rows.sh | 234 | asserting | - | RHIT (proximity) | - |
| TSPRE | accept_rows.sh | 133 | asserting | - | - | R02 |
| TSPRE | ts_rows.sh | 134 | asserting | - | - | R02 |
| TSS-ESC-TAB | ts_settings_popup.sh | 202 | manual | - | - | R12 |
| TSS-ESC-TAB | ts_settings_popup.sh | 204 | asserting | - | - | R12 |
| TSS-FILE | ts_settings_popup.sh | 211 | asserting | - | - | R12 |
| TSS-INSTALL | ts_settings_popup.sh | 128 | asserting | - | - | R12 |
| TSS-PRE | ts_settings_popup.sh | 119 | asserting | - | - | R12 |
| TSS-WARMUP | ts_settings_popup.sh | 135 | asserting | - | - | R12 |
| TSS-WARMUP | ts_settings_popup.sh | 213 | asserting | - | - | R12 |
| TSW-AFTER | terminal_switch_control.sh | 282 | asserting | - | - | F06 |
| TSW-BEFORE | terminal_switch_control.sh | 219 | asserting | - | - | F06 |
| TSW-DRAW | terminal_switch_control.sh | 239 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 247 | asserting | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 248 | manual | - | - | F06 |
| TSW-ERRDRAW | terminal_switch_control.sh | 249 | asserting | - | - | F06 |
| TSW-SWITCH | terminal_switch_control.sh | 266 | asserting | - | - | F06 |
| TT0 | qa_touch.sh | 652 | asserting | - | - | F06 |
| TT1 | qa_touch.sh | 655 | asserting | - | B1 | F06 |
| TT1b | qa_touch.sh | 667 | manual | - | B1 (proximity) | F06 |
| TT1b | qa_touch.sh | 669 | asserting | - | B1 (proximity) | F06 |
| TT2 | qa_touch.sh | 693 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 694 | manual | - | B2P | F06 |
| TT2 | qa_touch.sh | 695 | asserting | - | B2 | F06 |
| TT3 | qa_touch.sh | 698 | asserting | - | B2 | F06 |
| TT4 | qa_touch.sh | 727 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 729 | manual | - | T4W | F06 |
| TT4 | qa_touch.sh | 740 | asserting | - | T4W | F06 |
| TT4 | qa_touch.sh | 742 | asserting | - | T4W | F06 |
| TT5 | qa_touch.sh | 766 | manual | - | T4W (proximity) | F06 |
| TT5 | qa_touch.sh | 768 | manual | - | - | F06 |
| TT5 | qa_touch.sh | 770 | asserting | - | - | F06 |
| TT6 | qa_touch.sh | 775 | asserting | - | B6 | F06 |
| TV0 | qa_touch.sh | 442 | asserting | - | - | F06 |
| TV1 | qa_touch.sh | 447 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 448 | asserting | - | LAUNCHED | F01 |
| TV1 | qa_touch.sh | 449 | asserting | - | TAP_SENT | F01 |
| TV1d | qa_touch.sh | 541 | asserting | - | VIEWDOC_OK (proximity) | F06 |
| TV1d | qa_touch.sh | 543 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV2 | qa_touch.sh | 470 | asserting | - | CHOOSER_STUCK | F01 |
| TV2 | qa_touch.sh | 471 | asserting | - | LAUNCHED | F01 |
| TV2 | qa_touch.sh | 472 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 477 | asserting | - | TAP_SENT | F01 |
| TV3 | qa_touch.sh | 478 | asserting | - | LAUNCHED | F01 |
| TV3 | qa_touch.sh | 479 | asserting | - | TAP_SENT | F01 |
| TV3d | qa_touch.sh | 555 | asserting | - | VIEWDOC_OK | F06 |
| TV3d | qa_touch.sh | 557 | manual | - | VIEWDOC_OK (proximity) | F06 |
| TV4 | qa_touch.sh | 495 | manual | - | TAP_SENT (proximity) | F06 |
| TV4 | qa_touch.sh | 496 | manual | - | TAP_SENT (proximity) | F06 |
| TV5 | qa_touch.sh | 462 | asserting | - | LAUNCHED | F06 |
| TV5 | qa_touch.sh | 463 | asserting | - | CHOOSER_STUCK | F06 |
| TV5 | qa_touch.sh | 464 | asserting | - | CHOOSER_STUCK | F06 |
| TV5d | qa_touch.sh | 550 | manual | - | N1D | F06 |
| TV5d | qa_touch.sh | 551 | asserting | - | N1D | F06 |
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
| UX1-BINARY | ux1_rows.sh | 270 | manual | - | - | UX1 |
| UX1-LINK | ux1_rows.sh | 273 | manual | - | - | UX1 |
| UX1-MENU | ux1_rows.sh | 161 | manual | - | - | UX1 |
| UX1-MENU | ux1_rows.sh | 163 | manual | - | UX1_W | UX1 |
| UX1-MENU | ux1_rows.sh | 165 | asserting | - | UX1_N | UX1 |
| UX1-MENU | ux1_rows.sh | 167 | manual | - | UX1_N (proximity) | UX1 |
| UX1-MENU-BAR | ux1_rows.sh | 123 | asserting | - | MG | UX1 |
| UX1-SETTINGS | ux1_rows.sh | 176 | manual | - | UX1_N (proximity) | UX1 |
| UX1-WELCOME | ux1_rows.sh | 243 | manual | - | W0 (proximity) | UX1 |
| UX1-WELCOME | ux1_rows.sh | 245 | asserting | - | W0 | UX1 |
| UX1-WELCOME-TREE | ux1_rows.sh | 201 | asserting | - | - | UX1 |
| UX1-WELCOME-TREE | ux1_rows.sh | 203 | manual | - | - | UX1 |
| UX1-WELCOME-TREE-CTL | ux1_rows.sh | 204 | manual | - | - | UX1 |
| UX1-WELCOME-TREE-CTL | ux1_rows.sh | 213 | control | - | - | UX1 |
| UX1-WELCOME-TREE-CTL | ux1_rows.sh | 215 | manual | - | - | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 254 | manual | - | - | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 256 | asserting | - | - | UX1 |
| UX1-WELCOME-UNTITLED | ux1_rows.sh | 258 | manual | - | - | UX1 |
| UX1-WELCOME2 | ux1_rows.sh | 263 | manual | - | - | UX1 |
| UX2-CHROME | ux2_rows.sh | 223 | manual | - | - | UX2 |
| UX2-CHROME | ux2_rows.sh | 227 | manual | - | - | UX2 |
| UX2-CHROME | ux2_rows.sh | 237 | asserting | - | - | UX2 |
| UX2-CLIPARROW | ux2_rows.sh | 291 | manual | - | - | UX2 |
| UX2-EXITS | ux2_rows.sh | 159 | asserting | - | - | UX2 |
| UX2-KBSHIFT | ux2_rows.sh | 210 | manual | - | - | UX2 |
| UX2-KBSHIFT | ux2_rows.sh | 214 | manual | - | - | UX2 |
| UX2-KBSHIFT | ux2_rows.sh | 216 | asserting | - | - | UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 175 | asserting | - | MOPEN | UX2 |
| UX2-MENUSCROLL | ux2_rows.sh | 177 | manual | - | MOPEN | UX2 |
| UX2-MENUSCROLL-PRE | ux2_rows.sh | 173 | asserting | - | MOPEN | UX2 |
| UX2-SETTINGS | ux2_rows.sh | 296 | manual | - | - | UX2 |
| W01-NODES | gate_walk.sh | 184 | asserting | - | - | UX1 |
| W02-NODES | gate_walk.sh | 187 | asserting | - | - | UX1 |
| W03-NODES | gate_walk.sh | 190 | asserting | - | - | F01 |
| W04-NODES | gate_walk.sh | 193 | asserting | - | - | F01 |
| W05-NODES | gate_walk.sh | 211 | asserting | - | - | F19 |
| W05-NODES | gate_walk.sh | 217 | manual | - | - | F19 |
| W06-NODES | gate_walk.sh | 215 | asserting | - | - | R06 |
| W06-NODES | gate_walk.sh | 218 | manual | - | - | R06 |
| W07-NODES | gate_walk.sh | 222 | asserting | - | - | F17b |
| W08-SETTINGS-CLOSED | gate_walk.sh | 228 | asserting | - | - | F17b |
| W08-THEME-PIXELS | gate_walk.sh | 226 | asserting | - | - | F02 |
| W10 | gate_walk.sh | 237 | asserting | - | - | F06 |
| W10-BANNER-IME | gate_walk.sh | 239 | asserting | - | - | F06 |
| W10-BANNER-IME | gate_walk.sh | 257 | manual | - | - | F06 |
| W10-PTY-NONEWLINE | gate_walk.sh | 247 | manual | - | - | F06 |
| W10-PTY-NONEWLINE | gate_walk.sh | 250 | asserting | - | - | F06 |
| W10-PTY-NONEWLINE | gate_walk.sh | 258 | manual | - | - | F06 |
| W11 | gate_walk.sh | 263 | asserting | - | - | F04 |
| W11-NODES | gate_walk.sh | 265 | asserting | - | - | F04 |
| W11-TERMINAL-CLOSED | gate_walk.sh | 261 | asserting | - | - | R20 |
| W12 | gate_walk.sh | 272 | asserting | - | - | R15 |
| W12-ARABIC-SAVED | gate_walk.sh | 281 | asserting | - | ARN | R15 |
| W12-EDITOR-FOCUS | gate_walk.sh | 268 | asserting | - | - | R15 |
| W13-GAP-ROWS | gate_walk.sh | 399 | manual | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 401 | asserting | - | - | R20 |
| W13-GAP-ROWS | gate_walk.sh | 404 | asserting | - | - | R20 |
| W14-REGRESSION | gate_walk.sh | 378 | asserting | - | - | R20 |
| WEL1 | qa_touch.sh | 564 | asserting | - | VIEWDOC_OK (proximity) | UX1 |
| WEL2 | qa_touch.sh | 583 | asserting | - | - | UX1 |
| WELCOME-TAB | r12_rows.sh | 105 | manual | - | - | - |
| WELCOME-TAB | r12_rows.sh | 109 | asserting | - | - | - |
| WELCOME-TAB | r12_rows.sh | 144 | manual | - | BOOT_ROWS (proximity) | - |
| WELCOME-TAB | r12_rows.sh | 146 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 148 | asserting | - | BOOT_ROWS | - |
| WELCOME-TAB | r12_rows.sh | 150 | asserting | - | - | - |
| WELROW1 | qa_touch.sh | 1241 | asserting | - | SB1H (proximity) | UX1 |
