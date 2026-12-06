# Arm: the fix's red-first pair

## Compile pre-flight (the rule in effect)

- compile-check run: **47654245099**, BUILD SUCCESSFUL
- SHA compiled: **9f0d41de82ea1055189d286c34cd88f334453c6f** (`9f0d41d`)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ1EndFillDisposeTest,*DiffViewZ2PaletteAfterDisposeTest
```

4 classes, 14 tests: A0 (1), Chrome (6), Z1 (6), Z2 (1).

## The fix under test

One file, one seam: `DiffViewState.reload()` in `DiffView.kt`. The worker computes exactly as before and the result
is published inside `Snapshot.withMutableSnapshot { diff = ...; status = ...; clampTop() }`.

A `Handler(Looper.getMainLooper())` post was rejected on a measurement, not a preference: the six end-fill bodies
spin on `st.diff` from the test thread with a 5000ms deadline, and under Robolectric that thread IS the main looper
thread, so a posted runnable cannot run while the spin sleeps, `diff` stays null and `st.diff!!` throws. The snapshot
boundary keeps the write synchronous for the reader and still commits it as a change the recomposer can observe.

## Red first, then green

- RED: Z2 in 47652001429 on the unfixed tree - HUNG 60.073s, `AppNotIdleException`, count=0 printed before the rule
  could block. Same class, same filter shape, same predecessor.
- GREEN: Z2 here. It idles only if the published-through-a-snapshot state no longer leaves the composition unsettled.

## Readings fixed before the run

- **Z1 6/6 pass and Z2 IDLES** -> the fix works. Next is the full 66-class suite on this branch with `EXPECTED`
  untouched, failures counted from the XML, and only a zero count licenses emptying `EXPECTED`.
- **Z1 6/6 pass and Z2 HANGS** -> the snapshot boundary is not sufficient; the next seam is the Handler post with the
  fixtures' spin changed to pump the looper, in the same commit, and the header will name the changed route.
- **Z1 fails any of its six tests** -> the fix broke the producer; the arm is void and the failure message says which
  body and why.
- A filtered dispatch can exit green: the census does not run when `test_filter` is set, so a green here is never a
  census pass.
