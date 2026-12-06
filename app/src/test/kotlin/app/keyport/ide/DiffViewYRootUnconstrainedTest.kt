package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * CONSTRAINT ARM, unconstrained half. Disposable: this class exists only to ask one question and is thrown away after.
 *
 * Composes PaletteView directly as the content root, exactly as S8Test's two failing palette methods do. Run in a
 * population that reproduces (ChromeScreenshotTest, DiffViewEndFillTest, this class). A 60s idle timeout here confirms
 * the reproduction in a class that exists only for the question, with nothing shipped touched.
 *
 * Its twin, DiffViewZRootConstrainedTest, is byte-identical except that the composition is wrapped in
 * Box(Modifier.width(800.dp)). Red here and green there, in the same population, is the differential.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewYRootUnconstrainedTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun anUnconstrainedPaletteRootReachesIdle() {
        rule.setContent { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) }
        rule.waitForIdle()
        rule.onNodeWithText("alpha").assertIsDisplayed()
    }
}
