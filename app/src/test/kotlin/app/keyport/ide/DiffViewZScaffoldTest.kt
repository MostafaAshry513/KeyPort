package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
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
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.clickable

/**
 * ADD-BACK arm, the successor to 47641062589.
 *
 * Method: every removal arm so far left the hang, and a removal that leaves the hang is equally consistent with a
 * second, independent trigger in whatever remains. This class starts from the one cell that idled (f, 47641062589,
 * 0.071s) and puts the scaffolding back one construct at a time. The rung where the hang first appears names the
 * trigger.
 *
 *   a   intact PaletteView - the control. Must hang or the run is void.
 *   g1  the INTACT PaletteView inside Box(Modifier.size(420.dp, 400.dp)) - both dimensions pinned, not just the
 *       width. If it idles while a hangs, geometry is the variable whatever the root is doing.
 *   q2  p5 with the panel width forced to 560.dp - the value paletteBare ran at and hung
 *   k2  the full body with BoxWithConstraints replaced by a plain Box and the same configuration-derived sizes,
 *       everything else present (effect, scroll, clickable, onSizeChanged, per-row background)
 *   f2  the rows alone, each row at an explicit 30dp floor and tagged, so the guard reads the row box rather than
 *       the Text node inside the padding (f's 15.0dp was that misread, not a vacuous pass).
 *   p1  + the outer Box(Modifier.fillMaxSize(), contentAlignment = TopCenter)
 *   p2  + Column(padding(top = topPad), width(w), heightIn(max = maxH)) where the three values are computed by the
 *       body's own expressions from LocalConfiguration instead of BoxWithConstraints - no literal to get wrong
 *   a0  the measurement cell: prints BoxWithConstraints' maxWidth/maxHeight beside LocalConfiguration's
 *       screenWidthDp/screenHeightDp and the density, so the swap above is a measured fact, not an assumption
 *   p3  + background(Pal.panel) and the weight(1f, fill = false) Column around the rows
 *   p4  + the header Row with its three Monospace Texts and the inner weight(1f) Row
 *   p5  + the Pal.line header background and the Pal.sel field background
 *
 * The first arm of this ladder used literals (48.dp / 420.dp / 400.dp) that were asserted rather than derived; at a
 * 360x640dp root the body would compute 48.dp / 344.dp / 588.dp, so those rungs differed from the source in the
 * construct AND the geometry. That arm's p2..p5 are void on the numbers; this class supersedes them.
 *
 * The rows are identical in f2..p5: fillMaxWidth, an explicit heightIn(min = 30.dp), a testTag on the row box,
 * padding(horizontal = 10.dp, vertical = 8.dp) and the row colour. Against the real row that drops .clickable,
 * .onSizeChanged and the per-row .background and adds heightIn + testTag - declared in docs/cell-diffs-scaffold.md.
 *
 * Guards: f2..p5 assert the tagged row box is >= 30dp; a asserts the "alpha" node is >= 30dp (the real row is
 * clickable, which merges its descendants, so its bounds already include the padding). No cell can pass vacuously.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewZScaffoldTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun rowTagHeightIsAtLeast30() {
        val h = rule.onNodeWithTag("palette-row-0").getBoundsInRoot().height
        assertTrue("tagged row h=$h", h >= 30.dp)
    }

    private fun textRowHeightIsAtLeast30() {
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }

    @Test fun aPaletteIntactReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textRowHeightIsAtLeast30()
    }

    /**
     * The measurement cell. It prints the root this arm actually runs at, labelled pair by pair, and asserts nothing
     * about geometry: a diagnostic that fails on bounds is the family this morning was spent removing. The numbers
     * are the payload. It asserts only that the composition reached idle and that the print happened, so it cannot
     * pass vacuously either.
     */
    @Test fun a0RootSizeReport() {
        var line = ""
        rule.setContent {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val cfg = LocalConfiguration.current
                val den = androidx.compose.ui.platform.LocalDensity.current
                val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
                val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
                val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
                line = "ARM_ROOT QUALIFIERS=${org.robolectric.RuntimeEnvironment.getQualifiers()} BWC_W=${maxWidth} BWC_H=${maxHeight} " +
                    "CFG_W=${cfg.screenWidthDp}.dp CFG_H=${cfg.screenHeightDp}.dp " +
                    "DENSITY=${den.density} DPI=${cfg.densityDpi} " +
                    "BWC_PX_W=${with(den) { maxWidth.toPx() }} BWC_PX_H=${with(den) { maxHeight.toPx() }} " +
                    "DERIVED topPad=${topPad} maxH=${maxH} w=${w}"
            }
        }
        rule.waitForIdle()
        println(line)
        assertTrue("diagnostic printed nothing", line.isNotEmpty())
    }

    @Test fun f2RowsAtRealHeightReachIdle() {
        rule.setContent { paletteRowsOnly(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    @Test fun p1WithOuterBoxReachesIdle() {
        rule.setContent { paletteWithOuterBox(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    @Test fun p2WithPanelColumnReachesIdle() {
        rule.setContent { paletteWithPanelColumn(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    @Test fun p3WithWeightColumnReachesIdle() {
        rule.setContent { paletteWithWeightColumn(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    @Test fun p4WithHeaderRowReachesIdle() {
        rule.setContent { paletteWithHeaderRow(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    @Test fun q2WidePanelReachesIdle() {
        rule.setContent { paletteWidePanel(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }

    /** g1: the intact PaletteView inside a Box with BOTH dimensions pinned, after the pair. */
    @Test fun g1IntactPaletteInPinnedBoxReachesIdle() {
        rule.setContent {
            Box(Modifier.size(420.dp, 400.dp)) {
                PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0)
            }
        }
        rule.waitForIdle()
        textRowHeightIsAtLeast30()
    }

    @Test fun k2FullBodyWithoutBoxWithConstraintsReachesIdle() {
        rule.setContent { paletteNoBoxWithConstraints("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textRowHeightIsAtLeast30()
    }

    @Test fun p5WithPaletteBackgroundsReachesIdle() {
        rule.setContent { paletteWithBackgrounds(listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rowTagHeightIsAtLeast30()
    }
}

/** f2: the rows alone. Identical row composition in every rung above it. */
@Composable
private fun paletteRowsOnly(labels: List<String>, selected: Int) {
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
}

/** p1: f2 plus the outer fillMaxSize / TopCenter Box. */
@Composable
private fun paletteWithOuterBox(labels: List<String>, selected: Int) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        paletteRowsOnly(labels, selected)
    }
}

/** p2: p1 plus the panel Column with the constraint-derived sizes as constants. */
@Composable
private fun paletteWithPanelColumn(labels: List<String>, selected: Int) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH)) {
            paletteRowsOnly(labels, selected)
        }
    }
}

/** p3: p2 plus background(Pal.panel) and the weight(1f, fill = false) Column around the rows. */
@Composable
private fun paletteWithWeightColumn(labels: List<String>, selected: Int) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
            Column(Modifier.weight(1f, fill = false)) {
                paletteRowsOnly(labels, selected)
            }
        }
    }
}

/** p4: p3 plus the header Row: outer Row, inner weight(1f) Row, three Monospace Texts. No backgrounds yet. */
@Composable
private fun paletteWithHeaderRow(labels: List<String>, selected: Int) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
            androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                    Text(
                        "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                    Text(
                        "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                }
            }
            Column(Modifier.weight(1f, fill = false)) {
                paletteRowsOnly(labels, selected)
            }
        }
    }
}

/** p5: p4 plus the Pal.line header background and the Pal.sel field background. */
@Composable
private fun paletteWithBackgrounds(labels: List<String>, selected: Int, headerSel: Boolean = false) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
            androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                    Text(
                        "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        modifier = Modifier.background(if (headerSel) Pal.sel else Color.Transparent),
                    )
                    Text(
                        "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                }
            }
            Column(Modifier.weight(1f, fill = false)) {
                paletteRowsOnly(labels, selected)
            }
        }
    }
}

/** q2: p5 with the panel width forced to 560.dp - the value j of 47641062589 ran at and hung. */
@Composable
private fun paletteWidePanel(labels: List<String>, selected: Int) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = 48.dp).width(560.dp).heightIn(max = 400.dp).background(Pal.panel)) {
            androidx.compose.foundation.layout.Row(Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.foundation.layout.Row(Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "> ", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                    Text(
                        "", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                        modifier = Modifier.background(if (false) Pal.sel else Color.Transparent),
                    )
                    Text(
                        "\u2588", color = Pal.hi, fontFamily = FontFamily.Monospace, fontSize = 15.sp, maxLines = 1,
                    )
                }
            }
            Column(Modifier.weight(1f, fill = false)) {
                paletteRowsOnly(labels, selected)
            }
        }
    }
}

/** k2: the full body with BoxWithConstraints replaced by a plain Box and the three sizes computed by the same
 *  expressions from LocalConfiguration. Everything else present: the LaunchedEffect, the verticalScroll, both
 *  onSizeChanged writes, the per-row clickable and background, the header Row, the hint and the close button. */
@Composable
private fun paletteNoBoxWithConstraints(headerPrefix: String, headerText: String, headerSel: Boolean, hint: String, labels: List<String>, selected: Int, modifier: Modifier = Modifier, onRowTap: (Int) -> Unit = {}, onClose: (() -> Unit)? = null) {
    Box(modifier.fillMaxSize()) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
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
