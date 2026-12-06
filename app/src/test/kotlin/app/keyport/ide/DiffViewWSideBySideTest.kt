package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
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
 * THE SIDE-BY-SIDE. One class, one rule, one population, three methods in a fixed order, so the comparison
 * happens inside a single JVM instead of across two dispatches.
 *
 * a is S8Test.compactFindBarIsOneTightRow verbatim: a flat static tree inside Box(width 800), the shape of all
 *   three passing S8 methods.
 * b is S8Test.paletteRowsAreAtLeast30dpTall verbatim: PaletteView bare, the shape of both failing ones.
 * c is b wrapped in Box(width 800), which is the fix owner's prediction.
 *
 * a pass, b and c hang   -> the component. FindBarView is flat; PaletteView carries BoxWithConstraints at
 *                           Chrome.kt:132, verticalScroll at :164 and a LaunchedEffect at :139 re-keyed by
 *                           onSizeChanged, and BoxWithConstraints subcomposes during measure whatever width
 *                           it is handed.
 * a pass, b hang, c pass -> the width constraint, and the component reading is wrong.
 * a hangs                -> the arm never reached its subject. Discard the run; do not read b or c from it.
 *
 * Sequencing in one class is safe and is already demonstrated: kp-pop-b hangs at positions 2 and 4 and passes
 * at 5, 6 and 7 in the same class, so a timed-out method does not damage the next one.
 *
 * Disposable. Delete the class once it has answered.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class DiffViewWSideBySideTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun aFlatFindBarBoxedReachesIdle() {
        rule.setContent { Box(Modifier.width(800.dp)) { FindBarView("foo", true, "1/2", false, false, null, true) } }
        rule.waitForIdle()
        assertTrue("h=${rule.onRoot().getBoundsInRoot().height}", rule.onRoot().getBoundsInRoot().height <= 30.dp)
    }

    @Test fun bScrollPaletteBareReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }

    @Test fun cScrollPaletteBoxedReachesIdle() {
        rule.setContent { Box(Modifier.width(800.dp)) { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) } }
        rule.waitForIdle()
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }
}
