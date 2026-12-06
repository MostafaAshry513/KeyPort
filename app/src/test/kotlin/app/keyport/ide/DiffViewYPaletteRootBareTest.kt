package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * CONSTRAINT ARM, cell Y. Disposable: thrown away after the arm. PaletteView composed as the content root with no\n * imposed width, so it takes the host activity's constraints. Population: ChromeScreenshotTest +\n * DiffViewEndFillTest + this class. Ref kp-constraint-y. Also dispatched ALONE, one class, ref kp-constraint-y-solo:\n * if Y is red with no producers in front of it, the palette cannot idle in this harness at all and the pair runs\n * below are void.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewYPaletteRootBareTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun paletteRootBareReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rule.onNodeWithText("alpha").assertIsDisplayed()
    }
}
