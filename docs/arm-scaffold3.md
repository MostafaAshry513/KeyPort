# Arm: add-back, one construct at a time, from the idling base

## Compile pre-flight (the rule in effect)

- compile-check run: **47647384791**, BUILD SUCCESSFUL in 54s
- SHA compiled: **6212d0c0d6e44a69d9254abff6001b32923443a5**
- the arm head is that SHA plus this document

## Population

Dispatch filter, verbatim from the workflow_dispatch input:

```
*A0RootSizeTest,*ChromeScreenshotTest,*DiffViewEndFillTest,*DiffViewZScaffold3Test
```

Classes in scanner order:

1. `app.keyport.ide.A0RootSizeTest` - 1 test, no compose, prints the qualifier string BEFORE the pair
2. `app.keyport.ide.ChromeScreenshotTest` - 6 tests
3. `app.keyport.ide.DiffViewEndFillTest` - 6 tests
4. `app.keyport.ide.DiffViewZScaffold3Test` - 9 cells

22 tests in the population. The pair runs before the subject, as the defect requires.

## Where the boundary is, from run 47643786764

p5 - the whole scaffolding at the body's real geometry (topPad 4.0dp, maxH 462.0dp, w 304.0dp at a 320x470dp mdpi
root) - IDLED. k2 - the full body with BoxWithConstraints replaced by a plain Box - HUNG. So the trigger is among
the six constructs k2 has and p5 does not: the per-row background, the extra outer fillMaxSize Box, the per-row
clickable, the verticalScroll, the two onSizeChanged writes, and the LaunchedEffect that reads them.

Two negatives from the same run narrow it further and are not reopened: g1 hung with both dimensions pinned to
420x400, so geometry is not the sole variable; and the qualifier strings before and after the pair are identical, so
the display configuration does not change and the leak hypothesis is closed on evidence.

## Cells

| cell | what it adds to the idling base |
| --- | --- |
| a | intact `PaletteView` - the control. Must hang or the run is void |
| r1 | the per-row `.background(if (i == selected) Pal.sel else Color.Transparent)` |
| r2 | an extra `Box(Modifier.fillMaxSize())` between the TopCenter Box and the panel Column |
| r3 | the per-row `.clickable { }` |
| r4 | `verticalScroll(rememberScrollState())` on the rows Column |
| r5 | both `onSizeChanged` writes: `viewH` on the rows Column, `rowH` on row 0 |
| r6 | the `LaunchedEffect(selected, viewH, rowH)` together with both size keys (dead without them) |
| r7 | ALL of the above - must hang, or the flags are not faithful to the source and every rung above is unread |
| z0 | last: qualifier string compose-free before any composition, BoxWithConstraints values printed inside the lambda before `waitForIdle` |

r1 and r2 come first because q2 removed the width as the explanation for paletteBare's hang in 47643786764, which
leaves the per-row background and the extra outer Box as its only remaining differences. If paletteBare's hang has a
different trigger from the scaffold's, r1 or r2 is where it would show.

## Necessary versus sufficient, stated so the two families cannot be read as inconsistent

The removal arms (g, h, i, j of 47641062589) each took ONE construct out of the full body and it still hung. That
tests NECESSARY: none of the effect, its keys, the scroll or the clickable is necessary on its own. These cells put
ONE construct into an idling base. That tests SUFFICIENT: the first cell that flips idle to hang names something
that can trigger it. Both can be true at once. If r3 hangs while h hung, the clickable can trigger the hang and is
not the only thing that can - that is a finding about the mechanism, not a contradiction between arms.

## Pre-registered readings

- **a idles** -> the pair did not reproduce; void, nothing else read.
- **r7 idles** -> the flags are not faithful to the source; every rung above is unread and the arm is void.
- **r1 hangs** -> the per-row background is sufficient. Same for r2, r3, r4, r5, r6 - each names itself.
- **several hang** -> the mechanism has more than one sufficient entry point; record the whole set, not the first.
- **none hang while a and r7 hang** -> no single construct is sufficient, and the trigger needs a combination; the
  next arm is then the pairs inside the set that hung in r7.
