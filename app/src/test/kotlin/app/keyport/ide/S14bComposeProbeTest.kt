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
 * Branch 3's control. The looper queue was empty and idle at index 58 and S7Test still could not idle, so the
 * question is whether Compose itself is already non-idle at that point in the JVM.
 *
 * This class sorts immediately after S14IdleProbeTest and immediately before S7Test, composes one Text and waits
 * for idle. If waitForIdle throws AppNotIdleException here, Compose was already non-idle before S7Test ran and the
 * accumulator is Compose-internal and predates S7 entirely. If it returns, Compose is clean at 58 and whatever
 * accumulates is specific to what S7Test does.
 *
 * It deliberately changes nothing about threads or product code: one composition, one idle, one line of output.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class S14bComposeProbeTest {

    @get:Rule
    val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() {
        val started = System.currentTimeMillis()
        println("KPPROBE[compose] setting one Text")
        rule.setContent { BasicText("kp-probe") }
        rule.waitForIdle()
        println("KPPROBE[compose] idled=true ms=${System.currentTimeMillis() - started}")
    }
}
