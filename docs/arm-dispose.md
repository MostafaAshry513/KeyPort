# Arm: the end-fill producer, disposing and leaving

## Compile pre-flight (the rule in effect)

- compile-check run: **47651779138**, BUILD SUCCESSFUL
- SHA compiled: **a0d9ae4e7a287c5ba0a341c0bd125cb66cc98ddd** (`a0d9ae4`, the head of `kp-dispose` when the pre-flight ran)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim from the `test_filter` workflow_dispatch input:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ1EndFillDisposeTest,*DiffViewZ2PaletteAfterDisposeTest,*DiffViewZ3EndFillLeaveTest,*DiffViewZ4PaletteAfterLeaveTest
```

Classes in scanner order, 21 tests:

1. `app.keyport.ide.A0RootSizeTest` - 1 test, no compose, prints the qualifier string before anything runs
2. `app.keyport.ide.ChromeScreenshotTest` - 6 tests, producer one
3. `app.keyport.ide.DiffViewZ1EndFillDisposeTest` - 6 tests, producer two, disposing variant
4. `app.keyport.ide.DiffViewZ2PaletteAfterDisposeTest` - 1 cell, intact palette after the disposing producer
5. `app.keyport.ide.DiffViewZ3EndFillLeaveTest` - 6 tests, producer two, leaving variant
6. `app.keyport.ide.DiffViewZ4PaletteAfterLeaveTest` - 1 cell, intact palette after the leaving producer

`DiffViewEndFillTest` is NOT in the filter. It leaks six threads and would poison every cell after it; the dispose
half has to run first, on a JVM where nothing has leaked yet.

## The tree facts this arm rests on

| fact | where |
| --- | --- |
| the diff job starts in the constructor | `DiffView.kt:63` `init { reload() }` |
| one single-thread executor per state, thread named `kp-diff` | `DiffView.kt:60` |
| `diff` and `status` are Compose state | `DiffView.kt:46`, `DiffView.kt:48` |
| the job is submitted to that worker | `DiffView.kt:77` |
| the worker writes both state values from its own thread | `DiffView.kt:82`, `:83`, `:86`, `:87`, `:92`, `:93` |
| only `dispose()` shuts the worker down | `DiffView.kt:69-72` |
| the app disposes on close | `MainActivity.kt:1820`, `MainActivity.kt:3757` |
| the end-fill producer never disposes | `DiffViewEndFillTest.kt`, no `dispose` anywhere in the class |

So the producer leaves one live thread per state it builds, and those threads write Compose state off the main
thread, outside the test clock and outside any snapshot the harness controls.

## The one variable

Z1 and Z3 extend one abstract base (`EndFillBody`) holding the six end-fill bodies verbatim - the same fixtures, the
same windows 17/13/11, the same assertions and messages as `DiffViewEndFillTest`. The difference between them is one
`@After`:

- `DiffViewZ1EndFillDisposeTest.disposeEverything()` disposes every state the test built, clears the list, then polls
  for the kp-diff count to reach zero and asserts that it did. That assertion is the control: it goes red if
  `dispose()` does not stop the thread.
- `DiffViewZ3EndFillLeaveTest` has no `@After`. Nothing else differs.

Z2 and Z4 are the same cell - the intact `PaletteView` with the row-height guard - one after each producer.

## Instrumentation, so a result is attributable

- Every cell prints `KPDIFF BEFORE <method> count=N` and `KPDIFF AFTER <method> count=N`, counting live threads
  named exactly `kp-diff`.
- Z2 asserts the count is **zero** before it composes. A hang there can only be attributed to the absence of the
  threads if there were none to begin with, and the message carries the count and the thread names when it is not
  zero.
- Z4 asserts the count is **above zero** before it composes. If that goes red, the leaving variant did not leak and
  the pair is void - which is itself the answer, and the message carries the count and the names.
- The dispose poll window is **5000ms**, the harness's own: the end-fill fixtures spin-wait up to 5000ms for their
  worker, so a state disposed mid-diff may legitimately hold its thread longer than a shorter window would allow. The
  poll prints every count that changes and the count it reached at the end, so a slow exit cannot be mistaken for a
  leak.
- The guard is `textGuard` from `TestGuards.kt`, the same `h >= 30.dp` assertion cell `a` used in 47647525117. The
  tagged guard cannot run here: the product palette's rows carry no `testTag` (`Chrome.kt:164-175`).

## Readings fixed before the run

- **Z1 6/6 pass, then Z2 IDLES** -> the surviving kp-diff threads are the carrier, and the fix is an `@After` in
  `DiffViewEndFillTest`. Say it in these words in the record: *the seventeen failures are a HARNESS bug - real,
  expensive and ours, but not something a user can hit* - because DFE never disposes the states it builds, and the
  afternoon was spent treating a test teardown defect as a product symptom.
- **Z1 6/6 pass, then Z2 HANGS, with Z3/Z4 also hanging** -> the carrier is the off-thread state write rather than
  the surviving thread, and the fix is in `DiffViewState`.
- **Z3 or Z1 failing any of its own six tests** -> that variant is not DFE and the arm is void; nothing after it is
  read.
- **Z1's dispose assertion red** -> `dispose()` does not stop the worker. Real finding about the product, and it
  makes Z2's zero-thread precondition false, so Z2 is unread.
- **Z2's zero-thread precondition red** -> Z1's dispose did not clear the threads; the message names them.
- **Z4's above-zero precondition red** -> Z3 did not leak; the leave half is not the leak variant and the pair is
  void.

## Notes carried, not fixed

`DiffView.kt:60` gives every `DiffViewState` its own executor and nothing shuts it down except `dispose()`. That is an
app-side thread leak when a state is dropped without a close, and a test-side leak in any test that builds one. It is
noted here and untouched: no product code changes during this investigation.

## Result: run 47652001429, attempt 1, read from the XML and not the exit code

Arm head `ea85b5a` (the compiled `a0d9ae4` plus this document). Population 6 classes, 21 tests.

| class | result |
| --- | --- |
| `A0RootSizeTest` | 1/1 pass 2.302s. `en-rUS-ldltr-sw320dp-w320dp-h470dp-normal-notlong-notround-nowidecg-lowdr-port-notnight-mdpi-finger-keyssoft-nokeys-navhidden-nonav` - the same string as every earlier arm |
| `ChromeScreenshotTest` | 6/6 pass 4.992s (welcomePortrait 4.072, welcomeLandscape 0.215, paletteLandscapeSel11 0.181, statusLandscape 0.144, paletteLandscape 0.141, palettePortrait 0.239) |
| `DiffViewZ1EndFillDisposeTest` | 6/6 PASS 0.356s. Every cell printed `KPDIFF BEFORE <method> count=0`, `KPDIFF DISPOSE left=0`, `KPDIFF AFTER <method> count=0` |
| `DiffViewZ2PaletteAfterDisposeTest` | FAIL 60.073s, `AppNotIdleException: Compose did not get idle after 10214801 attempts in 60 SECONDS`. Its pre-compose assertion PASSED: `KPDIFF BEFORE z2 count=0` is in the XML |
| `DiffViewZ3EndFillLeaveTest` | 6/6 PASS 0.254s. Counts per cell: 0 to 3, 3 to 4, 4 to 7, 7 to 8, 8 to 11, 11 to 12 |
| `DiffViewZ4PaletteAfterLeaveTest` | FAIL 60.055s, `AppNotIdleException`, 10657741 attempts. `KPDIFF BEFORE z4 count=12` |

### What it says

The pre-registered branch was "Z1 green, Z2 hangs, Z3/Z4 also hang -> the carrier is the off-thread state write
rather than the surviving thread". That is the branch that fired, and the thread numbers make it sharp: **0 live
kp-diff threads and 12 live kp-diff threads both hang**, at 10.21M and 10.66M attempts. The surviving threads are
not the carrier, and dispose - which demonstrably works, its own control held in all six cells - does not retract what
the threads already wrote.

So the stronger sentence is NOT earned and is not written: this is not a test-teardown defect. The leak at
`DiffView.kt:60` is real and still worth fixing on its own; it is not the cause.

### Corrections the numbers force

- **DFE builds twelve states, not six**: 3+1+3+1+3+1 across its six methods, which is why Z3's counts run 0, 3, 4, 7,
  8, 11, 12. A leaving-half control asserting exactly six would be red on this evidence; the true positive control is
  "count > 0 and strictly increasing", which Z3 already prints per cell, or an exact 12.
- **Z2 reports its own precondition before the rule can block it**, because the print and the zero-thread assertion
  run before `setContent`. That is the property QA asked for, and this run confirms it: the number survived a hang at
  the rule's idle.

### Still to separate, and separable without touching product code

The six diffs run on worker threads while `DiffView.kt:82-93` writes Compose state from those threads. Two candidates:

1. **Pending main-looper or snapshot work** from an off-thread write. Test: Z5 = Z2 with
   `shadowOf(Looper.getMainLooper()).idle()` immediately before `setContent`. Idles = this is the carrier, and the
   product fix is to marshal those writes to the main thread.
2. **The write itself versus the work.** Test: a producer that runs the same six diffs and lands the result in a plain
   field instead of `mutableStateOf`. Work held constant, write removed.

### If the fix is applied, two consequences belong with it

- **The fix has to be ONE commit.** The moment DFE stops poisoning the JVM, `S7Test`, `S8Test` and `S9Test` go green,
  and main's vanished check (`7e7601e`) exits 1 when a strict expected red stops failing. So the fix commit must also
  empty `EXPECTED` and drop the `RtlScreenshotTest` INTERMITTENT entry if that clears too. A `CENSUS_VERDICT=missing`
  red on that commit is the fix announcing itself, not a regression.
- **The claim needs the full suite.** "The seventeen failures are a harness bug" is a statement about 66 classes; a
  filtered population of six cannot establish it. The verification is one full-suite dispatch on the fix: zero
  failures, census green, empty `EXPECTED`. Until that run, the wording is "a filtered population went green after
  the teardown" and no stronger.
