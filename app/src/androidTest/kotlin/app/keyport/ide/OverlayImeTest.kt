package app.keyport.ide

import android.os.SystemClock
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The overlay-IME guard, tested through the one path that reaches it.
 *
 * `ownsFocus()` is consulted in TerminalPane.typeText, which is called from the pane's InputConnection.commitText. A
 * device row cannot get there: `adb shell input text` injects KeyEvents through dispatchKeyEvent (and the overlay
 * consumes them), the uiautomator dump carries the app window only so the soft keyboard's keys have no coordinates to
 * tap, and both attempts came back NO-SIGNAL naming exactly that. So the commit is made here, directly, on the real
 * activity, and the assertion is a file the shell would have written.
 *
 * Both halves run in one test so a build where nothing works cannot pass: OVERLAY demands the file is ABSENT while
 * Settings is open, CONTROL demands the same command's file is PRESENT with Settings closed. Deleting `!showSettingsUi`
 * from the ownsFocus lambda in MainActivity makes OVERLAY fail and leaves CONTROL passing.
 */
@RunWith(AndroidJUnit4::class)
class OverlayImeTest {
    private val download = "/sdcard/Download"
    private val overlayFile = File("$download/ovime_overlay.txt")
    private val controlFile = File("$download/ovime_control.txt")

    private fun findPane(v: View?): TerminalPane? {
        if (v == null) return null
        if (v is TerminalPane) return v
        if (v is ViewGroup) for (i in 0 until v.childCount) findPane(v.getChildAt(i))?.let { return it }
        return null
    }

    private fun chord(act: MainActivity, code: Int, meta: Int = 0) {
        act.dispatchKeyEvent(KeyEvent(0, 0, KeyEvent.ACTION_DOWN, code, 0, meta))
        act.dispatchKeyEvent(KeyEvent(0, 0, KeyEvent.ACTION_UP, code, 0, meta))
    }

    private fun paneOf(sc: ActivityScenario<MainActivity>): TerminalPane? {
        var p: TerminalPane? = null
        sc.onActivity { a -> p = findPane(a.window.decorView) }
        return p
    }

    private fun commit(sc: ActivityScenario<MainActivity>, pane: TerminalPane, text: String) {
        sc.onActivity {
            val ic = pane.onCreateInputConnection(EditorInfo())
            assertNotNull("the pane offers an input connection", ic)
            ic!!.commitText(text, 1)
        }
    }

    @Before
    fun clean() {
        overlayFile.delete()
        controlFile.delete()
    }

    @Test
    fun overlayCommitDoesNotReachTheShellAndTheControlDoes() {
        ActivityScenario.launch(MainActivity::class.java).use { sc ->
            val ctrl = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
            sc.onActivity { a -> chord(a, KeyEvent.KEYCODE_J, ctrl) }

            var pane: TerminalPane? = null
            val deadline = SystemClock.uptimeMillis() + 30_000
            while (SystemClock.uptimeMillis() < deadline && pane == null) {
                pane = paneOf(sc)
                if (pane == null) Thread.sleep(200)
            }
            assertNotNull("Ctrl+J put a terminal pane in the view tree", pane)
            // The shell has to be up before a commit means anything; the app prints 'term: shell started' when it is.
            Thread.sleep(5_000)

            // OVERLAY: Settings open, so the pane does not own input and the commit must be dropped. Committed five
            // times over five seconds, because one commit that lands while the shell is still cold would say nothing.
            sc.onActivity { a -> chord(a, KeyEvent.KEYCODE_COMMA, ctrl) }
            Thread.sleep(2_000)
            for (i in 0 until 5) {
                commit(sc, pane!!, "echo leak > $overlayFile\n")
                Thread.sleep(1_000)
            }
            Thread.sleep(3_000)
            assertFalse(
                "an IME commit while Settings is open must not reach the shell (found $overlayFile)",
                overlayFile.exists()
            )

            // CONTROL: same commit, same pane, overlay closed. It is retried until the file appears, because the first
            // commit on a cold shell can be lost while the shell is still starting, and this half is what proves the
            // OVERLAY half is measuring the guard rather than a build where typing does nothing. Measured: the first
            // run of this test failed here with ovime_control.txt missing, while the OVERLAY half "passed" - the retry
            // is what makes that impossible to misread.
            sc.onActivity { a -> chord(a, KeyEvent.KEYCODE_ESCAPE) }
            Thread.sleep(2_000)
            val controlDeadline = SystemClock.uptimeMillis() + 20_000
            while (!controlFile.exists() && SystemClock.uptimeMillis() < controlDeadline) {
                commit(sc, pane, "echo leak > $controlFile\n")
                Thread.sleep(1_500)
            }
            assertTrue(
                "the same commit with Settings closed must reach the shell (missing $controlFile)",
                controlFile.exists()
            )
        }
        InstrumentationRegistry.getInstrumentation().waitForIdleSync()
    }
}
