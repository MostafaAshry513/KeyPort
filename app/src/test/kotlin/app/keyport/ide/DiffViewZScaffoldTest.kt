package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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

/**
 * ADD-BACK arm, the successor to 47641062589.
 *
 * Method: every removal arm so far left the hang, and a removal that leaves the hang is equally consistent with a
 * second, independent trigger in whatever remains. This class starts from the one cell that idled (f, 47641062589,
 * 0.071s) and puts the scaffolding back one construct at a time. The rung where the hang first appears names the
 * trigger.
 *
 *   a   intact PaletteView - the control. Must hang or the run is void.
 *   f2  the rows alone, each row at an explicit 30dp floor and tagged, so the guard reads the row box rather than
 *       the Text node inside the padding (f's 15.0dp was that misread, not a vacuous pass).
 *   p1  + the outer Box(Modifier.fillMaxSize(), contentAlignment = TopCenter)
 *   p2  + Column(padding(top = 48.dp), width(420.dp), heightIn(max = 400.dp)) - constants where the real body
 *       derives from maxWidth/maxHeight
 *   p3  + background(Pal.panel) and the weight(1f, fill = false) Column around the rows
 *   p4  + the header Row with its three Monospace Texts and the inner weight(1f) Row
 *   p5  + the Pal.line header background and the Pal.sel field background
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
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp)) {
            paletteRowsOnly(labels, selected)
        }
    }
}

/** p3: p2 plus background(Pal.panel) and the weight(1f, fill = false) Column around the rows. */
@Composable
private fun paletteWithWeightColumn(labels: List<String>, selected: Int) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
            Column(Modifier.weight(1f, fill = false)) {
                paletteRowsOnly(labels, selected)
            }
        }
    }
}

/** p4: p3 plus the header Row: outer Row, inner weight(1f) Row, three Monospace Texts. No backgrounds yet. */
@Composable
private fun paletteWithHeaderRow(labels: List<String>, selected: Int) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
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
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.padding(top = 48.dp).width(420.dp).heightIn(max = 400.dp).background(Pal.panel)) {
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
