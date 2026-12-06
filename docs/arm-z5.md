# Arm: Z5 - the looper drained before the palette

## Compile pre-flight (the rule in effect)

- compile-check run: **47653300605**, BUILD SUCCESSFUL
- SHA compiled: **614eb997000683b93018379232df0ca7c8d0c97d** (`614eb99`, branch `kp-z56`, which this branch is cut from)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ1EndFillDisposeTest,*DiffViewZ2PaletteAfterDisposeTest,*DiffViewZ5PaletteAfterLooperIdleTest
```

5 classes, 15 tests. Z2 is the undrained control in the same run, and it runs before Z5, so the drain cannot reach it.

## The one difference

Z5 is Z2's cell with `shadowOf(Looper.getMainLooper()).idle()` immediately before `setContent`. Same zero-thread
precondition, same `PaletteView("> ", "", false, "", listOf("alpha","beta"), 0)`, same `waitForIdle`, same row guard.

## Readings fixed before the run

- **Z2 hangs, Z5 IDLES** -> the carrier is queued main-looper work left by an off-thread write, and the fix is
  marshalling those writes to the main thread.
- **Z2 hangs, Z5 HANGS** -> the drain does not clear it; Z5b (drain plus `Snapshot.sendApplyNotifications()`) is the
  next cell, and a pending global snapshot apply notification is the remaining candidate.
- **Z2 IDLES** -> the control did not reproduce and the arm is void.

No product code changed.
