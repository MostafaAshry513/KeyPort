package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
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
 * s-ARM: is the hang the palette's structure, or does any scrolling or self-measuring content hang in this JVM after
 * the Chrome+DFE pair?
 *
 * Run 47647525117 put the boundary inside the panel scaffolding: r1 per-row background, r2 extra outer fillMaxSize
 * Box and r3 clickable IDLED in 0.055-0.063s, while r4 verticalScroll, r5 both onSizeChanged writes, r6 effect+keys
 * and r7 all-flags HUNG. The sentence that fits those cells is: after the pair, a composition that needs more than
 * one layout pass cannot settle. The three hanging rungs are not three mechanisms - r1, r2 and r3 are draw-only or
 * hit-test-only and each of r4, r5 and r6 forces the composition past a single measure pass. r5 is the proof that
 * this is not the app's state feeding itself: viewH and rowH are written there and never read, and a data-flow loop
 * needs a reader, so what fails to stabilise is the layout pipeline.
 *
 * Every rung still carried the panel Column with heightIn(max), the weight(1f, fill = false) child and the header Row,
 * so "the verticalScroll alone" was never on the board: the rungs were sufficient INSIDE the panel scaffolding. This
 * arm removes that scaffolding and asks the same question of bare content.
 *
 *   a   intact PaletteView - the control. Must hang, or nothing in this class is read.
 *   s1  a bare Column(verticalScroll(rememberScrollState())) holding the two tagged rows, nothing else
 *   s2  a bare Column with only the two onSizeChanged writes and the rows, no scroll
 *   s3  s1 with fourteen rows instead of two
 *   s4  a bare Box holding one fixed-size child (fillMaxWidth, height 30.dp) with an onSizeChanged write on it
 *   s6  s4 with the write removed - the same child, the same Box, nothing else changed
 *   s5  s1 with plain Text rows: no testTag and no heightIn
 *   z0  last: the qualifier string printed compose-free, the BoxWithConstraints values printed inside the lambda
 *       before waitForIdle, and both carried into the assertion message so the XML holds the numbers
 *
 * RUN ORDER IS THE METHOD NAME ORDER, so the names carry the run number. s6 runs directly after s4, as ordered, which
 * is what makes them a matched pair across one modifier; the plain-Text cell runs last. The mapping to the arm's cell
 * labels is: run 1 = s1, run 2 = s2, run 3 = s3, run 4 = s4, run 5 = s6, run 6 = s5.
 *
 * READINGS FIXED BEFORE THE RUN:
 *   a idles                     -> the pair did not reproduce in this population; void, nothing else read.
 *   s1 or s2 hangs              -> the arming is generic and the palette is no longer the subject. The harness-bug
 *                                  sentence is NOT earned by this alone.
 *   s1..s5 all idle             -> the palette's own structure is required, and the first suspect is the panel
 *                                  Column's heightIn(max) with a weight(1f, fill = false) child.
 *   s3 differs from s1          -> row count matters and the next arm varies it.
 *   s4 hangs and s6 idles       -> a size write on a fixed-size child is sufficient on its own.
 *   s4 and s6 both idle         -> the write needs a scrolling or multi-pass container to do anything.
 *   s6 hangs                    -> a fixed-size child in a bare Box hangs with no write at all, which points at the
 *                                  layout pipeline rather than at any construct the palette owns.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewZScaffold4Test {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun aPaletteIntactReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        textGuard(rule)
    }

    @Test fun s1BareScrollColumnTaggedRows() {
        rule.setContent { bareColumn(listOf("alpha", "beta"), scroll = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun s2BareColumnSizeWrites() {
        rule.setContent { bareColumn(listOf("alpha", "beta"), sizeKeys = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun s3BareScrollColumnFourteenRows() {
        rule.setContent { bareColumn((1..14).map { "row %02d".format(it) }, scroll = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun s4BareBoxFixedChildSizeWrite() {
        rule.setContent { bareFixedChild(sizeWrite = true) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun s5BareBoxFixedChildNoSizeWrite() {
        rule.setContent { bareFixedChild(sizeWrite = false) }
        rule.waitForIdle()
        tagGuard(rule)
    }

    @Test fun s6BareScrollColumnPlainTextRows() {
        rule.setContent { bareColumn(listOf("alpha", "beta"), scroll = true, tagged = false) }
        rule.waitForIdle()
        textGuard(rule)
    }

    @Test fun z0RootSizeReport() {
        println("ARM_ROOT_POST_QUALIFIERS=" + RuntimeEnvironment.getQualifiers())
        var line = ""
        rule.setContent {
            androidx.compose.foundation.layout.BoxWithConstraints(Modifier.fillMaxSize()) {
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
        assertTrue("ARM_ROOT_REPORT $line", line.isNotEmpty())
    }
}

/**
 * s1 / s2 / s3 / s5: a bare Column, no panel Column, no outer Box, no weight child, no header Row.
 *   scroll   adds verticalScroll(rememberScrollState()) to the Column
 *   sizeKeys adds the two onSizeChanged writes: viewH on the Column, rowH on row 0. Both are written and never read,
 *            exactly as in r5, so no recomposition can be triggered by them.
 *   tagged   adds the guard's heightIn(min = 30.dp) and testTag to each row. Off, the rows are plain Text.
 * The rest of the row chain is the source's: fillMaxWidth, then the guard, then padding(horizontal 10.dp, vertical
 * 8.dp), and the text is the palette's 13.sp / maxLines = 1.
 */
@Composable
private fun bareColumn(
    labels: List<String>,
    scroll: Boolean = false,
    tagged: Boolean = true,
    sizeKeys: Boolean = false,
) {
    val viewH = remember { mutableIntStateOf(0) }
    val rowH = remember { mutableIntStateOf(0) }
    Column(
        Modifier.fillMaxSize()
            .then(if (sizeKeys) Modifier.onSizeChanged { viewH.intValue = it.height } else Modifier)
            .then(if (scroll) Modifier.verticalScroll(rememberScrollState()) else Modifier),
    ) {
        labels.forEachIndexed { i, l ->
            Text(
                l, fontSize = 13.sp, maxLines = 1,
                modifier = Modifier.fillMaxWidth()
                    .then(if (tagged) Modifier.heightIn(min = 30.dp).testTag("palette-row-$i") else Modifier)
                    .then(if (sizeKeys) Modifier.onSizeChanged { if (i == 0) rowH.intValue = it.height } else Modifier)
                    .padding(horizontal = 10.dp, vertical = 8.dp),
            )
        }
    }
}

/**
 * s4 / s6: a bare Box holding one fixed-size child, no list and no scroll. `sizeWrite` adds the onSizeChanged write
 * on that child (s4); without it the child, the Box and the padding are identical and only the write is gone (s6).
 * The write goes into a state nobody reads, which is r5's shape.
 */
@Composable
private fun bareFixedChild(sizeWrite: Boolean) {
    val h = remember { mutableIntStateOf(0) }
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier.fillMaxWidth()
                .height(30.dp)
                .testTag("palette-row-0")
                .then(if (sizeWrite) Modifier.onSizeChanged { h.intValue = it.height } else Modifier),
        )
    }
}
