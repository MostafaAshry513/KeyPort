package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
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
 * COMPONENT SWITCH ARM. Disposable: this class exists only to ask one question and is thrown away after.
 *
 * One method, one rule, one content tree. It composes FindBarView, idles, then swaps the same slot to PaletteView
 * and idles again. Both compositions sit inside the same fixed-width Box, so the width constraint is identical on
 * both sides and cannot be what separates them: the only thing that changes between the first idle and the second
 * is which component is in the slot.
 *
 * First idle fast and second idle hanging = the component is the switch (PaletteView's BoxWithConstraints
 * subcomposition plus its LaunchedEffect(selected, viewH, rowH) scroll keeper, which re-launches whenever the
 * measured view height or row height changes, and PaletteView's own verticalScroll feeding those heights back).
 * Both idling = the component alone is not the switch in this population, and the constraint arm decides.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DiffViewXComponentSwitchTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun findBarIdlesThenThePaletteSwitchIsMeasured() {
        var phase by mutableIntStateOf(0)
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
