package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertTrue
import org.junit.FixMethodOrder
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.MethodSorters
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * ADD-BACK, third arm: one construct at a time into the idling base.
 *
 * Run 47643786764 established the base and the boundary. p5 (the whole scaffolding at the body's real geometry,
 * topPad 4.0dp / maxH 462.0dp / w 304.0dp at a 320x470dp root) idled; k2 (the full body with BoxWithConstraints
 * replaced by a plain Box) hung. So the trigger is among the six constructs k2 has and p5 does not:
 * the per-row .background, the extra outer Box(Modifier.fillMaxSize()), the per-row .clickable, the verticalScroll,
 * the two onSizeChanged writes, and the LaunchedEffect that reads them.
 *
 * NECESSARY versus SUFFICIENT, because the two families measure different things: the removal arms (g, h, i, j of
 * 47641062589) each took one construct out of the full body and it still hung, so none is NECESSARY alone. These
 * cells put one construct into an idling base, so the first cell that flips idle to hang names something
 * SUFFICIENT. A rung that hangs while its removal arm also hung is not a contradiction.
 *
 * ONE BODY, ONE FLAG PER CONSTRUCT. `paletteRung` is p5's body with the six constructs present but gated by flags
 * that default to off, so all-off is exactly p5 and each cell flips exactly one. The body cannot drift between
 * cells, the row modifier order is the source's (fillMaxWidth, heightIn, testTag, clickable, onSizeChanged,
 * background, padding), and the flag is the only difference - which is a stronger fidelity argument than six copies
 * that have to be proved identical.
 *
 *   a   intact PaletteView - the control. Must hang or the run is void.
 *   r1  + the per-row .background
 *   r2  + the extra outer Box(Modifier.fillMaxSize())
 *   r3  + the per-row .clickable
 *   r4  + the verticalScroll
 *   r5  + both onSizeChanged writes
 *   r6  + the LaunchedEffect together with both size keys (it is dead without them)
 *   r7  ALL FLAGS ON - must hang. If it does not, the flags are not faithful to the source and every rung above is
 *       unread. This is the copy-fidelity guard, obtained from the same file instead of a seventh hand-edited copy.
 *   z0  last: the qualifier string printed compose-free before any composition, and the BoxWithConstraints values
 *       printed inside the lambda before waitForIdle, so a hang cannot swallow the print and `a` stays the first
 *       composition after the pair.
 *
 * A1ScrollAloneTest is the second top-level class in this file, for the same reason S9Test.kt carries two: its cells
 * are r4 and r5 called before the pair instead of after it, and they must call paletteRung rather than copy it.
 * The row-height guard is one top-level function in TestGuards.kt, used by this class, by A1 and by the s-arm.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewZScaffold3Test {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun aPaletteIntactReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
    }

    @Test fun r1RowBackgroundReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, rowBg = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r2OuterBoxReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, outerBox = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r3RowClickReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, rowClick = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r4ScrollReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, scroll = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r5SizeKeysReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, sizeKeys = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r6EffectAndKeysReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, effect = true, sizeKeys = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun r7AllFlagsReachesIdle() {
        rule.setContent {
            paletteRung(
                listOf("alpha", "beta"), 0,
                rowBg = true, outerBox = true, rowClick = true, scroll = true, sizeKeys = true, effect = true,
            )
        }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun z0RootSizeReport() {
        println("ARM_ROOT_POST_QUALIFIERS=" + RuntimeEnvironment.getQualifiers())
        var line = ""
        rule.setContent {
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val cfg = LocalConfiguration.current
                val den = LocalDensity.current
                val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
                val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
                val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
                line = "ARM_ROOT BWC_W=${maxWidth} BWC_H=${maxHeight} " +
                    "CFG_W=${cfg.screenWidthDp}.dp CFG_H=${cfg.screenHeightDp}.dp " +
                    "DENSITY=${den.density} DPI=${cfg.densityDpi} DERIVED topPad=${topPad} maxH=${maxH} w=${w}"
            }
        }
        println(line)
        rule.waitForIdle()
        assertTrue("diagnostic printed nothing", line.isNotEmpty())
    }
}

