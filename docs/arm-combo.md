# Arm: the combinations and the bisect

Disposable. Six cells, one class, one population. Nothing shipped is touched: S8Test.kt and Chrome.kt are unchanged,
and every variant is a private composable in the test source, generated from PaletteView's own body so that the diff
between each variant and the original is the list of constructs removed and nothing else.

## Header

- Compile pre-flight: run **47640871757**, BUILD SUCCESSFUL in 1m 6s, on sha **793a202**. A branch is not dispatched
  for an arm until its compile-only run is green.
- Arm dispatched from sha: the commit that adds this file, which is 793a202 plus this document and no source change.
- Dispatch filter, verbatim: `*ChromeScreenshotTest,*DiffViewEndFillTest,*DiffViewYPaletteCombinationsTest`
- Population: ChromeScreenshotTest, then DiffViewEndFillTest, then this class. Scanner order is alphabetical, and
  every class name in the filter sorts in that order.
- build.yml on this branch is byte-identical to the 138-line instrument every arm in the factorial ran on.

## Cells, in @FixMethodOrder(NAME_ASCENDING) order

| cell | method | what it is |
|---|---|---|
| a | aPaletteIntactReachesIdle | PaletteView unmodified. The control: it must HANG or the run is void. |
| f | fMinimalRowsBodyReachesIdle | the rows alone in a plain Column, same text size and padding, no container scaffolding |
| g | gPaletteWithoutTheSizeKeysReachesIdle | full body, both onSizeChanged writes removed, so viewH and rowH are never fed |
| h | hPaletteWithoutTheRowClickReachesIdle | full body, `.clickable { onRowTap(i) }` removed from the rows |
| i | iPaletteWithoutEffectAndScrollReachesIdle | the LaunchedEffect and the verticalScroll both removed |
| j | jPaletteWithAllThreeRemovedReachesIdle | LaunchedEffect, verticalScroll and BoxWithConstraints all removed |

Every cell asserts the same thing S8's palette method asserts: the row labelled "alpha" is at least 30dp tall. An idle
obtained by changing the subject is not an idle, so no cell can pass vacuously.

## Pre-registered readings

- a idles: the run is void. Do not read any other cell.
- f idles, a hangs: the trigger is in the container scaffolding, not in the rows.
- f hangs: the trigger is in the most ordinary Text rows the app has. FindBarView's survival then needs its own
  explanation (three Text children, no repeated rows, no per-row state) instead of being read as "the palette only".
- g idles: the keys feeding the effect are the arm. g hangs: the keys-feed-the-effect loop is eliminated.
- h idles: the per-row clickable is the arm.
- i and j idle: the three constructs together are the arm, and the pair of cells says which subset.
