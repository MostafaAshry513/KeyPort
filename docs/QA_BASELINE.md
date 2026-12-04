# QA smoke-gate baseline

## Baseline (rewritten history)

Recorded verbatim from QA's ruling:

> post-rewrite smoke gate on main 233b802 (build 47238742062): stack_restore_rows run 47239435075 9/9 PASS; completion_ime_rows run 47239441607 8 PASS / 1 MANUAL (ACCEPT-IME-FLUSH) / 0 FAIL; results anchored with the Tested build line.

main `233b802` on the rewritten history is the baseline.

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
| `merged_flip_rows` | 18 | 14 PASS + 4 MANUAL |

The figures for runs 47239435075 and 47239441607 stay as recorded above (9/9, and 8 PASS / 1 MANUAL / 0 FAIL). When citing the next gate, use the form "11 rows, 9 PASS / 2 MANUAL / 0 FAIL".

## Visual clauses QA has not judged yet

Three PASS rows carried a visual clause whose frames QA has not seen. The clauses are now split into their own MANUAL rows (in this branch's scripts), so each PASS covers only its asserted part and the picture judgement is a separate, unjudged MANUAL row:

| PASS row | Script | Split-out MANUAL row | Visual clause |
| --- | --- | --- | --- |
| KPINSET-IME | `stack_restore_rows` | KPINSET-IME-VIS | no stale blank band in `kpinset-ime-after.png`, `kpinset-ime-port-after.png` draws sp.py, full panel beside a visible editor |
| SETTINGS-IME-TERM | `stack_restore_rows` | SETTINGS-IME-TERM-VIS | the `zqx` echo in the terminal, from `term-ime-after.png` |
| IME-EOF-LAND | `completion_ime_rows`, `merged_flip_rows` | ACCEPT-IME-EOF-LAND-VIS | popup above the caret with at least two items readable, caret row visible, not clipped by the IME or the tab strip |

The three `-VIS` rows are MANUAL and unjudged until QA sees the frames, so the visual part of those behaviours is still unproven. They never count as Verified.

## Where the scripts live

`tools/qa/stack_restore_rows.sh`, `tools/qa/completion_ime_rows.sh`, `tools/qa/merged_flip_rows.sh` and the `Tested build` anchor step in `.github/workflows/qa-split.yml` live on main, having landed with the harness merge `43b2338`. Before that they lived on `kp-qa-work` only. A gate is dispatched from main against an APK built from the branch under test, and the `Tested build` line in `results.md` is what ties each row to that build run.

MANUAL rows are screenshot judgements and never count as Verified.