/**
 * PRE-PAIR: the rungs' two measure-time constructs, composed on a JVM where neither producer has run.
 *
 * Its class name sorts after A0RootSizeTest and before ChromeScreenshotTest, so in a filter that lists those three
 * plus DFE and the scaffold it runs before the pair. Its two cells are r4 and r5 of the scaffold class called with
 * the same two rows and nothing else: `scroll = true` (the verticalScroll) and `sizeKeys = true` (the two
 * onSizeChanged writes). Nothing is copied, so each pair is one composition across the pair boundary - r4 here and
 * r4 there differ in nothing but the JVM they run on.
 *
 * What it decides, fixed before the run:
 *   both IDLE here and both HANG after the pair -> the pair arms these constructs, the poison is upstream of the
 *       palette, and the fix belongs where the poison is.
 *   both HANG here as well -> a scroll and a size write are infinite layouts on their own in this harness, the pair
 *       is irrelevant to them, and every "sufficient" reading on this board collapses into a harness defect that
 *       predates all of it. That is the largest result available today and it costs one class.
 *   one hangs, one idles -> read each cell against its own post-pair twin, not against the other.
 *
 * CAVEAT carried into the read: if a pre-pair cell hangs, the compose rule's own pre-test waitForIdle can fail
 * before the cell body runs, so the failure may name the rule's idle rather than the guard. Read the exception type
 * and the duration, not the cell name.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class A1ScrollAloneTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun a1aScrollReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, scroll = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun a1bSizeKeysReachesIdle() {
        rule.setContent { paletteRung(listOf("alpha", "beta"), 0, sizeKeys = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }
}

/**
 * p5's body with the six constructs gated by flags, all off by default. Flag semantics:
 *   rowBg    the per-row .background(if (i == selected) Pal.sel else Color.Transparent)
 *   outerBox an extra Box(Modifier.fillMaxSize()) between the TopCenter Box and the panel Column
 *   rowClick the per-row .clickable { }
 *   scroll   verticalScroll on the rows Column
 *   sizeKeys both onSizeChanged writes (viewH on the rows Column, rowH on row 0)
 *   effect   the LaunchedEffect(selected, viewH, rowH) that scrolls the selection into view
 * The row modifier order is the source's: fillMaxWidth, heightIn(min = 30.dp), testTag, clickable, onSizeChanged,
 * background, padding. heightIn and testTag are the guard's, declared in docs/cell-diffs-scaffold3.md.
 */
@Composable
private fun paletteRung(
    labels: List<String>,
    selected: Int,
    rowBg: Boolean = false,
    outerBox: Boolean = false,
    rowClick: Boolean = false,
    scroll: Boolean = false,
    sizeKeys: Boolean = false,
    effect: Boolean = false,
    headerSel: Boolean = false,
) {
    val cfg = LocalConfiguration.current
    val maxWidth = cfg.screenWidthDp.dp
    val maxHeight = cfg.screenHeightDp.dp
    val topPad = if (maxHeight < 480.dp) 4.dp else 48.dp
    val maxH = (maxHeight - topPad - 4.dp).coerceAtLeast(80.dp)
    val w = (if (maxWidth >= 600.dp) 560.dp else 420.dp).coerceAtMost((maxWidth - 16.dp).coerceAtLeast(200.dp))
    val scrollState = rememberScrollState()
    var viewH by remember { mutableIntStateOf(0) }
    var rowH by remember { mutableIntStateOf(0) }
    if (effect) {
        LaunchedEffect(selected, viewH, rowH) {
            if (viewH <= 0 || rowH <= 0) return@LaunchedEffect
            val target = ScrollMath.keepInView(selected, rowH, scrollState.value, viewH)
            if (target != scrollState.value) scrollState.scrollTo(target)
        }
    }
    val panel: @Composable () -> Unit = {
        Column(Modifier.padding(top = topPad).width(w).heightIn(max = maxH).background(Pal.panel)) {
            androidx.compose.foundation.layout.Row(
                Modifier.fillMaxWidth().background(Pal.line), verticalAlignment = Alignment.CenterVertically,
            ) {
                androidx.compose.foundation.layout.Row(
                    Modifier.weight(1f).padding(10.dp), verticalAlignment = Alignment.CenterVertically,
                ) {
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
            Column(
                Modifier.weight(1f, fill = false)
                    .then(if (sizeKeys) Modifier.onSizeChanged { viewH = it.height } else Modifier)
                    .then(if (scroll) Modifier.verticalScroll(scrollState) else Modifier),
            ) {
                labels.forEachIndexed { i, l ->
                    Text(
                        l, fontSize = 13.sp, maxLines = 1,
                        color = if (i == selected) Pal.hi else Pal.text2,
                        modifier = Modifier.fillMaxWidth()
                            .heightIn(min = 30.dp)
                            .testTag("palette-row-$i")
                            .then(if (rowClick) Modifier.clickable { } else Modifier)
                            .then(if (sizeKeys) Modifier.onSizeChanged { if (i == 0) rowH = it.height } else Modifier)
                            .then(if (rowBg) Modifier.background(if (i == selected) Pal.sel else Color.Transparent) else Modifier)
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                    )
                }
            }
        }
    }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        if (outerBox) {
            Box(Modifier.fillMaxSize()) { panel() }
        } else {
            panel()
        }
    }
}
