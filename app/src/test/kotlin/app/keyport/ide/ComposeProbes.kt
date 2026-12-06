package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The interval bisect for the seventeen. The looper queue is idle at index 58 and Compose still cannot idle by the
 * time S7Test runs, so the carrier is Compose-internal state accumulated somewhere between the first class and S7.
 *
 * Each class below is the same body - one composition, one wait for idle - placed at a different point in the
 * alphabetical class order by naming it after the class it must sort behind. The earliest one that cannot idle is
 * the boundary, and the one before it that did idle is the other end of the interval. A later probe failing after an
 * earlier one proves nothing about that later index, because a probe that hangs may itself leave the Recomposer worse.
 *
 * These are diagnostics. They are deliberately NOT registered as known reds anywhere: a diagnostic branch may be
 * red, but it may not be quietly green, and an unexpected failure here is the measurement.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AllFilesPromptCopyTestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("AllFilesPromptCopyTestZProbeTest", rule)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class DiagnosticsTestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("DiagnosticsTestZProbeTest", rule)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FocusTouchTestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("FocusTouchTestZProbeTest", rule)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class ImeMcTestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("ImeMcTestZProbeTest", rule)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class LspAuditTestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("LspAuditTestZProbeTest", rule)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class S10TestZProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composingOneTextIdles() = probe("S10TestZProbeTest", rule)
}

private fun probe(name: String, rule: AndroidComposeTestRule<*, *>) {
    val started = System.currentTimeMillis()
    println("KPPROBE[compose] class=$name setting one Text")
    rule.setContent { BasicText("kp-probe") }
    rule.waitForIdle()
    println("KPPROBE[compose] class=$name idled=true ms=${System.currentTimeMillis() - started}")
}
