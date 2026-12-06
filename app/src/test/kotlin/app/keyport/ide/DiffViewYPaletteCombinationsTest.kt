package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertTrue
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** PaletteView copied verbatim: the copy-fidelity control, and the same cell that hung in 47639243207. */
@Composable
private fun paletteIntactCopy(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        LaunchedEffect(selected, viewH, rowH) {
            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
            if (target != scroll.value) scroll.scrollTo(target)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Pal.hi else Pal.text2,
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onRowTap(i) }
                                .onSizeChanged { if (i == 0) rowH = it.height }
                                .background(if (i == selected) Pal.sel else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** Full body with BOTH onSizeChanged modifiers removed, so nothing writes viewH or rowH and the LaunchedEffect early-returns on its own guard. The effect and the scroll are still there; only the keys stop being fed. */
@Composable
private fun paletteNoKeys(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        LaunchedEffect(selected, viewH, rowH) {
            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
            if (target != scroll.value) scroll.scrollTo(target)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).verticalScroll(scroll)) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Pal.hi else Pal.text2,
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onRowTap(i) }
                                
                                .background(if (i == selected) Pal.sel else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** Full body with .clickable { onRowTap(i) } removed from the rows. Everything else, including both onSizeChanged writes and the effect, is intact. */
@Composable
private fun paletteNoClickable(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        LaunchedEffect(selected, viewH, rowH) {
            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
            val target = ScrollMath.keepInView(selected, rowH, scroll.value, viewH)
            if (target != scroll.value) scroll.scrollTo(target)
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }.verticalScroll(scroll)) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Pal.hi else Pal.text2,
                            modifier = Modifier.fillMaxWidth()
                                
                                .onSizeChanged { if (i == 0) rowH = it.height }
                                .background(if (i == selected) Pal.sel else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** PaletteView with the LaunchedEffect block and .verticalScroll(scroll) both removed, nothing else changed. */
@Composable
private fun paletteNoEffectNoScroll(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
        val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Pal.hi else Pal.text2,
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onRowTap(i) }
                                .onSizeChanged { if (i == 0) rowH = it.height }
                                .background(if (i == selected) Pal.sel else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** PaletteView with all three removed: no LaunchedEffect, no verticalScroll, plain Box with literal scope reads. */
@Composable
private fun paletteBare(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    Box(modifier.fillMaxSize()) {
        val topPad = if (480.dp < 480.dp) 4.dp else 48.dp
        val maxH = (480.dp - topPad - 4.dp).coerceAtLeast(80.dp)
        val w = (if (800.dp >= 600.dp) 560.dp else 420.dp).coerceAtMost((800.dp - 16.dp).coerceAtLeast(200.dp))
        val scroll = rememberScrollState()
        var viewH by remember { mutableIntStateOf(0) }
        var rowH by remember { mutableIntStateOf(0) }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
                androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                    androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (headerPrefix.isNotEmpty()) Text(
                            headerPrefix, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                        // The field text carries the selection highlight; the block caret stays outside it so a
                        // selected field still shows where typing will land.
                        Text(
                            headerText, color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                            modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                        )
                        Text(
                            "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        )
                    }
                    if (onClose != null) KpIconButton(KpIcons.CLOSE, 16.dp, "Close palette", Modifier.padding(end = 4.dp)) { onClose() }
                }
                if (hint.isNotEmpty()) Text(hint, color = Pal.dim, fontSize = 13.sp, modifier = Modifier.padding(10.dp))
                Column(Modifier.weight(1f, fill = false).onSizeChanged { viewH = it.height }) {
                    labels.forEachIndexed { i, l ->
                        Text(
                            l, fontSize = 13.sp, maxLines = 1,
                            color = if (i == selected) Pal.hi else Pal.text2,
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onRowTap(i) }
                                .onSizeChanged { if (i == 0) rowH = it.height }
                                .background(if (i == selected) Pal.sel else Color.Transparent)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        )
                    }
                }
            }
        }
    }
}

/** f, MINIMAL BODY: the row list only. Same row composition, same 13.sp text, same padding as PaletteView's rows, so the
 * 30dp assertion is met for the same reason it is met inside the real palette. No BoxWithConstraints, no scroll, no
 * effect, no icon button, no weight(1f) column, no onSizeChanged. */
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

/**
 * THE COMBINATIONS AND THE BISECT. Disposable. Follows 47639243207, where all five single-construct cells hung.
 *
 * One class, one rule, one population (ChromeScreenshotTest + DiffViewEndFillTest + this class), six cells in a fixed
 * order. a is the control and must HANG or the run is discarded.
 *
 * f  the rows alone in a plain Column - if it idles the trigger is in the container scaffolding, if it hangs the
 *    trigger is in the rows themselves.
 * g  the full body with both onSizeChanged writes removed, so viewH and rowH are never fed - the keys-feed-the-effect
 *    loop tested directly rather than inferred.
 * h  the full body with .clickable removed from the rows.
 * i  effect and scroll removed together.
 * j  all three constructs removed.
 *
 * Every cell asserts S8's palette assertion (row height >= 30dp) so a pass cannot be vacuous.
 * Compile pre-flight and the dispatch filter are recorded in docs/arm-combo.md on this branch.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewYPaletteCombinationsTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun rowHeightIsAtLeast30() {
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }

    @Test fun aPaletteIntactReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }

    @Test fun fMinimalRowsBodyReachesIdle() {
        rule.setContent { paletteMinimalBody(listOf("alpha", "beta")) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }

    @Test fun gPaletteWithoutTheSizeKeysReachesIdle() {
        rule.setContent { paletteNoKeys("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }

    @Test fun hPaletteWithoutTheRowClickReachesIdle() {
        rule.setContent { paletteNoClickable("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }

    @Test fun iPaletteWithoutEffectAndScrollReachesIdle() {
        rule.setContent { paletteNoEffectNoScroll("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }

    @Test fun jPaletteWithAllThreeRemovedReachesIdle() {
        rule.setContent { paletteBare("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowHeightIsAtLeast30()
    }
}
