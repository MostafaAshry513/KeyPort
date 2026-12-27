package app.keyport.ide

import android.view.KeyEvent
import androidx.compose.runtime.MutableState
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * THE QUICK-OPEN CHORD OPENS THE PALETTE ON THE FIRST PRESS, and again after it is closed.
 *
 * A device run on 79861c01 reported Ctrl+P "not opening the palette twice in a row". Ordering inside the list was already fixed
 * (`060feaa38`, recency); this test is about the chord itself, which is what that report was about: one press must reach
 * `openPalette`, the state must actually be the FILES palette after it, Escape must give the editor its focus back, and a second press
 * must open it again - the "twice in a row" half, which a stale focus or a stuck mode would break.
 *
 * WHAT THIS PROVES AND WHAT IT DOES NOT. It proves the dispatch path in this process: a Ctrl+P KeyEvent with the meta state Android sets
 * for a real Ctrl press opens the palette every time. It cannot prove that a device delivers that meta state - if the chord fails there
 * and passes here, the defect is in key delivery, not in quick open, and it is out of this lane's scope by the goal's own instruction.
 */
@RunWith(KpRobolectricRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class QuickOpenChordTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private val CTRL = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
    private val SHIFT = KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON

    private fun state(name: String): Any? {
        val f = rule.activity.javaClass.getDeclaredField("$name\$delegate").also { it.isAccessible = true }
        return (f.get(rule.activity) as MutableState<*>).value
    }

    private fun key(code: Int, meta: Int = 0) {
        rule.runOnUiThread {
            val t = android.os.SystemClock.uptimeMillis()
            val a = rule.activity
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
        }
        rule.waitForIdle()
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofSeconds(2))
    }

    @Test fun theFirstPressOpensThePaletteAndASecondPressOpensItAgain() {
        key(KeyEvent.KEYCODE_P, CTRL)
        assertEquals("the first Ctrl+P reaches the palette", "PALETTE", state("focus").toString())
        assertEquals("and it is the FILES palette", "FILES", state("palMode").toString())

        key(KeyEvent.KEYCODE_ESCAPE)
        assertEquals("Escape returns to the editor", "EDITOR", state("focus").toString())

        key(KeyEvent.KEYCODE_P, CTRL)
        assertEquals("a second Ctrl+P opens it again", "PALETTE", state("focus").toString())
        assertEquals("and it is the FILES palette again", "FILES", state("palMode").toString())
    }

    @Test fun ctrlShiftPOpensTheCommandPalette() {
        key(KeyEvent.KEYCODE_P, CTRL or SHIFT)
        assertEquals("PALETTE", state("focus").toString())
        assertEquals("Ctrl+Shift+P is the COMMANDS palette", "COMMANDS", state("palMode").toString())
    }
}
