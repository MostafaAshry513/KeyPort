# Arm: the upper ladder at the body's own geometry, the pinned-box control, and the two isolating cells

## Compile pre-flight (the rule in effect)

- compile-check run: **47643581917**, BUILD SUCCESSFUL in 1m 23s
- SHA compiled: **1cfc3aa311a31b9eae2c6899dd53b4fe9a97d624**
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim from the workflow_dispatch input:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewEndFillTest,*DiffViewZScaffoldTest
```

Classes in scanner order:

1. `app.keyport.ide.A0RootSizeTest` - 1 test, no compose at all, prints the qualifier string BEFORE the pair
2. `app.keyport.ide.ChromeScreenshotTest` - 6 tests
3. `app.keyport.ide.DiffViewEndFillTest` - 6 tests
4. `app.keyport.ide.DiffViewZScaffoldTest` - 11 cells

24 tests in the population. The pair runs before the scaffold class, so every cell is measured after both producers.

## Why this arm exists

Run 47642580194's add-back ladder idled at every rung (f2 0.060s, p1 0.040s, p2 0.055s, p3 0.049s, p4 0.040s, p5
0.036s) while its control `a` hung at 60.057s. But those rungs ran at literals (48.dp / 420.dp / 400.dp) that were
asserted, not derived: the body computes its sizes from its constraints, and at a 360x640dp root it would produce
48.dp / 344.dp / 588.dp. So that ladder can only say that AT THAT GEOMETRY the scaffolding idles. It cannot
exonerate the scaffolding at the roots that matter, and it is recorded that way rather than as "the scaffolding is
not the trigger".

## Cells

| cell | what it is |
| --- | --- |
| a0 | prints the qualifier string, BoxWithConstraints' maxWidth/maxHeight, LocalConfiguration's screenWidthDp/screenHeightDp, the density, and the derived topPad/maxH/w - AFTER the pair |
| a | intact `PaletteView` - the control. Must hang or the run is void |
| f2 | the rows alone, tagged row box at an explicit 30dp floor |
| p1 | + the outer `Box(fillMaxSize, TopCenter)` |
| p2 | + the panel Column, sizes computed by the body's own expressions from `LocalConfiguration` |
| p3 | + `background(Pal.panel)` and the `weight(1f, fill = false)` Column |
| p4 | + the header Row |
| p5 | + both backgrounds |
| g1 | the INTACT `PaletteView` inside `Box(Modifier.size(420.dp, 400.dp))` - both dimensions pinned |
| q2 | p5 with the panel width forced to 560.dp - the width paletteBare ran at and hung |
| k2 | the full body with `BoxWithConstraints` replaced by a plain `Box` and the same configuration-derived sizes; the LaunchedEffect, the verticalScroll, both onSizeChanged writes, the per-row clickable and background, the header Row, the hint and the close button all present |

## Pre-registered readings

- **a idles** -> the pair did not reproduce; the run is void and nothing else in it is read.
- **g1 idles while a hangs** -> geometry is the variable whatever the root is doing. Side-by-side c pinned only the
  width to 800dp and left the height to the root, which is why it could not answer this; a half-pinned box is not a
  geometry control.
- **g1 hangs** -> geometry is dead as the sole variable, and q2 and k2 carry the question with it narrowed.
- **q2 hangs** -> the wide panel alone flips idle to hang, and the width is the lever.
- **q2 idles** -> the width is not it, and k2's answer decides whether BoxWithConstraints is necessary.
- **k2 idles** -> BoxWithConstraints is necessary for the hang. Combined with g/h/i/j of 47641062589 (each construct
  removed singly, all still hanging) that reads: BoxWithConstraints plus a jointly-sufficient set of constructs, no
  single one of which is necessary.
- **k2 hangs** -> BoxWithConstraints is not necessary either, and the trigger is among the constructs as a group.
- **p2..p5 hang at the body's geometry** -> the previous arm's idles were an artifact of the wrong numbers, and the
  scaffolding is back in the suspect list with the rung that hangs named.
- **a0's qualifiers differ from A0's** -> the display configuration changed across the pair. Recorded as evidence,
  not as the arm's premise.

## What was dropped, and on whose evidence

A cell that set the qualifiers explicitly to the pre-pair value (a1) was specified and then dropped: QA showed that
Chrome's last method is 411x891 portrait rather than the landscape value, that 802x360 is already known to idle
(Chrome's own paletteLandscape and paletteLandscapeSel11 compose this PaletteView at that config and passed at
0.188s and 0.306s in the same JVM), and that DFE has no qualifiers and runs between Chrome and the subject. A leak
hypothesis that needs a middle method to stick has no mechanism, so the question is asked by g1 instead - geometry
with both dimensions pinned - and A0/a0 keep the qualifier prints as evidence.

## The lesson, recorded because it is the third variant of the same failure today

The pre-dispatch check catches aliases and duplicate top-level functions because those are textual. It cannot catch
arithmetic, because arithmetic needs the value. A number that was assumed rather than computed is the same disease
as a filter that lives only in a dispatch string, and it cost this arm one dispatch to find out.
