# Arm: Z6 and Z7 - the write removed, the work held

## Compile pre-flight (the rule in effect)

- compile-check run: **47653300605**, BUILD SUCCESSFUL
- SHA compiled: **614eb997000683b93018379232df0ca7c8d0c97d** (`614eb99`, branch `kp-z56`, which this branch is cut from)
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewZ6PlainFieldEndFillTest,*DiffViewZ7PaletteAfterPlainFieldTest
```

4 classes, 14 tests: A0 (1), Chrome (6), Z6 plain-field end-fill (6), Z7 palette after it (1).

## Why this population and not the earlier one

Z7's predecessors here are Chrome plus one producer - the same shape Z2 had in 47652001429 (Chrome + Z1). Z4 is not a
same-route control: its predecessors were Chrome + Z1 + Z2 + Z3, including a 60s hang and a second full producer. So
Z7 against Z2 varies exactly one thing: a plain-field holder where Z1's holder was `mutableStateOf`.

Z6 itself is Z1 with the field changed and nothing else: the same six bodies, the same single-thread executor named
`kp-diff`, the same 5000ms spin for `st.diff`, the same `@After` disposing and asserting the count reaches 0, and the
field is `@Volatile` so the spin can see the worker's write.

## Readings fixed before the run

- **Z7 IDLES** -> the off-thread `mutableStateOf` write is the carrier. The app fix is a main-thread hand-off inside
  `DiffViewState`, verified by the full 66-class suite and not by a filtered arm.
- **Z7 HANGS** -> the write is not the carrier; the diff work itself (or something else the producer does) is, and the
  s-arm's question becomes the live one.
- **Z6 failing any of its own six tests** -> the plain-field holder is not DFE and Z7 is unread.
- **Z6's dispose assertion red** -> the count did not reach 0 and Z7 is unread.

## Instrumentation

`KPDIFF BEFORE <method> count=N`, `KPDIFF DISPOSE left=N`, `KPDIFF AFTER <method> count=N` from Z6's single
`@After`; `KPDIFF BEFORE z7 count=N` before Z7 composes, with the count and thread names in the assertion message.

No product code changed. The `DiffView.kt:60` leak stays noted and untouched.
