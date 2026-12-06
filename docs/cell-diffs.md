# Cell fidelity, established by diff rather than by a control cell

Every generated cell below is produced from PaletteView's own extracted body by a textual transformation, so the diff
between the generated cell and that body IS the list of things the cell changes. A cell whose diff shows a second
change is void before it is dispatched, which is a check no run could give in advance. The single exception is the
first line of the original body: `BarSel` and `dim` are file-private aliases in Chrome.kt (`get() = Pal.sel` and
`get() = Pal.dim`), so every cell including the copy substitutes the alias's own value to compile outside that file.
That substitution is applied to the source before any cell is generated, so it appears in no diff.

THIS METHOD SUPERSEDES THE e CELL of the earlier arm (47639243207), which proved copy fidelity by running the copy
beside the original. That cell was needed there because the copies were generated ad hoc; with a deterministic
generator and these diffs, fidelity is a property of the construction and a 60-second cell adds nothing.

Diff context is zero lines, so every hunk is exactly the changed text.

## aPaletteIntactReachesIdle

the real PaletteView, not a copy

No generated code: this cell calls `PaletteView` itself, so there is nothing to diff against it.

## fMinimalRowsBodyReachesIdle

a substitution, not a deletion: rows only, in a plain Column

```kotlin
@Composable
private fun paletteMinimalBody(labels: List<String>) {
    Column(Modifier.fillMaxSize()) {
        labels.forEach { l ->
            Text(
                l, fontSize = 13.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 10.dp, vertical = 8.dp),
            )
        }
    }
}
```
Against the source this removes the BoxWithConstraints, the LaunchedEffect, the verticalScroll, both onSizeChanged writes, the header Row, the hint Text, the close button, the background, the palette colours and the weight(1f) column. It keeps the row composition, the 13.sp text, the 10dp/8dp padding and fillMaxWidth, which is what the 30dp assertion depends on.

## gPaletteWithoutTheSizeKeysReachesIdle

both onSizeChanged writes removed

```diff
--- PaletteView body
+++ gPaletteWithoutTheSizeKeysReachesIdle
@@ -33 +33 @@
-                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
+                Column(Modifier.weight(1f, fill = false).verticalScroll(scroll)) {
@@ -40 +40 @@
-                                .onSizeChanged { if (i == 0) rowH = it.height }
+                                
```
4 changed line(s).

## hPaletteWithoutTheRowClickReachesIdle

.clickable { onRowTap(i) } removed from the rows

```diff
--- PaletteView body
+++ hPaletteWithoutTheRowClickReachesIdle
@@ -39 +39 @@
-                                .clickable { onRowTap(i) }
+                                
```
2 changed line(s).

## iPaletteWithoutEffectAndScrollReachesIdle

the LaunchedEffect block and .verticalScroll(scroll) removed

```diff
--- PaletteView body
+++ iPaletteWithoutEffectAndScrollReachesIdle
@@ -8,5 +7,0 @@
-        LaunchedEffect(selected, viewH, rowH) {
-            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
-            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
-            if (target != scroll.value) scroll.scrollTo(target)
-        }
@@ -33 +28 @@
-                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
+                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }) {
```
7 changed line(s).

## jPaletteWithAllThreeRemovedReachesIdle

the LaunchedEffect, the verticalScroll, and BoxWithConstraints replaced by a plain Box with literal scope reads

```diff
--- PaletteView body
+++ jPaletteWithAllThreeRemovedReachesIdle
@@ -1,4 +1,4 @@
-    BoxWithConstraints(modifier.fillMaxSize()) {
-        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
-        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
-        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
+    Box(modifier.fillMaxSize()) {
+        val topPad = if (480.dp < 480.dp) 4.dp else 48.dp
+        val maxH = (480.dp - topPad - 4.dp).coerceAtLeast(80.dp)
+        val w = (if (800.dp >= 600.dp) 560.dp else 420.dp).coerceAtMost((800.dp - 16.dp).coerceAtLeast(200.dp))
@@ -8,5 +7,0 @@
-        LaunchedEffect(selected, viewH, rowH) {
-            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
-            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
-            if (target != scroll.value) scroll.scrollTo(target)
-        }
@@ -33 +28 @@
-                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
+                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }) {
```
15 changed line(s).
