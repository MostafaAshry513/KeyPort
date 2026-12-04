# QA smoke-gate baseline

## Baseline (rewritten history)

Recorded verbatim from QA's ruling:

> post-rewrite smoke gate on main 233b802 (build 47238742062): stack_restore_rows run 47239435075 9/9 PASS; completion_ime_rows run 47239441607 8 PASS / 1 MANUAL (ACCEPT-IME-FLUSH) / 0 FAIL; results anchored with the Tested build line.

main `233b802` on the rewritten history is the baseline.

Main head when this page was last updated: `f6573b7`, the `kp-term-appchords` merge (`cbcd7e2`). That merge changed no step's verified status in `ROADMAP.md`, so this baseline stands unchanged.

## What the numbers are anchored to

- Build run 47238742062 (`Build debug APK`) built main `233b802`.
- Both QA runs took their APK from that build run, and each `results.md` carries a `Tested build: run <id>` line naming the build run the APK came from (47238742062 for these two runs).
- The QA runs themselves ran on the `kp-qa-work` branch (`74ca105`), which is not an ancestor of main. After the history rewrite that SHA no longer maps to a main commit, so the run's own head is not what ties a row to a build. The `Tested build` line is.

That is why a gate is cited as `<script> run <id> on build <id> @ <sha>`, never by the run's head SHA.

## Row counts from the next gate on

The row scripts now carry split MANUAL visual rows, so the next gate reports more rows than the two runs above:

| Script | Rows | Composition |
| --- | --- | --- |
| `stack_restore_rows` | 11 | 9 PASS + 2 MANUAL |
| `completion_ime_rows` | 10 | 8 PASS + 2 MANUAL |
| `merged_flip_rows` | 8 | 6 PASS + 2 MANUAL |

The figures for runs 47239435075 and 47239441607 stay as recorded above (9/9, and 8 PASS / 1 MANUAL / 0 FAIL). These counts are the scripts as they stand on `kp-qa-work` (`9adbd6e`), where QA has already dropped the PAL-RAIL-SETTINGS row from `stack_restore_rows`, so that script is 11 rows with KPINSET-IME-VIS and SETTINGS-IME-TERM-VIS as its two MANUAL rows. main still carries the pre-trim `merged_flip_rows` (18 rows), because the trim lives on `kp-qa-work` only. When citing a gate, give the row count and the split: "11 rows, 9 PASS / 2 MANUAL / 0 FAIL".

## Visual clauses QA has not judged yet

Three PASS rows carried a visual clause whose frames QA has not seen. The clauses are now split into their own MANUAL rows (in this branch's scripts), so each PASS covers only its asserted part and the picture judgement is a separate, unjudged MANUAL row:

| PASS row | Script | Split-out MANUAL row | Visual clause |
| --- | --- | --- | --- |
| KPINSET-IME | `stack_restore_rows` | KPINSET-IME-VIS | no stale blank band in `kpinset-ime-after.png`, `kpinset-ime-port-after.png` draws sp.py, full panel beside a visible editor |
| SETTINGS-IME-TERM | `stack_restore_rows` | SETTINGS-IME-TERM-VIS | the `zqx` echo in the terminal, from `term-ime-after.png` |
| IME-EOF-LAND | `completion_ime_rows` | ACCEPT-IME-EOF-LAND-VIS | popup above the caret with at least two items readable, caret row visible, not clipped by the IME or the tab strip |

The three `-VIS` rows are MANUAL and unjudged until QA sees the frames, so the visual part of those behaviours is still unproven. They never count as Verified.

## Popup and flip gates run two scripts

`merged_flip_rows.sh` keeps only its eight flipped-context rows: ACCEPT-ESC-FLIP, ACCEPT-TAB-FLIP, ACCEPT-PY-OK-FLIP, ACCEPT-SIDE-BELOW, ACCEPT-SIDE-RIGHT, ACCEPT-ROTATE-POPUP, ACCEPT-ROTATE-POPUP-RETRIGGER, ACCEPT-ESC-TAP. The completion rows it used to carry (MID, EOF, NEG, FLIP-KEYS, TAB-LIVE, FLIP-ONE, FLUSH, EOF-LAND, EOF-LAND-VIS, IME-FILE) live in `completion_ime_rows.sh`.

Standing rule: any gate for a popup or flip change runs `merged_flip_rows.sh` and `completion_ime_rows.sh` together. One script alone no longer covers a popup change.

## Palette over the activity rail

The rail Settings tap now closes an open palette before opening Settings. Before the fix, tapping rail Settings with a palette open left the palette alive behind the Settings panel, and the next Esc closed Settings and handed focus back to a palette whose keyboard was gone. The change is one line in `MainActivity.kt`, merged on main as `f1d6883`.

QA ruled it with a paired gate on the fix build and the pre-fix build (gates on build 47247640828): the pre-fix build failed the exact sub-assert QA named, the fix build passed.

How the row exercises it, in portrait: the palette column covers the activity rail except a 21px strip at the left edge, and a tap on that strip does reach rail Settings on both builds. A fixed tap does not work, because `(60,915)` lands on the palette's own `File: Close File` row, which spans `[21,819][1059,924]`, and produces the "Unsaved changes" toast. `tools/qa/pal_rail_rows.sh` therefore derives the target from the UI dump and records the exposed width as evidence. Its two rows are PALRAIL-CTRL (rail Settings with no palette, Esc closes it, typed text lands in the editor) and PALRAIL-ESC (palette open, rail Settings tapped, Settings opens and the palette is gone, Esc returns to the editor, typed text lands, palette still gone).

## Where the scripts live

`tools/qa/stack_restore_rows.sh`, `tools/qa/completion_ime_rows.sh`, `tools/qa/merged_flip_rows.sh` and the `Tested build` anchor step in `.github/workflows/qa-split.yml` live on main, having landed with the harness merge `43b2338`. Before that they lived on `kp-qa-work` only. A gate is dispatched from main against an APK built from the branch under test, and the `Tested build` line in `results.md` is what ties each row to that build run.

MANUAL rows are screenshot judgements and never count as Verified.
