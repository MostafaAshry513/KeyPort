# ROW_RENAMES - old row id to the new ids it became

Row ids are renamed when one id carried two assertions that could diverge in verdict, because a per-id
report then cannot say which one red'd. One line per old id, every new id listed, so a report written
before the rename can still be read against the tree after it.

The rule for a rename: two emissions under one id that could plausibly disagree and that a reader would
want to tell apart. Not renamed: an `if/else` pair where only one emission runs, a `resn` precondition
followed by its verdict, and an id that emits the identical assertion twice.

| Old id | Script | New ids |
| --- | --- | --- |
| PTY11 | pty_rows.sh | PTY11-CLOSE, PTY11-REOPEN |
| MB3 | qa_touch.sh | MB3-OPEN, MB3-CLOSE |
| FOLD3 | fold_rows.sh | FOLD3-TYPE, FOLD3-REPLACE |
| FOLD12 | fold_rows.sh | FOLD12-FOLD, FOLD12-UNFOLD, FOLD12-DOWN, FOLD12-MARKER, FOLD12-CARET |
| IME-STALE | fold_mc_rows.sh | IME-STALE-TYPE, IME-STALE-HIDE, IME-STALE-KBKEYS, IME-STALE-COMPOSE |
| F13ABSENT | f13_grammar_rows.sh | F13ABSENT-MISSING, F13ABSENT-CONTROL |
| R15a | r15a_rows.sh | R15a-VIEW-TEXT, R15a-VIEW-FILE, R15a-COLD, R15a-WARM, R15a-REOPEN, R15a-PYSTATUS, R15a-BACK, R15a-ARABIC-WRAP, R15a-ARABIC-CARET, R15a-WIDTH, R15a-SPLIT |
| R16a | r16_rows.sh | R16a-COLD-MEDIAN, R16a-COLD-STATUSBAR, R16a-TREE-5000, R16a-QUICKOPEN, R16a-QUICKOPEN-100, R16a-TREE-SCROLL, R16a-THEME-CYCLE, R16a-THEME-SURVIVE, R16a-SOAK |
| F19 | f19_pair.inc.sh | F19-LF, F19-CRLF |

| F01 | run_f01_f22.sh | F01-CLEAN-START, F01-TYPING, F01-NEWTAB, F01-CLOSETAB, F01-NEWTAB-STATUS |
| F04 | run_f01_f22.sh | F04-GOTO, F04-REPLACE-ALL, F04-FIND |
| F06 | run_f01_f22.sh | F06-FOCUS, F06-KEYGEN, F06-SSH |
| F07 | run_f01_f22.sh | F07-SFTP-LIST, F07-SFTP-SAVE |
| F08 | run_f01_f22.sh | F08-PALETTE, F08-RUN |
| F09 | run_f01_f22.sh | F09-SERVER-GREP, F09-GREP-ROW, F09-FIND-FILES |
| F10 | run_f01_f22.sh | F10-SAF-PICKER, F10-MOVE-DOWN, F10-MOVE-UNDO, F10-DUPLICATE, F10-DELETE-LINE, F10-WRAP, F10-FONT, F10-INDENT, F10-OUTDENT |
| F11 | run_f01_f22.sh | F11-UNDEFINED, F11-JSON, F11-BRACKET |
| F12 | run_f01_f22.sh | F12-REMOTE-END, F12-REMOTE-TYPE, F12-REMOTE-CRLF |
| F13 | run_f01_f22.sh | F13-GIT-LIST, F13-NOGRAMMAR |
| F14 | run_f01_f22.sh | F14-HOVER, F14-DEFINITION, F14-RENAME, F14-FORMAT |
| F15 | run_f01_f22.sh | F15-PREVIEW, F15-SNIPPET, F15-SNIPPET-B |
| F17 | run_f01_f22.sh | F17-SETTINGS, F17-THEME, F17-WRAP-ZOOM |
| F18 | run_f01_f22.sh | F18-BRACKET, F18-OUTLINE |
| F19 | run_f01_f22.sh | F19-LOCAL-CRLF, F19-WIN1252 |
| F20 | run_f01_f22.sh | F20-SETTINGS-RESTORE, F20-ROTATE-RESUME, F20-HOTEXIT |
| F21 | run_f01_f22.sh | F21-LOGTAG, F21-ABI |
| R01 | run_f01_f22.sh | R01-SAF-2MB, R01-SAF-12MB |
| R01b | run_f01_f22.sh | R01B-GOTO, R01B-MODE, R01B-TRUNC, R01B-SCROLL, R01B-FIND, R01B-TAIL, R01B-REFUSED |
| R05 | run_f01_f22.sh | R05-SECOND, R05-SWITCH, R05-COPYMODE, R05-CLOSE, R05-CTRLC |
| R06 | run_f01_f22.sh | R06-SPLIT-MIRROR, R06-CURSOR, R06-UNDO, R06-CLOSE-PANE, R06-ROTATE, R06-TOGGLE-RAPID, R06-TERMINAL, R06-TYPE-AFTER-TOGGLE, R06-CARET, R06-TYPE-RIGHT, R06-TYPE-LEFT, R06-TYPE-AFTER-CLOSE |
| R07 | run_f01_f22.sh | R07-MULTI-TYPE, R07-MULTI-UNDO, R07-BACKSPACE, R07-ESC, R07-CTRL-D, R07-CTRL-D-UNDO |
| R08 | run_f01_f22.sh | R08-CTRLK-SHELL, R08-KEYBINDINGS, R08-KEYBINDINGS-PRE, R08-USER-BINDING, R08-REMOVE-DEFAULT, R08-RESTORED |
| R09 | run_f01_f22.sh | R09-REPLACE, R09-UNDO |
| TABS | run_f01_f22.sh | TABS-NINTH, TABS-NEW-IN-VIEW |

