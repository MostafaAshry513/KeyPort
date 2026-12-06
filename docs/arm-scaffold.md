# Arm: add-back from the one idling cell

## What this arm is

Removal cannot localise a second, independent trigger: every removal that leaves the hang is equally consistent
with a trigger in whatever remains. This arm goes the other way. It starts from the one cell in the whole
investigation that idled under the ChromeScreenshotTest + DiffViewEndFillTest pair and puts the scaffolding back
one construct at a time. The rung where the hang first appears names the trigger.

## The idling base, stated correctly

Cell f of run 47641062589 (0.071s) is the base. It is NOT void. `rule.waitForIdle()` returned before the assertion
ran and `onNodeWithText("alpha")` found the node, so the composition reached idle and the subject was composed.
What failed was the height guard: 15.0dp is the unmerged Text node with the padding sitting outside it, because the
real row's `.clickable` merges its descendants and its bounds include the padding. That is a measurement-semantics
error in the guard, not a vacuous pass, and the same cell in the same run is the only idle under the pair.

## Compile pre-flight (the rule in effect)

- compile-check run: **47642402302**, BUILD SUCCESSFUL in 56s
- SHA compiled: **0bad1b14307a9cba73d72a713263c2d45e20b2b9**
- the arm head is that SHA plus this document, so the tree measured is the tree that compiled

## Population

Dispatch filter, verbatim from the workflow_dispatch input:

```
*ChromeScreenshotTest,*DiffViewEndFillTest,*DiffViewZScaffoldTest
```

Classes in scanner order, with their test counts:

1. `app.keyport.ide.ChromeScreenshotTest` - 6 tests
2. `app.keyport.ide.DiffViewEndFillTest` - 6 tests
3. `app.keyport.ide.DiffViewZScaffoldTest` - 7 cells

19 tests in the population. The pair runs before the scaffold class (C < D, and EndFill < Z), so the arm is
measured after the two producers, exactly as the defect requires.

## Cells

| cell | what it is |
| --- | --- |
| a | intact `PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0)` - the control |
| f2 | the rows alone: `Column(fillMaxSize)` with tagged, height-floored rows |
| p1 | + `Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter)` |
| p2 | + `Column(padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp))` |
| p3 | + `background(Pal.panel)` and `Column(Modifier.weight(1f, fill = false))` around the rows |
| p4 | + the header Row: outer `Row(fillMaxWidth)`, inner `Row(weight(1f).padding(10.dp))`, three Monospace Texts at 15.sp |
| p5 | + `background(Pal.line)` on the header Row and `background(if (headerSel) Pal.sel else Color.Transparent)` on the field Text |

Guards: f2..p5 assert the tagged row box (`palette-row-0`) is >= 30dp; a asserts the `alpha` node is >= 30dp. No
cell can pass vacuously, and f2..p5 read the row box itself rather than the Text node inside the padding.

Per-cell diffs, rung against rung and against the source body: `docs/cell-diffs-scaffold.md` on this branch.

## Pre-registered readings, written before dispatch

- **a idles** -> the pair did not reproduce in this run; the run is void and nothing else in it is read.
- **f2 hangs** -> the repair changed the subject. The 15dp rows were not incidental, and nothing above f2 is read
  until that is explained.
- **f2 idles, p1 hangs** -> the outer `Box(fillMaxSize, TopCenter)` around the rows is the first rung that arms it.
- **p2 hangs** -> the width/heightIn-bounded Column is the trigger: a measure-dependent layout with a fixed size.
- **p3 hangs** -> `weight(1f, fill = false)` inside a heightIn-bounded Column, or `background(Pal.panel)`. QA's first
  bet is here: it is the one measure-dependent layout left once BoxWithConstraints is gone, and FindBarView has none
  of p1, p2 or p3 while it does have backgrounds and Monospace texts.
- **p4 hangs** -> the header Row, with its inner `weight(1f)`.
- **p5 hangs** -> the two backgrounds.
- **p5 idles and a hangs** -> the trigger is in what the full body has and p5 lacks: BoxWithConstraints and its
  constraint reads, the LaunchedEffect, the verticalScroll, the per-row clickable/onSizeChanged/background, the
  close button, the hint. The next cell is then the full body with the BoxWithConstraints-derived values replaced
  by constants, which is the only way to put BoxWithConstraints back without the four constructs.

## What was dropped from the earlier plan, and why

l (no header Row), m (no backgrounds) and n (no outer Box) are subsumed: the add-back ladder answers each of them
by construction, and dispatching them as removals would repeat the method that cannot localise a second trigger.

k was checked against the source before dispatch, as asked. `paletteBare` (cell j of 47641062589) already replaces
the BoxWithConstraints-derived sizes with constants - its body reads `Box(modifier.fillMaxSize())` with
`if (480.dp < 480.dp)` / `480.dp` / `800.dp` - so j is not evidence about BoxWithConstraints itself, but it is
evidence that constants for those values do not disarm the hang even with the constructs removed. k is therefore
held back rather than dispatched as a near-duplicate: it becomes the right cell only if p5 idles, where it is the
only way to put BoxWithConstraints back on its own.
