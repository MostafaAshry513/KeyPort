package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The adjacency control. It sorts immediately behind A00LooperProbeTest, which is the same looper-drain body as
 * S14IdleProbeTest moved to the front of the JVM, and it does what the composition that hung did: one Text, one
 * wait for idle.
 *
 * The question it answers is the one the bisect run could not. The only composition that has ever failed to idle
 * ran immediately behind a looper drain (S14bComposeProbeTest at position 60 of run 47665184167); the six bisect
 * probes, none of which ran directly behind a drain, all idled in 5 to 8ms. So either the drain leaves the
 * Recomposer unresolved for whatever composes next, or the failure is positional and near S7Test and has nothing
 * to do with the drain.
 *
 * If this class hangs, the drain itself is enough to make the next composition unable to idle. If it idles, the
 * drain is not sufficient on its own - and, because A00 has already run, that is a fact about adjacency only:
 * the drain still happened in this JVM.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class A01ComposeProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() {
        val started = System.currentTimeMillis()
        println("KPPROBE[compose] class=A01ComposeProbeTest setting one Text")
        rule.setContent { BasicText("kp-probe") }
        rule.waitForIdle()
        println("KPPROBE[compose] class=A01ComposeProbeTest idled=true ms=${System.currentTimeMillis() - started}")
    }
}
