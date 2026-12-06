package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * CONSTRAINT ARM, constrained half. Disposable: this class exists only to ask one question and is thrown away after.
 *
 * Byte-identical to DiffViewYRootUnconstrainedTest except that the composition is wrapped in
 * Box(Modifier.width(800.dp)), the shape every passing composing method in S8Test uses. Same rule, same assertion,
 * same population. Green here and red in the twin is the differential; both green or both red means the width
 * constraint is not the variable.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZRootConstrainedTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun anUnconstrainedPaletteRootReachesIdle() {
        rule.setContent { Box(Modifier.width(800.dp)) { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) } }
        rule.waitForIdle()
        rule.onNodeWithText("alpha").assertIsDisplayed()
    }
}
