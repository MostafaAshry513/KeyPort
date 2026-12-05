# Release preview trace

How to measure the markdown preview in a **release** build on the device, and why the
instrumentation looks the way it does.

## The one thing that bites

Kotlin `println` reaches logcat as `I/System.out` in a debug build, but a release build
emits no `System.out` lines at all. A release trace written with `println` produces an
empty PV15 row and looks like a broken harness. Write the timing lines through
`android.util.Log` instead (`Log.i("KPPreview", ...)`); the app's own `KeyPort` log lines
come through fine in release, so `Log` is the right channel.

`MdPreview.kt` is deliberately pure Kotlin/JVM with no Android imports. The trace commit
below is the one exception and must stay a throwaway measurement commit, never merged.

## The trace patch

Applied on top of the preview branch, as a single temporary commit:

```diff
commit 42e0feb1fbcc0e6599af1f24b11b4e6abda3f894
Author: Mostafa Ashry <MostafaAshry513@users.noreply.github.com>
Date:   Sat Dec 5 19:57:39 2026 +0200

    Temporary preview timing logs for the first-open trace

diff --git a/app/src/main/kotlin/app/keyport/ide/MainActivity.kt b/app/src/main/kotlin/app/keyport/ide/MainActivity.kt
index 2716605..3733d86 100644
--- a/app/src/main/kotlin/app/keyport/ide/MainActivity.kt
+++ b/app/src/main/kotlin/app/keyport/ide/MainActivity.kt
@@ -68,6 +68,7 @@ import androidx.compose.ui.viewinterop.AndroidView
 import io.github.rosemoe.sora.event.SelectionChangeEvent
 import io.github.rosemoe.sora.widget.CodeEditor
 import io.github.rosemoe.sora.widget.EditorSearcher
+import android.util.Log
 
 /**
  * KeyPort: keyboard-first native editor.
@@ -3534,6 +3535,7 @@ private class PRow(val label: String, val stay: Boolean = false, val run: () ->
     private fun showPreview() {
         val d = docs.getOrNull(active) ?: return
         if (d.scope != "text.html.markdown") { toast("Preview works for .md files"); return }
+        Log.i("KPPreview", "t=open bytes:" + d.content.length)
         // Returns what to draw now (the old pane, or the top of the document on a first preview) and
         // calls back with the parsed model; a result superseded by a newer preview is dropped.
         preview = previewLoader.load(d.content.toString(), preview) { preview = it }
diff --git a/app/src/main/kotlin/app/keyport/ide/MdPreview.kt b/app/src/main/kotlin/app/keyport/ide/MdPreview.kt
index 5b78030..34d6007 100644
--- a/app/src/main/kotlin/app/keyport/ide/MdPreview.kt
+++ b/app/src/main/kotlin/app/keyport/ide/MdPreview.kt
@@ -1,5 +1,7 @@
 package app.keyport.ide
 
+import android.util.Log
+
 /*
  * Preview pipeline: parse and flatten Markdown off the main thread, then hand the UI a display model
  * that is cheap to draw. Pure Kotlin/JVM: no Compose, no Android, no Handler.
@@ -203,19 +205,30 @@ object MdPreview {
 
         override fun load(text: String, previous: MdDisplay?, onReady: (MdDisplay) -> Unit): MdDisplay {
             val mine = synchronized(this) { ++seq }
+            val t0 = System.nanoTime()
             // A re-preview keeps what is on screen; a first preview shows the top of the document.
             val shown = previous?.takeUnless { it.placeholder } ?: MdDisplay.pending(text)
             executor.execute {
                 if (mine != seq) return@execute
                 val model = try {
-                    MdDisplay(MdFlatten.display(parse(text)), placeholder = false)
+                    val tp = System.nanoTime()
+                    val blocks = parse(text)
+                    val tf = System.nanoTime()
+                    val items = MdFlatten.display(blocks)
+                    val tfl = System.nanoTime()
+                    Log.i("KPPreview", "t=parse:" + (tf - tp) / 1_000_000 + " flatten:" + (tfl - tf) / 1_000_000 +
+                        " queued:" + (tp - t0) / 1_000_000 + " items:" + items.size + " bytes:" + text.length)
+                    MdDisplay(items, placeholder = false)
                 } catch (t: Throwable) {
                     // A parser bug must not take the pane down or leave it stuck on the stand-in.
                     MdDisplay(listOf(MdItem.Para(listOf(MdPiece("Preview failed: ${t.message ?: t.javaClass.simpleName}")))),
                         placeholder = false)
                 }
                 mainPost(Runnable {
-                    if (mine == seq) onReady(model)
+                    if (mine == seq) {
+                        Log.i("KPPreview", "t=post:" + (System.nanoTime() - t0) / 1_000_000)
+                        onReady(model)
+                    }
                 })
             }
             return shown
diff --git a/app/src/main/kotlin/app/keyport/ide/MdPreviewView.kt b/app/src/main/kotlin/app/keyport/ide/MdPreviewView.kt
index ca5927a..f3bb094 100644
--- a/app/src/main/kotlin/app/keyport/ide/MdPreviewView.kt
+++ b/app/src/main/kotlin/app/keyport/ide/MdPreviewView.kt
@@ -31,6 +31,7 @@ import androidx.compose.ui.unit.dp
 import androidx.compose.ui.unit.sp
 import kotlinx.coroutines.CoroutineScope
 import kotlinx.coroutines.launch
+import android.util.Log
 
 /**
  * Draws the flattened display model from MdPreview, one item at a time, in a lazy list.
@@ -97,7 +98,10 @@ object MdPreviewView {
     fun Preview(display: MdDisplay, controller: Controller, onClose: (() -> Unit)? = null) {
         val state = rememberLazyListState()
         val scope = rememberCoroutineScope()
-        SideEffect { controller.attach(state, scope, display.items.size) }
+        SideEffect {
+            controller.attach(state, scope, display.items.size)
+            Log.i("KPPreview", "t=compose placeholder:" + display.placeholder + " items:" + display.items.size)
+        }
         Box(Modifier.fillMaxSize().background(Pal.bg)) {
             LazyColumn(state = state, modifier = Modifier.fillMaxSize().padding(16.dp)) {
                 items(display.items.size, key = { it }) { i -> Item(display.items[i]) }
```