## Population corrections made in the same commit

The row reader used to decide "commented out" from `'#' in the text before the declaration`, so a line whose
earlier grep pattern held a '#' hid its row, and it decided "inside a string" from a count of single quotes,
so a declaration inside a double-quoted string was counted as a row. It now tracks quote state
(`doc_rows_check.py: code_position`). Three real rows that were invisible appear - F10-MOVE-UNDO,
F10-DUPLICATE and F10-DELETE-LINE, all in run_f01_f22.sh on lines that grep an XML entity (&#10;) - and two
prose matches that were counted as rows go away: AND (popup_themes.sh:105, from the phrase "the selected row
AND the unselected rows") and FAILs (merged_flip_rows.sh:180, from a note that says the row FAILs by design).

Said plainly, because it changes numbers already quoted: AND and FAILs were counted as rows in every population
taken before this change, and the three F10 rows were missing from every one of them. A count of "542 rows" from
that period therefore means 542 declarations as that reader saw them - one short by three and one long by two
against the same tree read correctly. The totals are not comparable across this change; the ids are.

Ids left alone on purpose, with the shape that made them safe: restore_enc_rows' R-ENC ids (resn
preconditions plus one verdict), gap_rows' GAP-* ids (if/else branches), qa_touch TV1/TV5/TV5d/TT2/NAV2,
gate_walk W10/W13, pal_rail PALRAIL-ESC, r05 R05-SEL, preview_scale RESULT, tss TSS-WARMUP, diff_frames
DTERM (case PASS/FAIL), term_text TXT-ROUTE/TXT5, term_probe's two, ux2 UX2-MENUSCROLL, split_rows'
GIT-WRAP-PERF trio, debug_rows DBG1, r06 R06-FOCUS, and the three ids that emit the identical assertion
twice (TXT4, DBG1, IME-MC).

## One id that emits twice on purpose

`F06-SSH` (run_f01_f22.sh:127 and :130) is the only id in that script with two emissions, and it stays that way. The
two are the arms of an if/else on `$PUB`, so exactly one of them runs on any build: they are exclusive, not
duplicated, and an exclusive pair cannot mask a failure, because the branch that did not run emits nothing to hide
behind. Every other duplicate in the tree is either a fixture generator or a genuine repeat that the subject-id
rename split; the generated counts section at the foot of QA_MATRIX.md keeps the per-feature numbers if that ever
stops being true.
| SP14 (split_rows.sh copy) | split_rows.sh | SPLIT-FOLD-14 |
| SP15 (split_rows.sh copy) | split_rows.sh | SPLIT-FOLD-15 |

| KEY | diff_frames.sh, r11a_hunk_rows.sh | DF-KEY, R11A-KEY |
| SSH | diff_frames.sh, r11a_hunk_rows.sh | DF-SSH, R11A-SSH |

## One id declared by two scripts

`KEY` and `SSH` were each declared twice in the tree, once in `diff_frames.sh` (119, 124) against the demo server and
once in `r11a_hunk_rows.sh` (146, 151) against the test server. Both pairs carry the same sentence, so an aggregated
ledger could count one id where two rows were claimed, and a PASS from the demo-server row could be read as the
test-server row's. They are now `DF-KEY`/`DF-SSH` and `R11A-KEY`/`R11A-SSH`, each sentence keeping its own server,
and `r11a_hunk_rows.sh:303` greps for its own two ids when it counts FAIL rows in a shard.

## The sentence, not only the id

Splitting an id fixes the case where two assertions hide under one name. The same problem reaches the sentence a row
writes, and a report names the id and nothing else, so the sentence is what a reader has to tell arms apart by.

`MD-SNIPPET-WORD-PY` carried one sentence, "the reader can see a DRAWN popup at all, measured in a python file", on all
five of its emissions: a WRONG FILE refusal, a pass, two fails with different causes, and a `resn`. A reader who saw
that id red could not tell a file-routing defect from a counted list with no window from a prefix with no placement
line. Fixed 2026-12-27: each arm now states its own assertion, and the id did not change.

The rule: where two emissions under one id can disagree, their sentences must differ, unless the shared sentence IS the
assertion and the evidence carries the finding (a pass and a fail of one assertion legitimately share their text). A
sentence generic enough to describe any arm is not that case.

## A name that resembles a clause is not coverage

A matrix clause is covered by an id only when that id's sentence names the clause's subject. `MD-SNIPPET-WORD`,
`-CTRL` and `-PY` read like `${TM_CURRENT_WORD}` coverage and are not: they type a prefix and judge whether a completion
popup was drawn, which is completion, not snippet-variable expansion. `grep TM_CURRENT_WORD tools/qa` is empty. So a
clause about that expansion stays undeclared until a row measures it, and an author who reads the ids as coverage has
been told the opposite of the truth. Recorded here rather than in `QA_MATRIX.md`, whose cells are parsed.

## A pipe in a cell, and the temporary answer

`row_flatten` replaces `|` with `/`, so a cell that quotes `a|b` is written `a/b`. That loses the literal character, and it
is a deliberate temporary answer rather than the best one. Measured 2026-12-27 on the same input with and without it: the
unflattened row splits into six cells with the verdict in the fourth, the flattened one stays four. A broken table is worse
than a lost character, so the substitution stays for now.

The better answer is `\|`, and it is not taken yet because it is only better if every reader that splits a row respects the
escape. Three do that splitting - `row_dup_check.py`, `row_evidence_sweep.py`, `matrix_counts.py` - and none of them has
been measured against an escaped pipe. Converting 59 files to `\|` before that measurement would trade a table that reads
wrong for a table that counts wrong, which is the worse of the two. Order: measure the three readers, fix any that split
blind, then convert.

## A number in a cell, and the comment it came from

`F14-REFS-CROSS`'s matrix clause said "the app answered 3 locations in 2 files". A device run at `3de8c648` answered 4 -
the definition in `lib.py`, the import in `app.py`, and the two calls - and the row, which asserts the answer, passed. The
matrix was the thing that was wrong, and a reader checking the clause against a passing row would have concluded the row
measured something else.

The 3 came from `lsp_refs_rows.sh`'s own note, which counted the definition and the two calls and forgot the import. A
number in a comment looks like a fact about the fixture and is really somebody's memory of it. The rule: a number in a
comment or a cell says what measured it, or it is not written. "The answer" is the one number that needs no source,
because the row reads it at run time.

Measured across the matrix for the same shape - a count of locations, rows, files, cells, lines, bytes, problems, ids,
scripts or entries in a cell with no `measured on`, no run id and no sha - that was the only cell. `R16`'s "5000 files,
30 min" is the other number-bearing cell and it is a fixture size the tree carries, not a reading.

## The semicolon is the parser's separator, not punctuation

A clause in `QA_MATRIX.md` ends at `;`. A cell that uses a semicolon inside a sentence is read as two clauses, and the one
before the separator ends with no id - which the checkers report as "a clause names no id", or as a clause carrying two
bracketed groups when the new sentence is glued onto the previous one. Both were measured on the night of 2026-12-27, in
different files, from the same habit.

The rule: one clause, one sentence, one bracketed id group at its end, and `;` only between clauses.

