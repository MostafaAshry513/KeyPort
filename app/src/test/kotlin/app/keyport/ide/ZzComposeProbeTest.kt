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
 * The prefix arm's measuring stick: one composition, one wait for idle, appended last so it runs after the whole
 * prefix. It composes a BasicText and nothing else, so a hang here is the 60-second policy expiring and a pass is
 * milliseconds - there is no middle reading to interpret.
 *
 * It sorts last by name on purpose. Nothing in the prefix is a probe: the arm is "the first N classes of the real
 * population, then this", so a hang says the poison is present at or before the prefix and a pass says it is not.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ZzComposeProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() {
        val started = System.currentTimeMillis()
        println("KPPROBE[prefix] class=ZzComposeProbeTest setting one Text")
        rule.setContent { BasicText("kp-probe") }
        rule.waitForIdle()
        println("KPPROBE[prefix] class=ZzComposeProbeTest idled=true ms=${System.currentTimeMillis() - started}")
    }
}
