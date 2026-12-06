# The compose-idle factorial: S7Test against its two producers

Every number here comes from a JUnit XML artifact of the run named beside it, read per class. Nothing in this file
is a run verdict, and no number is quoted from a red arm's duration as if it were a measurement of anything but
the timeout it contains.

## The 2x2, every cell measured

`Chrome` is ChromeScreenshotTest, `DFE` is DiffViewEndFillTest, and the subject is S7Test. A population is the set
of classes in one filtered run; the filter was passed to `build.yml` as `test_filter`, and for the two `kp-pop-*`
branches the population is also written into `idle_bisect_classes.txt` so the artifact states its own question.

| Chrome | DFE | population | run | S7 result |
| --- | --- | --- | --- | --- |
| no | no | S7 alone | 47634024367 | 7 tests, 0 fail, 5.73s |
| yes | no | CS, S7 | 47630863704 | 7 tests, 0 fail, 0.60s |
| yes | no | k16 (17 classes, DFE absent) | 47626180263 | 7 tests, 0 fail, 0.54s |
| no | yes | DFE, S7 (twelve constructions) | 47630326747 | 7 tests, 0 fail, 4.08s |
| no | yes | DFE, S7 (one construction) | 47631324964 | 7 tests, 0 fail, 3.08s |
| yes | yes | CS, DFE, S7 | 47630406757 | 7 tests, 1 fail, 60.44s |
| yes | yes | CS, DFE, S7 (reversal attempt) | 47631321334 | 7 tests, 1 fail, 60.66s |
| yes | yes | CS, probe, DFE, S7 | 47631885140 | 7 tests, 1 fail, 60.55s |
| yes | yes | CS, DFE, probe, S7 | 47632640675 | 7 tests, 1 fail, 60.45s |
| yes | yes | CS, DFE, probe(trivial), S7 | 47632841421 | 7 tests, 1 fail, 60.66s |
| yes | yes | CS, DFE, sleep 2000ms, S7 | 47632845472 | 7 tests, 1 fail, 60.55s |
| yes | yes | CS, DFE, sleep 500ms, S7 | 47633395839 | 7 tests, 1 fail, 60.64s |
| yes | yes | CS, DFE, sleep 10000ms, S7 | 47633400052 | 7 tests, 1 fail, 60.45s |
| yes | yes | sleep 2000ms, CS, DFE, S7 | 47633373119 | 7 tests, 1 fail, 60.60s |
| yes | yes | k17 (18 classes, DFE present) | 47626528018 | 7 tests, 1 fail, 60.49s |
| yes | yes | full suite | 47629050054 (attempt 1) | S7 7/7, S8 9/9, S9 1/1 |

The sentence this table supports: **S7Test fails if and only if ChromeScreenshotTest and DiffViewEndFillTest have
both run before it, and neither producer alone is sufficient.** There is no main effect from either producer and
the effect is the interaction. Eleven runs sit in the red cell and not one of them differs.

## The two timing lines, which are why no filler could have mattered

- S7's suite time is 60.4-60.7s in every red arm and 0.5-4.1s in every green one. The 60s is the single failing
  method's idle timeout; nothing else in the class is slow.
- The gap from the previous suite's end to S7's start never exceeds 0.74s in any arm above. A class that sleeps
  500ms, 2000ms or 10000ms in that slot changes nothing, because there is no window in which the sleep acts.

## What this table does not say

- It does not say the mechanism. It says which populations produce the failure and which do not.
- It does not make any arm's green a mechanism green. Arms whose only difference from a red arm was a filler
  measured a population in which S7's answer is fixed, so they are null rather than confounded.
- The full-suite row is the only one with more than one failing method, and its 7+9+1 shape is a different
  question: the number of compose-rule classes behind the subject, not the identity of the producers.

`arm_factorial.csv` is the per-class read behind this table: arm, run, class, start, suite time, tests, failures,
gap from the previous suite's end, end.
