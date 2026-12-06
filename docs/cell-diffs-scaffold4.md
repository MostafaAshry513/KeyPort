# Cell diffs: the s-arm, bare content against the palette

Every cell is one composition. The reference is `PaletteView` in `Chrome.kt:131-186`; the rungs of
`DiffViewZScaffold3Test` are the same body with the six constructs gated by flags. This arm throws the panel away and
keeps only what each cell is named for, so a hang here cannot be blamed on a construct the cell does not have.

## The scaffolding every rung carried and no s-cell carries

| construct | PaletteView | rung r4/r5/r6 | s-cell |
| --- | --- | --- | --- |
| `BoxWithConstraints` root reading `maxWidth`/`maxHeight` | :132 | derived from `LocalConfiguration` instead | none |
| panel `Column` with `.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)` | :142 | yes | none |
| header `Row` with `weight(1f)` field and caret | :143-158 | yes | none |
| rows `Column` with `.weight(1f, fill = false)` | :160 | yes | `Modifier.fillMaxSize()` on a bare Column |
| outer `Box(fillMaxSize, TopCenter)` | :141 | yes | none |

## Cells

| run | method | cell | composition |
| --- | --- | --- | --- |
| 1 | `aPaletteIntactReachesIdle` | a | `PaletteView("> ", "", false, "", listOf("alpha","beta"), 0)` - untouched product code |
| 2 | `s1BareScrollColumnTaggedRows` | s1 | `Column(fillMaxSize().verticalScroll(rememberScrollState()))` + 2 `Text` rows, each `fillMaxWidth().heightIn(min=30.dp).testTag("palette-row-$i").padding(10.dp, 8.dp)` |
| 3 | `s2BareColumnSizeWrites` | s2 | `Column(fillMaxSize().onSizeChanged { viewH = it.height })` + the same 2 rows, each also `.onSizeChanged { if (i==0) rowH = it.height }`. No scroll |
| 4 | `s3BareScrollColumnFourteenRows` | s3 | s1 with `(1..14).map { "row %02d" }` - 14 rows, same chain |
| 5 | `s4BareBoxFixedChildSizeWrite` | s4 | `Box(fillMaxSize())` holding one `Box(fillMaxWidth().height(30.dp).testTag("palette-row-0").onSizeChanged { h = it.height })`. No list, no scroll |
| 6 | `s5BareBoxFixedChildNoSizeWrite` | s6 | s4 with the `onSizeChanged` removed - the same child, the same Box, nothing else changed |
| 7 | `s6BareScrollColumnPlainTextRows` | s5 | s1 with `tagged = false`: rows are `Text(fillMaxWidth().padding(10.dp, 8.dp))`, no `testTag`, no `heightIn` |
| 8 | `z0RootSizeReport` | z0 | the root report: qualifier string compose-free, `BoxWithConstraints` values inside the lambda before `waitForIdle`, both in the assertion message |

Method names carry the run number because JUnit's `NAME_ASCENDING` orders by name: `s5BareBoxFixedChildNoSizeWrite`
is the arm's **cell s6** and `s6BareScrollColumnPlainTextRows` is the arm's **cell s5**. That is what puts s6
directly after s4 as ordered, and the plain-Text cell last.

## Deliberate differences, named

- **`fillMaxSize()` on the bare Column.** The panel Column sized itself from `heightIn(max)` inside a `TopCenter`
  Box; a bare Column has to take the root or the scroll has nothing to scroll in. It is a layout choice, identical in
  s1, s2, s3 and s5, so it cannot explain a difference between them.
- **The two size writes are written and never read.** `viewH` and `rowH` are `MutableIntState` objects assigned in
  `onSizeChanged` and read by nothing, which is r5's shape and keeps a recomposition out of the cell by construction.
- **The fixed child is `height(30.dp)`, not `heightIn(min = 30.dp)`.** s4/s6 have no text, so a minimum would be a
  floor with nothing above it; a fixed 30.dp keeps the guard's `h >= 30.dp` meaningful and identical.
- **No `BoxWithConstraints` anywhere in the s-cells.** The root numbers come from the rungs and from z0; a cell that
  needs them would be measuring the harness again.

## Guard

One top-level function, `tagGuard` in `TestGuards.kt`, used by the rung class, by `A1ScrollAloneTest` and by this
class. `s6BareScrollColumnPlainTextRows` and `aPaletteIntactReachesIdle` use `textGuard` from the same file, because
neither composition has the guard's `testTag`: the intact palette's rows carry none in the product source
(`Chrome.kt:164-175`), and the plain-Text cell removes it deliberately. Both assert the same `h >= 30.dp` and both put
the measured height in the message.
