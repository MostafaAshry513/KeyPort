package app.keyport.ide

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * The do-nothing control. Ten of the seventeen failures never composed anything and still died at class-rule
 * teardown, so the question this class asks is whether a bare createAndroidComposeRule, with no setContent, no
 * composition and no assertion anywhere in the class, can fail to idle after a long prefix has run.
 *
 * It sorts immediately after S14IdleProbeTest and immediately before S7Test - the position where the one
 * composition that has ever hung sat - so if it hangs, the machinery dies at that point with nothing composed at
 * all, and that is a sentence about the rule rather than about any screen.
 *
 * It prints one line saying in as many words that it composed nothing, because a silent pass from a class that has
 * nothing to say is indistinguishable from a class that never ran.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class S14zNoOpProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun composesNothingAndStillIdlesAtTeardown() {
        println(
            "KPPROBE[noop] class=S14zNoOpProbeTest composed=nothing - this class has no setContent, no composition " +
                "and no assertion; only the class rule's teardown can idle, and that is the whole measurement",
        )
    }
}
