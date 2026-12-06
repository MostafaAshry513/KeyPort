package app.keyport.ide

import android.view.KeyEvent
import androidx.compose.runtime.MutableState
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowToast

/**
 * The debug keys through the real dispatcher. KeymapTest only proves a command id exists; these three
 * prove the KEY reaches the handler, which is what was broken: F9 had no case in dispatchKeyEvent, so the
 * default "f9" binding never fired, and Ctrl+F5 fell into the plain-F5 branch and ran the file instead of
 * starting pdb. Each assertion reads an effect of the command, not the key event's return value.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class DebugKeyRouteTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private val CTRL = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON
    private val SHIFT = KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON

    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    @Suppress("UNCHECKED_CAST")
    private fun docsOf(a: MainActivity): MutableList<Doc> = field(a, "docs") as MutableList<Doc>

    /** Opens a doc the way the app does: appended and made active. */
    private fun openDoc(a: MainActivity, name: String, text: String): Doc {
        val d = Doc(null, name, text)
        rule.runOnUiThread {
            docsOf(a).add(d)
            val f = a.javaClass.getDeclaredField("active\$delegate").also { it.isAccessible = true }
            @Suppress("UNCHECKED_CAST") (f.get(a) as MutableState<Int>).value = docsOf(a).size - 1
        }
        rule.waitForIdle()
        return d
    }

    private fun key(a: MainActivity, code: Int, meta: Int = 0): Boolean {
        var down = false
        rule.runOnUiThread {
            val t = android.os.SystemClock.uptimeMillis()
            down = a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
        }
        rule.waitForIdle()
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(300))
        return down
    }

    @Test fun f9TogglesABreakpointOnTheCaretLine() {
        val a = rule.activity
        rule.waitForIdle()
        val d = openDoc(a, "dbg.py", "one\ntwo\nthree\n")
        assertNotNull("the editor is composed, so the caret exists", field(a, "ed1"))
        assertTrue("F9 is consumed by the app", key(a, KeyEvent.KEYCODE_F9))
        assertEquals("F9 sets a breakpoint on the caret line (0)", setOf(0), d.breakpoints.toSet())
        key(a, KeyEvent.KEYCODE_F9)
        assertTrue("F9 is a toggle: the second press clears it", d.breakpoints.isEmpty())
    }

    @Test fun ctrlF5StartsTheDebuggerAndPlainF5StillRuns() {
        val a = rule.activity
        rule.waitForIdle()
        openDoc(a, "notes.txt", "hello\n")   // not Python: each command says which one it is
        ShadowToast.reset()
        key(a, KeyEvent.KEYCODE_F5, CTRL)
        val ctrlToast = ShadowToast.getTextOfLatestToast() ?: ""
        assertTrue("Ctrl+F5 starts pdb, not the runner: '$ctrlToast'", ctrlToast.startsWith("Debug runs Python files"))
        ShadowToast.reset()
        key(a, KeyEvent.KEYCODE_F5)
        val f5Toast = ShadowToast.getTextOfLatestToast() ?: ""
        assertTrue("plain F5 still runs the file: '$f5Toast'", f5Toast.startsWith("No runner for"))
    }

    @Test fun stepKeysSayTheyNeedADebugSession() {
        val a = rule.activity
        rule.waitForIdle()
        openDoc(a, "dbg.py", "one\ntwo\n")
        ShadowToast.reset()
        assertTrue("F11 is consumed by the app", key(a, KeyEvent.KEYCODE_F11))
        val f11 = ShadowToast.getTextOfLatestToast() ?: ""
        assertTrue("F11 with no pdb session says so: '$f11'", f11.startsWith("Not debugging"))
        ShadowToast.reset()
        assertTrue("Shift+F11 is consumed by the app", key(a, KeyEvent.KEYCODE_F11, SHIFT))
        val sf11 = ShadowToast.getTextOfLatestToast() ?: ""
        assertTrue("Shift+F11 with no pdb session says so: '$sf11'", sf11.startsWith("Not debugging"))
    }
}
