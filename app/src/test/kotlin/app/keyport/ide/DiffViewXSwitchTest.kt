package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertDoesNotExist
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
 * COMPONENT SWITCH ARM. Disposable: thrown away after the arm. One method, one rule, one content tree, one fixed\n * width on both sides. It composes FindBarView, idles, prints how long that took, then swaps the same slot to\n * PaletteView and idles again. The width cannot be what separates the two idles because both compositions sit inside\n * the same Box(Modifier.width(800.dp)). Ref kp-constraint-x.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewXSwitchTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun findBarIdlesThenThePaletteSwitchIsMeasured() {
        var phase by androidx.compose.runtime.mutableIntStateOf(0)
        rule.setContent {
            Box(Modifier.width(800.dp)) {
                if (phase == 0) {
                    FindBarView("foo", true, "1/2", false, false, null, true)
                } else {
                    PaletteView("> ", "", false, "", listOf("alpha", "beta"), 0)
                }
            }
        }
        val t0 = System.nanoTime()
        rule.waitForIdle()
        println("SWITCH first_idle_ms=" + (System.nanoTime() - t0) / 1_000_000)
        rule.onNodeWithText("alpha").assertDoesNotExist()
        val t1 = System.nanoTime()
        rule.runOnIdle { phase = 1 }
        rule.waitForIdle()
        println("SWITCH second_idle_ms=" + (System.nanoTime() - t1) / 1_000_000)
        rule.onNodeWithText("alpha").assertIsDisplayed()
    }
}