- **z0's qualifier string differs from A0's** -> recorded as evidence; it was not expected, since the same two
  strings were identical in 47643786764.

## Result: run 47647525117, attempt 1, read from the XML and not the exit code

Population: A0RootSizeTest 1/1 pass 2.211s, Chrome 6/6 pass 5.356s, DFE 6/6 pass 0.284s, scaffold 9 cells / 5
failures / 300.510s. The build exits red by construction on a filtered arm, because main's census requires >= 66
classes; the arm is read from `unit-test-reports` only.

| cell | result |
| --- | --- |
| a intact PaletteView | HUNG 60.071s, AppNotIdleException |
| r1 per-row background | PASS 0.063s |
| r2 extra outer fillMaxSize Box | PASS 0.057s |
| r3 per-row clickable | PASS 0.055s |
| r4 verticalScroll | HUNG 60.060s, AppNotIdleException |
| r5 both onSizeChanged writes | HUNG 60.046s, AppNotIdleException |
| r6 effect + both size keys | HUNG 60.049s, AppNotIdleException |
| r7 all flags on | HUNG 60.050s, AppNotIdleException |
| z0 root report | PASS 0.058s, printed |

r7 hung, so the flags are faithful to the source and the rungs are readable. z0's numbers repeat 47643786764's
exactly: 320x470dp mdpi, topPad 4.0dp, maxH 462.0dp, w 304.0dp, and the qualifier string before and after the pair
is the same string.

**Three constructs are each individually sufficient, inside the panel scaffolding**: the verticalScroll, the two
onSizeChanged writes, and the effect with its keys. The qualifier is load-bearing - every rung still carries the
panel Column with `heightIn(max)`, the `weight(1f, fill = false)` child and the header Row, so none of these
three was ever measured as a bare construct. The s-arm exists to remove that scaffolding. The clickable, the per-row background and the extra outer Box are inert. Because r5
hangs with neither the effect nor the scroll present, the LaunchedEffect is not required to arm the hang - writing
viewH and rowH is enough by itself. Read together with the removal arms (g, h, i, j of 47641062589, each still
hanging), the picture is several sufficient paths and no necessary one, which is a finding about the mechanism
rather than a contradiction between arms.

`heightIn(min = 30.dp)` and `testTag` are exonerated here: r1, r2 and r3 all idle with both in the row chain.

The mechanism, stated as the cells support it and no further: **after the pair, a composition that needs more than
one layout pass cannot settle.** The three hanging rungs are not three mechanisms. r1, r2 and r3 are draw-only or
hit-test-only and idle; each of r4, r5 and r6 forces the composition past a single measure pass and hangs. r5 is the
decisive cell: viewH and rowH are written there and never read, and a data-flow loop needs a reader, so what fails to
stabilise is the layout pipeline, not the app's state feeding itself. The palette's scroll-to-selection effect is a
bystander - r5 hangs with neither the effect nor the scroll present.

## Next arm, pre-registered

Is this the palette, or any scrolling or self-measuring content in this JVM after the pair?

- s1 a bare `Column(verticalScroll(rememberScrollState()))` holding the tagged rows and nothing else
- s2 a bare `Column` with only the two onSizeChanged writes and the rows, nothing else
- s3 s1 with fourteen rows instead of two
- s4 a bare `Box` with `onSizeChanged` on a fixed-size child, no list at all
- s5 s1 with plain `Text` rows, no testTag and no heightIn

If s1 or s2 hangs, the arming is generic and a fix has to be wider than PaletteView. If they all idle, the palette's
own structure is required and the panel Column's `heightIn(max)` with a `weight(1f, fill = false)` child is the
first suspect.