## Running it

1. Dispatch the build on the branch that carries the trace commit:

   ```
   POST /repos/MostafaAshry513/KeyPort/actions/workflows/build.yml/dispatches
   {"ref": "<trace-branch>"}
   ```

   The build uploads both `KeyPort-debug-apk` and `KeyPort-release-apk`.

2. Dispatch the preview QA against that build's **release** APK, comparing with the
   baseline build:

   ```
   POST /repos/MostafaAshry513/KeyPort/actions/workflows/qa-preview.yml/dispatches
   {"ref": "kp-preview-qa",
    "inputs": {"build_run_id": "<trace build id>",
               "before_run_id": "47525850403",
               "apk_artifact": "KeyPort-release-apk"}}
   ```

3. Read the result artifact `preview-results`: `preview-after/results.md` has PV15 with
   the first timing lines, and `preview-after/logcat-full.txt` has all of them:

   ```
   grep -a KPPreview preview-after/logcat-full.txt | sed 's/.*KPPreview //'
   ```

   `t=open` is the keypress, `t=compose placeholder:true` is the pane coming up,
   `t=parse:... flatten:... queued:... items:...` is the worker finishing,
   `t=post` is the main-thread handoff and `t=compose placeholder:false` is the full
   document drawn. Differences of the log timestamps give the wall clock; the numbers
   inside the lines are `System.nanoTime` deltas from the same keypress.

4. Delete the trace branch when the run is done. The QA branch keeps the recipe, not the
   instrumentation.

## Baseline, release, 330 KB document (run 47573042694)

| What | Lazy pane | Old renderer |
| --- | --- | --- |
| placeholder on screen | 32 ms | n/a |
| parse | 797 ms | died |
| flatten | 43 ms | died |
| main post | 842 ms | died |
| full document composed | 861 ms | died |
| warm re-opens (parse) | 436 / 448 / 457 / 434 ms | died |
| worst frame after opening | 218 ms | 6169 ms |
| 20-cycle peak PSS | 319 MB, climb +26 MB, 0 OOM | 546 MB, 2 OOM, app gone |

The debug build of the same tree reads parse 2687 ms cold, so release is about 3.4x
faster on the cold parse. Emulator numbers: x86_64, software GPU, fresh boot per run.
