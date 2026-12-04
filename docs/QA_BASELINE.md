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

The figures for runs 47239435075 and 47239441607 stay as recorded above (9/9, and 8 PASS / 1 MANUAL / 0 FAIL). When citing the next gate, use the form "11 rows, 9 PASS / 2 MANUAL / 0 FAIL".

## Visual clauses QA has not judged yet

Three PASS rows carry a visual clause whose frames QA has not seen. QA is splitting each into its own MANUAL row:

| Row | Script | Visual clause |
| --- | --- | --- |
| KPINSET-IME | `stack_restore_rows` | no stale blank band in `kpinset-ime-after.png`, and `kpinset-ime-port-after.png` draws sp.py |
| SETTINGS-IME-TERM | `stack_restore_rows` | the `zqx` echo in the terminal, from `term-ime-after.png` |
| IME-EOF-LAND | `completion_ime_rows` | popup above the caret with at least two items readable, caret row visible, not clipped by the IME or the tab strip |

Until the split lands and the frames are judged, those PASSes cover only the asserted part (IME state, caret status, saved-file greps). The visual part is unproven, so none of the three is visual evidence yet.

## Where the scripts live

`tools/qa/stack_restore_rows.sh`, `tools/qa/completion_ime_rows.sh` and the `Tested build` anchor step in `.github/workflows/qa-split.yml` are on `kp-qa-work`, not on main yet. A gate is dispatched from that branch against an APK built from main, which is what makes the `Tested build` line the only tie between the rows and a commit.

MANUAL rows are screenshot judgements and never count as Verified.
