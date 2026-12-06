# Arm: Z5b - the drain plus a snapshot notification

## Compile pre-flight (the rule in effect)

- compile-check run: **47653300605**, BUILD SUCCESSFUL
- SHA compiled: **614eb997000683b93018379232df0ca7c8d0c97d** (`614eb99`, branch `kp-z56`, which this branch is cut from)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ1EndFillDisposeTest,*DiffViewZ2PaletteAfterDisposeTest,*DiffViewZ5bPaletteAfterSnapshotNotifyTest
```

5 classes, 15 tests. Its own dispatch, never in the same class as an undrained cell, because both the drain and the
notification are global mutations.

## The one difference from Z5

Z5b is Z5 plus `Snapshot.sendApplyNotifications()` after the drain.

## Readings fixed before the run

- **Z5b IDLES while Z5 hung** -> a pending global snapshot apply notification is the carrier, and the fix is calling
  `sendApplyNotifications` after the off-thread write - inside `DiffViewState`, not in the harness.
- **Z5b HANGS** -> neither the looper queue nor the snapshot notification is the carrier.
- **Z2 IDLES** -> the control did not reproduce and the arm is void.

No product code changed.
