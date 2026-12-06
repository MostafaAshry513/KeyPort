package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.material3.Text
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The negative control for the drain, and it must HANG.
 *
 * It composes a genuinely perpetual composition: a withFrameNanos loop that writes a new value every frame, so the
 * composition is never quiescent for a reason that has nothing to do with layout. If KpDrain.drain() makes THIS idle,
 * then the helper is not clearing a pending measure/layout - it is switching idling off - and a green result on the
 * four real methods would mean nothing at all.
 *
 * Not registered as expected-red anywhere: this class is the control, and a control whose failure is expected is not
 * a control.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ZzpPerpetualComposeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun perpetualFrameLoopNeverIdles() {
        rule.setContent {
            var frames by remember { mutableLongStateOf(0L) }
            LaunchedEffect(Unit) {
                while (true) {
                    withFrameNanos { frames = it }
                }
            }
            Text("frames=$frames")
        }
        KpDrain.drain(rule, "ZzpPerpetual.perpetual")
        rule.waitForIdle()
    }
}
