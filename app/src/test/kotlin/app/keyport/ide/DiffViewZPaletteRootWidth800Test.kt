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
 * CONSTRAINT ARM, cell Z. Disposable: thrown away after the arm. Byte-identical to DiffViewYPaletteRootBareTest\n * except that the composition sits inside Box(Modifier.width(800.dp)) - the same expression that wraps every passing\n * composing method in S8Test. Note PaletteView itself still calls modifier.fillMaxSize(), so this pins the width and\n * leaves the height from the activity; that is exactly what S8's passing methods do. Ref kp-constraint-z.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewZPaletteRootWidth800Test {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun paletteRootWidth800ReachesIdle() {
        rule.setContent { Box(Modifier.width(800.dp)) { PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0) } }
        rule.waitForIdle()
        rule.onNodeWithText("alpha").assertIsDisplayed()
    }
}
