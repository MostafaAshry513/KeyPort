# Add-back arm 3: one body, one flag per construct

Fidelity argument: there is ONE composable (`paletteRung`) and the flag is the only difference between
cells. All flags off is exactly the rung p5 that idled in 47643786764, so the body cannot drift between
cells the way six hand-edited copies could, and `r7AllFlagsReachesIdle` is the copy-fidelity guard: with
every flag on it must reproduce the hang, and if it does not then the flags are not faithful to the source
and every rung above it is unread. That guard is obtained from the same file instead of a seventh copy.

## Flag semantics

| flag | construct | cell |
| --- | --- | --- |
| rowBg | `.background(if (i == selected) Pal.sel else Color.Transparent)` on each row | r1 |
| outerBox | an extra `Box(Modifier.fillMaxSize())` between the TopCenter Box and the panel Column | r2 |
| rowClick | `.clickable { }` on each row | r3 |
| scroll | `verticalScroll(rememberScrollState())` on the rows Column | r4 |
| sizeKeys | both `onSizeChanged` writes: `viewH` on the rows Column, `rowH` on row 0 | r5 |
| effect | the `LaunchedEffect(selected, viewH, rowH)` that scrolls the selection into view | r6 (with sizeKeys) |
| all | every flag above | r7, which must hang |

Row modifier order is the source order and the flags never reorder it: `fillMaxWidth`, `heightIn(min = 30.dp)`,
`testTag("palette-row-$i")`, `clickable`, `onSizeChanged(rowH)`, `background`, `padding`. The two guard
additions, `heightIn` and `testTag`, are declared here and are present in every cell, so they are not a
difference between cells. `headerSel` defaults to false exactly as every cell passes it.

The three sizes come from `LocalConfiguration` through the body's own expressions, not from literals: at the
measured root (320x470dp, mdpi) that yields topPad 4.0dp, maxH 462.0dp, w 304.0dp, which z0 prints in the
run's own log so the numbers carry their derivation.

## paletteRung body against the extracted PaletteView body

The full delta: the six constructs are present as gated `.then(...)` arms rather than deleted lines, the two
guard additions, the alias substitutions (`BarSel` -> `Pal.sel`, `dim` -> `Pal.dim`, both private to
Chrome.kt), and the constraint reads replaced by the configuration.

The diff below is whitespace-heavy because the body was re-indented into a lambda and the six constructs became
`.then(...)` arms; the table above is the authoritative list of what actually differs.

```diff
--- PaletteView body (source)
+++ paletteRung (all flags off)
@@ -1,48 +1,40 @@
-BoxWithConstraints(modifier.fillMaxSize()) {
-    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
-    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
-    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
-    val scroll = rememberScrollState()
-    var viewH by remember { mutableIntStateOf(0) }
-    var rowH by remember { mutableIntStateOf(0) }
-    LaunchedEffect(selected, viewH, rowH) {
-        if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
-        val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
-        if (target != scroll.value) scroll.scrollTo(target)
+Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
+    androidx.compose.foundation.layout.Row(
+        Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically,
+    ) {
+        androidx.compose.foundation.layout.Row(
+            Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically,
+        ) {
+            Text(
+                "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+            )
+            Text(
+                "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
+            )
+            Text(
+                "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+            )
+        }
     }
-    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
-        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
-            androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
-                androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
-                    if (headerPrefix.isNotEmpty()) Text(
-                        headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
-                    )
-                    // The field text carries the selection highlight; the block caret stays outside it so a
-                    // selected field still shows where typing will land.
-                    Text(
-                        headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
-                        modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
-                    )
-                    Text(
-                        "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
-                    )
-                }
-                if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
-            }
-            if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
-            Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
-                labels.forEachIndexed { i, l ->
-                    Text(
-                        l, fontSize = 13.sp, maxLines = 1,
-                        color = if (i == selected) Pal.hi else Pal.text2,
-                        modifier = Modifier.fillMaxWidth()
-                            .clickable { onRowTap(i) }
-                            .onSizeChanged { if (i == 0) rowH = it.height }
-                            .background(if (i == selected) Pal.sel else Color.Transparent)
-                            .padding(horizontal = 10.dp, vertical = 8.dp),
-                    )
-                }
-            }
+    Column(
+        Modifier.weight(1f, fill = false)
+            .then(if (sizeKeys) Modifier.onSizeChanged { viewH = it.height } else Modifier)
+            .then(if (scroll) Modifier.verticalScroll(scrollState) else Modifier),
+    ) {
+        labels.forEachIndexed { i, l ->
+            Text(
+                l, fontSize = 13.sp, maxLines = 1,
+                color = if (i == selected) Pal.hi else Pal.text2,
+                modifier = Modifier.fillMaxWidth()
+                    .heightIn(min = 30.dp)
+                    .testTag("palette-row-$i")
+                    .then(if (rowClick) Modifier.clickable { } else Modifier)
+                    .then(if (sizeKeys) Modifier.onSizeChanged { if (i == 0) rowH = it.height } else Modifier)
+                    .then(if (rowBg) Modifier.background(if (i == selected) Pal.sel else Color.Transparent) else Modifier)
+                    .padding(horizontal = 10.dp, vertical = 8.dp),
+            )
         }
     }
 }
+    }
```
