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

## The floor: the classes share one sandbox (measured, not assumed)

Run 47634837048, three classes, both assertions green:

    MARKER_WRITE_Aaa loader=AndroidSandbox$SdkSandboxClassLoader@51a9ad5e pid=0
    MARKER_READ_Zzz  loader=AndroidSandbox$SdkSandboxClassLoader@51a9ad5e pid=0
    seen=[AaaSandboxMarkerWriteTest, ChromeScreenshotTest]

The loader hash is identical at the write and at the read, and ChromeScreenshotTest - the class with per-method
`qualifiers`, the one that could have been in a different sandbox - is visible to a reader with no qualifiers. So
three different `@Config` shapes do not produce three classloaders, and every cross-class result in this table
stands on a floor that is now measured. The carrier of the effect is ordinary JVM state, not a classloader boundary.

## The rule-holder count is not the variable (measured at the lever)

`compose_rule_holders_before_s7` is 3 in k17 (1 failure) and 3 in the full suite (7 failures) - the same number with
different counts. kp-pop-c then varied it directly: Chrome + DFE + ArabicInputTest + BannerWrapTest + S7, three rule
holders before the subject, S7 at 1 failure in 60.57s (47635032389). The prediction was written down before the run.

## The magnitude has a dose, and S8 shows it

kp-pop-b (47634867245), Chrome + DFE + S7 + S8, four classes: S7 at 1 failure of 7, S8 at 2 failures of 9. In the
full suite S8 fails 9 of 9. So a class's failure COUNT scales with the population rather than being switched on by
the pair, and S8 has a shape at four classes that S7 does not. Recorded under its own heading: S8 runs after S7, so
it cannot move S7's count.

## What is left

`capture_calls_in_population` is the only derived column that separates the one-failure cell (3 call sites) from the
full suite (10 call sites). kp-captures (47635557370) varies it alone: seven captures, no compose rule, no
setContent, in the slot before S7. Its population performs 13 captures through 4 call sites, and both numbers are
written into the branch so the column cannot be quoted without them.

## The guard, not the reproduction

DiffViewWorkerWriteTest (47634840668) is green alone: one state, one worker write, one composition, 1 test, 6.145s.
It is not the reproduction and must not be quoted as one - the defect needs the ordering. It is the row that goes red
the day the publish becomes unsafe, and the only row on the board with no ordering and no timing in it.
