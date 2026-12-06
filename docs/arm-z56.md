# Arm: is the carrier the off-thread write, or the diff work?

## Compile pre-flight (the rule in effect)

- compile-check run: **47652857105**, BUILD SUCCESSFUL
- SHA compiled: **f909ffb** on `kp-z56` (cut from `kp-dispose` at `9a86126`, so it carries the dispose arm's Z1)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim from the `test_filter` workflow_dispatch input:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ1EndFillDisposeTest,*DiffViewZ5PaletteAfterLooperIdleTest,*DiffViewZ6PlainFieldEndFillTest,*DiffViewZ7PaletteAfterPlainFieldTest
```

6 classes, 21 tests, in scanner order: A0 (1), Chrome (6), Z1 disposing end-fill (6), Z5 palette after the looper
drain (1), Z6 plain-field end-fill (6), Z7 palette after the plain-field producer (1).

`DiffViewEndFillTest` is out of the filter again, for the same reason as the last arm: it leaks and would poison every
cell after it.

## What the last arm left standing

Run 47652001429: Z1 6/6 pass with `KPDIFF DISPOSE left=0` in every cell, then Z2 hung at 10.21M attempts with
`KPDIFF BEFORE z2 count=0`, and Z4 hung at 10.66M with count=12. Zero threads and twelve threads both hang, so the
surviving threads are not the carrier and dispose cannot retract what a thread already wrote. What is left is what
the producer did while those threads were alive:

1. it wrote Compose state (`diff`, `status` - `DiffView.kt:46`, `:48`) from a worker thread (`DiffView.kt:82-93`),
   which can leave recomposition or snapshot work pending that no later `waitForIdle` settles;
2. it ran six real diffs, which is work of its own.

## Cells

| class | what it is |
| --- | --- |
| `DiffViewZ1EndFillDisposeTest` | the producer as before: six bodies, dispose, count reaches 0 |
| `DiffViewZ5PaletteAfterLooperIdleTest` | **Z2's cell with `shadowOf(Looper.getMainLooper()).idle()` immediately before `setContent`.** Same zero-thread precondition, same `PaletteView("> ", "", false, "", listOf("alpha","beta"), 0)`, same `waitForIdle`, same row guard |
| `DiffViewZ6PlainFieldEndFillTest` | **the same six diffs, the same teardown, with the holder's `diff` and `status` as plain fields.** `PlainDiffState` is a test-local copy of `DiffViewState` with the Compose state removed: same worker, same thread name, same `reload()`, same `handleKey()`, same `dispose()` |
| `DiffViewZ7PaletteAfterPlainFieldTest` | Z2's cell after Z6: same precondition, same palette, same guard |

Between Z1 and Z6 the holder's two state fields are the only difference - the work, the fixtures, the windows and the
assertions are identical, so the pair holds the work constant and varies the write.

## Readings fixed before the run

- **Z5 IDLES** -> the carrier is pending main-looper or snapshot work left by an off-thread write, and the product fix
  is to marshal those writes to the main thread.
- **Z5 HANGS, Z7 IDLES** -> the carrier is the `mutableStateOf` write specifically: an app defect in `DiffViewState`,
  not anything the harness does.
- **Z5 AND Z7 HANG** -> the write is not the carrier either, and the s-arm's question (bare content after the pair)
  becomes the live one again.
- **Z1 or Z6 failing any of its own six tests** -> that producer is not DFE and the cell after it is unread.
- **Z5 or Z7 failing its zero-thread precondition** -> the message carries the count and the thread names; the cell
  after it is unread.

## Instrumentation

Every cell prints `KPDIFF BEFORE <method> count=N`, and Z6 prints `KPDIFF DISPOSE left=N` and
`KPDIFF AFTER <method> count=N` from its single `@After` (one `@After`, not two, because JUnit does not order several
and an AFTER line printed before the dispose would report the wrong number). Z5 prints the count after the looper
drain as well, so the drain is visible in the XML even if the composition that follows hangs.

No product code has been changed. The `DiffView.kt:60` leak stays noted and untouched.
