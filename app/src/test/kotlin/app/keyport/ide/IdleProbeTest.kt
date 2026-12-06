package app.keyport.ide

import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Control for the AppNotIdleException in S7Test/S8Test/S9Test: the same runner, graphics mode, sdk and
 * class-level Compose rule as S7Test, and a single method whose body is the static assertions of
 * S7Test.termKeysMapPgUpPgDnAndClose - no setContent, no editor, no terminal, no Compose tree.
 *
 * Red here (60 s, AppNotIdleException) means the pending work belongs to the rule or the environment and
 * every test in a class carrying this rule pays for it before its body runs. Green here means the producer
 * is per-body and S7's static test is failing for a different reason.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class IdleProbeTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun staticOnlyBodyComposesNothing() {
        assertEquals(TermKey.NEXT, TermKeys.classify(KeyEvent.KEYCODE_PAGE_DOWN, true, false))
        assertEquals(TermKey.PREV, TermKeys.classify(KeyEvent.KEYCODE_PAGE_UP, true, false))
        assertNull(TermKeys.classify(KeyEvent.KEYCODE_PAGE_UP, false, false))
    }
}
