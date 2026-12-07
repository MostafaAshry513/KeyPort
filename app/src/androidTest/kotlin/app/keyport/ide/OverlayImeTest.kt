package app.keyport.ide

import android.graphics.Rect
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.accessibility.AccessibilityNodeInfo
import android.view.inputmethod.EditorInfo
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The overlay-IME guard, tested through the one path that reaches it, with the vulnerable state proved first.
 *
 * `ownsFocus()` is `focus == Focus.TERMINAL && !showSettingsUi`, and TerminalPane.typeText drops every IME commit when
 * it is false. A device row cannot get here: `adb shell input text` injects KeyEvents through dispatchKeyEvent (the
 * overlay consumes them), and the uiautomator dump carries the app window only, so the soft keyboard's keys have no
 * coordinates to tap. So the commit is made here, directly, on the real activity, and the assertion is a file the
 * shell would have written.
 *
 * Ctrl+Comma is NOT the way to open Settings from a terminal: MainActivity routes `TermAppChord.SETTINGS` to
 * `goFocus(Focus.EDITOR); openSettings()`, so focus leaves TERMINAL and the drop would come from the focus term. A
 * violating build (ownsFocus without `!showSettingsUi`) passed exactly that way, five drops and no file. The path that
 * reaches the guard is the activity bar's Settings button: tapped with the palette closed it sets showSettingsUi and
 * leaves focus on TERMINAL, so `!showSettingsUi` is the only term left to decide it.
 *
 * The OVERLAY half therefore proves the vulnerable state before it commits anything, from the app's own log line
 * (`settings-ime ... focus=...`, written when the panel opens) and from the guard's own decision: the overlay is up,
 * focus is still TERMINAL, and ownsFocus() is false. If any of the three is not observable the test fails as measuring
 * nothing, rather than passing on a build where the commits were dropped by something else.
 */
@RunWith(AndroidJUnit4::class)
class OverlayImeTest {
    private val download = "/sdcard/Download"
    private val overlayFile = File("$download/ovime_overlay.txt")
    private val controlFile = File("$download/ovime_control.txt")
    private val attempts = 5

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

    /** The app's own logcat, read through the instrumentation's shell so no app-uid log restriction applies. */
    private fun keyPortLog(): String = try {
        val pfd: ParcelFileDescriptor =
            InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand("logcat -d -s KeyPort:D")
        ParcelFileDescriptor.AutoCloseInputStream(pfd).use { it.readBytes().toString(Charsets.UTF_8) }
    } catch (t: Throwable) {
        ""
    }

    private fun settingsImeLines(): List<String> = keyPortLog().lines().filter { it.contains("settings-ime ") }

    private fun findByText(text: String): AccessibilityNodeInfo? {
        val ia = InstrumentationRegistry.getInstrumentation().uiAutomation
        val root = ia.rootInActiveWindow ?: return null
        val q = ArrayDeque<AccessibilityNodeInfo>()
        q.add(root)
        while (q.isNotEmpty()) {
            val n = q.removeLast()
            if (n.text?.toString() == text) return n
            for (i in 0 until n.childCount) n.getChild(i)?.let { q.add(it) }
        }
        return null
    }

    private fun tap(x: Int, y: Int) {
        val t = SystemClock.uptimeMillis()
        val inst = InstrumentationRegistry.getInstrumentation()
        inst.sendPointerSync(MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x.toFloat(), y.toFloat(), 0))
        inst.sendPointerSync(MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x.toFloat(), y.toFloat(), 0))
    }

    /** Taps the activity bar's Settings button - the one entry point that opens the panel without moving focus. */
    private fun openSettingsPanel(): Boolean {
        val n = findByText("Settings") ?: return false
        var cur: AccessibilityNodeInfo? = n
        while (cur != null) {
            if (cur.isClickable && cur.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
            cur = cur.parent
        }
        val r = Rect()
        n.getBoundsInScreen(r)
        if (r.width() <= 0 || r.height() <= 0) return false
        tap(r.centerX(), r.centerY())
        return true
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

            // THE TWO HALVES ARE IDENTICAL ON PURPOSE: same commit loop, same count, same spacing, same code path.
            // CONTROL runs FIRST and must land a file, so the commit path is shown to work before absence is read as
            // anything; then OVERLAY runs the same loop in the vulnerable state and must not.
            val p = pane!!
            fun loop(file: File): Boolean {
                for (i in 0 until attempts) {
                    commit(sc, p, "echo leak > $file\n")
                    Thread.sleep(1_000)
                }
                Thread.sleep(3_000)
                return file.exists()
            }

            // CONTROL: no overlay, so the pane owns input and the commit must reach the shell.
            sc.onActivity { a -> chord(a, KeyEvent.KEYCODE_ESCAPE) }
            Thread.sleep(1_000)
            assertTrue(
                "the commit path must land a file with Settings closed, or this test measures nothing " +
                    "(missing $controlFile after $attempts commits)",
                loop(controlFile)
            )

            // OVERLAY: open the panel the one way that does not move focus, and prove the vulnerable state first.
            val before = settingsImeLines().size
            assertTrue(
                "the activity bar has no Settings button in the accessibility tree, so this test cannot reach the " +
                    "guard at all",
                openSettingsPanel()
            )
            var focusInLog: String? = null
            val openDeadline = SystemClock.uptimeMillis() + 15_000
            while (SystemClock.uptimeMillis() < openDeadline && focusInLog == null) {
                Thread.sleep(300)
                val lines = settingsImeLines()
                if (lines.size > before) focusInLog = Regex("focus=([A-Za-z]+)").find(lines.last())?.groupValues?.get(1)
            }
            assertEquals(
                "the panel did not open with focus on the terminal (log focus=$focusInLog): the commits would be " +
                    "dropped by the focus term, not by the guard, so this half would measure nothing",
                "TERMINAL",
                focusInLog
            )
            assertFalse(
                "the guard did not decide this: ownsFocus() is true while Settings is open and focus is TERMINAL, " +
                    "so the commits below are the guard's to drop and it is not dropping them",
                p.ownsFocus()
            )

            assertFalse(
                "an IME commit while Settings is open must not reach the shell (found $overlayFile after $attempts commits)",
                loop(overlayFile)
            )
        }
        InstrumentationRegistry.getInstrumentation().waitForIdleSync()
    }
}
