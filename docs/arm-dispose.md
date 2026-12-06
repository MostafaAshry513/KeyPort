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
