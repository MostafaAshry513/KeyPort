# Add-back arm: per-cell diffs

Fidelity is a diff, not a run. Every rung below is derived from the extracted PaletteView body
(app/src/main/kotlin/app/keyport/ide/Chrome.kt:131-186), so its diff against that body IS its change list.
A diff showing an undeclared second change voids the cell before dispatch.

Two aliases are substituted in every copy, because they are private to Chrome.kt and cannot be referenced
from the test source set: `BarSel` -> `Pal.sel`, `dim` -> `Pal.dim`. Same values; the earlier private-alias
compile failures are the evidence that the substitution is required.

## The ladder

Each rung is a separate composable that calls the rung below it and adds exactly one wrapper. So the
rung-to-rung textual diff is "the previous body becomes a call, plus the new wrapper", and the list below is
the authoritative statement of what each rung adds. The source-body diffs in the next section are the
fidelity record.

| cell | adds, and nothing else |
| --- | --- |
| f2 | the rows alone: Column(fillMaxSize) with the tagged, height-floored rows |
| p1 | Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) around them |
| p2 | Column(padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp)) around that |
| p3 | background(Pal.panel) on the panel Column, and Column(Modifier.weight(1f, fill = false)) around the rows |
| p4 | the header Row: outer Row(fillMaxWidth), inner Row(weight(1f).padding(10.dp)), three Monospace Texts at 15.sp |
| p5 | background(Pal.line) on the header Row and background(if (headerSel) Pal.sel else Color.Transparent) on the field Text |

Constants where the real body derives from maxWidth/maxHeight: topPad 48.dp, maxH 400.dp, w 420.dp, which
are exactly the values the real body produces at a 360x640dp root (maxHeight >= 480dp so topPad = 48.dp;
maxWidth < 600dp so w = 420.dp; maxH = 640 - 48 - 4). Stated so the constants carry their origin.

### f2 base, full source (a substitution, not a deletion)

Kept from the real row: fillMaxWidth, fontSize 13.sp, maxLines 1, the row colour (Pal.hi when selected,
else Pal.text2), padding(horizontal = 10.dp, vertical = 8.dp).
Dropped: .clickable, .onSizeChanged (the rowH write), the per-row .background, and everything above the
rows - BoxWithConstraints, the outer Box, the panel Column, the weight(1f, fill = false) Column, the header
Row, the hint Text, the close button, both backgrounds and the LaunchedEffect/verticalScroll.
Added, and declared: `heightIn(min = 30.dp)` for an explicit height floor, and `testTag("palette-row-$i")`
placed OUTSIDE the padding so the guard reads the row box.
Why the tag is needed: f measured 15.0dp because onNodeWithText found the Text node with the padding outside
it. The real row is .clickable, which merges its descendants, so its bounds include the padding and the same
guard reads >= 30dp there (cell a passes it today). The tag removes the ambiguity in both directions instead
of assuming which way it goes.

```kotlin
Column(Modifier.fillMaxSize()) {
    labels.forEachIndexed { i, l ->
        Text(
            l, fontSize = 13.sp, maxLines = 1,
            color = if (i == selected) Pal.hi else Pal.text2,
            modifier = Modifier.fillMaxWidth()
                .heightIn(min = 30.dp)
                .testTag("palette-row-$i")
                .padding(horizontal = 10.dp, vertical = 8.dp),
        )
    }
}
```

### p1, rung-to-rung

```diff
--- the rung below
+++ paletteWithOuterBox
@@ -1,12 +1,3 @@
-Column(Modifier.fillMaxSize()) {
-    labels.forEachIndexed { i, l ->
-        Text(
-            l, fontSize = 13.sp, maxLines = 1,
-            color = if (i == selected) Pal.hi else Pal.text2,
-            modifier = Modifier.fillMaxWidth()
-                .heightIn(min = 30.dp)
-                .testTag("palette-row-$i")
-                .padding(horizontal = 10.dp, vertical = 8.dp),
-        )
-    }
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    paletteRowsOnly(labels, selected)
 }
```

### p2, rung-to-rung

```diff
--- the rung below
+++ paletteWithPanelColumn
@@ -1,3 +1,5 @@
 Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
-    paletteRowsOnly(labels, selected)
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp)) {
+        paletteRowsOnly(labels, selected)
+    }
 }
```

### p3, rung-to-rung

```diff
--- the rung below
+++ paletteWithWeightColumn
@@ -1,5 +1,7 @@
 Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
-    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp)) {
-        paletteRowsOnly(labels, selected)
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
+        Column(Modifier.weight(1f, fill = false)) {
+            paletteRowsOnly(labels, selected)
+        }
     }
 }
```

### p4, rung-to-rung

```diff
--- the rung below
+++ paletteWithHeaderRow
@@ -1,6 +1,19 @@
 Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
     Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
+        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
+            androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
+                Text(
+                    "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+                Text(
+                    "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+                Text(
+                    "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+            }
+        }
         Column(Modifier.weight(1f, fill = false)) {
             paletteRowsOnly(labels, selected)
         }
     }
```

### p5, rung-to-rung

```diff
--- the rung below
+++ paletteWithBackgrounds
@@ -1,13 +1,14 @@
 Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
     Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
-        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
+        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
             androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                 Text(
                     "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                 )
                 Text(
                     "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                    modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                 )
                 Text(
                     "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                 )
```

## Each rung against the source body

The fidelity record: what each cell is NOT, in full.

### f2 (56 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteRowsOnly
@@ -1,47 +1,11 @@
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
-    }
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
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
-        }
+Column(Modifier.fillMaxSize()) {
+    labels.forEachIndexed { i, l ->
+        Text(
+            l, fontSize = 13.sp, maxLines = 1,
+            color = if (i == selected) Pal.hi else Pal.text2,
+            modifier = Modifier.fillMaxWidth()
+                .heightIn(min = 30.dp)
+                .testTag("palette-row-$i")
+                .padding(horizontal = 10.dp, vertical = 8.dp),
+        )
     }
```

### p1 (49 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteWithOuterBox
@@ -1,48 +1,3 @@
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
-    }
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
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
-        }
-    }
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    paletteRowsOnly(labels, selected)
 }
```

### p2 (49 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteWithPanelColumn
@@ -1,47 +1,4 @@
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
-    }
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
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
-        }
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp)) {
+        paletteRowsOnly(labels, selected)
     }
```

### p3 (49 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteWithWeightColumn
@@ -1,46 +1,5 @@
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
-    }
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
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
+        Column(Modifier.weight(1f, fill = false)) {
+            paletteRowsOnly(labels, selected)
         }
```

### p4 (60 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteWithHeaderRow
@@ -1,46 +1,18 @@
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
-    }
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
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
+        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
+            androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
+                Text(
+                    "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+                Text(
+                    "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+                Text(
+                    "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
             }
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
+        }
+        Column(Modifier.weight(1f, fill = false)) {
+            paletteRowsOnly(labels, selected)
         }
```

### p5 (61 changed lines against the source body)

```diff
--- PaletteView body (source)
+++ paletteWithBackgrounds
@@ -1,46 +1,19 @@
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
-    }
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
+Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
+    Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
+        androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
+            androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
+                Text(
+                    "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
+                Text(
+                    "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                    modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
+                )
+                Text(
+                    "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
+                )
             }
-            if (hint.isNotEmpty()) Text(hint, color = dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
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
+        }
+        Column(Modifier.weight(1f, fill = false)) {
+            paletteRowsOnly(labels, selected)
         }
```

## Cell a

`aPaletteIntactReachesIdle` calls the real `PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0)`.
No generated code and no diff: it is the control, and it must hang or the run is void.

