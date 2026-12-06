package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * THE MISSING CONTROL. Disposable.
 *
 * S8Test.paletteRowsAreAtLeast30dpTall verbatim - same composition, same rule, same assertion, same imports - run
 * with NO producer in the JVM. One class, one method, nothing before it.
 *
 * If this idles and passes here and hangs after ChromeScreenshotTest + DiffViewEndFillTest, the pair is required for
 * the palette to hang and the side-by-side's b and c mean something. If it hangs here, bare PaletteView cannot reach
 * idle in this harness at all, the pair is irrelevant to it, and every pair-population palette result is void.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewYPaletteRootBareTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun paletteRootBareReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        val h = rule.onNodeWithText("alpha").getBoundsInRoot().height
        assertTrue("row h=$h", h >= 30.dp)
    }
}
