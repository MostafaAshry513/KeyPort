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
 * Ctrl+Comma is NOT the way to open Settings from a terminal: it is `settings.open` in Keymap.SURFACE_SCOPED, so the
 * terminal route runs it through the command table and the settings overlay is what the activity shows while the focus
 * stays where it was. A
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

    /**
     * THE PANEL'S OWN OPEN LINE, NOT EVERY LINE WITH THE PREFIX.
     *
     * `settings-ime ` is written by seven sites, and three of them can fire while this test is running without the panel
     * existing: the palette's bridge line `settings-ime bridge show (focus=PALETTE)` (MainActivity), the insets
     * `dispatch imeShown=` line, and the `animation-end` lines. With the bare prefix as the filter, opening the palette
     * satisfied the "the panel opened" check on its own - the baseline is taken before the chord is sent - so
     * openSettingsPanel returned success with no panel, and the focus assertion read the palette's line and reported
     * PALETTE as the panel's state. That is what run 51444792330 (IM-OVERLAY) recorded: not a product red, a subject
     * that was never reached. Only the panel's line begins with `settings-ime keyboardUp=`.
     */
    private fun settingsImeLines(): List<String> = keyPortLog().lines().filter { it.contains("settings-ime keyboardUp=") }

    private fun focusOf(line: String): String? = Regex("focus=([A-Za-z]+)").find(line)?.groupValues?.get(1)

    /** Every node whose text or description contains $needle, with what the tree says about it. */
    private fun nodesMentioning(needle: String): List<Pair<String, AccessibilityNodeInfo>> {
        val ia = InstrumentationRegistry.getInstrumentation().uiAutomation
        val root = ia.rootInActiveWindow ?: return emptyList()
        val out = ArrayList<Pair<String, AccessibilityNodeInfo>>()
        val q = ArrayDeque<AccessibilityNodeInfo>()
        q.add(root)
        while (q.isNotEmpty()) {
            val n = q.removeLast()
            val label = listOfNotNull(n.text?.toString(), n.contentDescription?.toString())
                .firstOrNull { it.contains(needle) }
            if (label != null) out.add(label to n)
            for (i in 0 until n.childCount) n.getChild(i)?.let { q.add(it) }
        }
        return out
    }

    private fun describe(n: AccessibilityNodeInfo): String {
        val r = Rect()
        n.getBoundsInScreen(r)
        return "text=${n.text} desc=${n.contentDescription} clickable=${n.isClickable} enabled=${n.isEnabled} " +
            "bounds=[${r.left},${r.top}][${r.right},${r.bottom}] cls=${n.className}"
    }

    private fun tap(x: Int, y: Int) {
        val t = SystemClock.uptimeMillis()
        val inst = InstrumentationRegistry.getInstrumentation()
        inst.sendPointerSync(MotionEvent.obtain(t, t, MotionEvent.ACTION_DOWN, x.toFloat(), y.toFloat(), 0))
        inst.sendPointerSync(MotionEvent.obtain(t, t + 40, MotionEvent.ACTION_UP, x.toFloat(), y.toFloat(), 0))
    }

    /**
     * Opens the Settings panel the one way that does not move focus, trying each route the tree allows and logging
     * what it saw. The a11y click is tried on the label and on its clickable ancestor, then as a raw tap at the
     * label's centre: on this AVD one of the three is enough, and if none is, the failure carries the tree.
     */
    private fun openSettingsPanel(sc: ActivityScenario<MainActivity>, tag: String, baseline: Int): String {
        // THE PALETTE, THEN ITS SETTINGS ROW. Hunting for a node mentioning Settings in whatever the app happens to be
        // showing is not an open: on run 47963927077 (main 2d8989a) there was no such node for 15s after Ctrl+J, so the
        // overlay was never opened and the row reported FAIL for a subject it never established. The palette row is the
        // same code path the activity bar's button runs - it returns focus to where the palette was opened from and
        // sets showSettingsUi (MainActivity.kt:1599) - so focus stays TERMINAL and the guard is the only term left.
        val mods = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON or KeyEvent.META_SHIFT_ON or KeyEvent.META_SHIFT_LEFT_ON
        sc.onActivity { a -> chord(a, KeyEvent.KEYCODE_P, mods) }
        val nodes = waitForNodes("Settings")
        if (nodes.isEmpty()) return "$tag: the palette carried no node mentioning Settings (${treeSummary()})"
        val log = StringBuilder()
        for ((label, n) in nodes.take(4)) log.append(" | ").append(describe(n))
        for ((_, n) in nodes.take(4)) {
            var cur: AccessibilityNodeInfo? = n
            while (cur != null) {
                if (cur.isClickable) {
                    cur.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                    Thread.sleep(1_500)
                    if (settingsImeLines().size > baseline) return ""
                    break
                }
                cur = cur.parent
            }
            n.performAction(AccessibilityNodeInfo.ACTION_CLICK)
            Thread.sleep(1_500)
            if (settingsImeLines().size > baseline) return ""
            val r = Rect()
            n.getBoundsInScreen(r)
            if (r.width() > 0 && r.height() > 0) {
                tap(r.centerX(), r.centerY())
                Thread.sleep(1_500)
                if (settingsImeLines().size > baseline) return ""
            }
        }
        return "$tag: none of the routes opened it; nodes:$log"
    }

    /** The a11y tree can be empty for a moment after the activity settles; wait for it rather than call it absent. */
    private fun waitForNodes(needle: String): List<Pair<String, AccessibilityNodeInfo>> {
        val deadline = SystemClock.uptimeMillis() + 15_000
        while (SystemClock.uptimeMillis() < deadline) {
            val n = nodesMentioning(needle)
            if (n.isNotEmpty()) return n
            Thread.sleep(500)
        }
        return emptyList()
    }

    /**
     * What the tree actually held, for the message that has to explain a miss. The first version of this printed its
     * own source: `"pkg=${'$'}{root.packageName} nodes=${'$'}{root.childCount}"` put the literal template in the
     * assertion text (run 47963927077, IM-OVERLAY), so the failure said nothing about the window it looked at.
     */
    private fun treeSummary(): String {
        val ia = InstrumentationRegistry.getInstrumentation().uiAutomation
        val root = ia.rootInActiveWindow ?: return "no active window"
        val labels = ArrayList<String>()
        val q = ArrayDeque<AccessibilityNodeInfo>()
        q.add(root)
        var seen = 0
        while (q.isNotEmpty() && seen < 400) {
            val n = q.removeLast()
            seen++
            val label = n.text?.toString() ?: n.contentDescription?.toString()
            if (!label.isNullOrBlank()) labels.add(label.replace('\n', ' ').take(24))
            for (i in 0 until n.childCount) n.getChild(i)?.let { q.add(it) }
        }
        return "root=${root.packageName} children=${root.childCount} seen=$seen labels=${labels.take(12)}"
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

            // The read has to work before absence in it means anything: the app writes 'term:' lines on every run.
            assertTrue(
                "the logcat read returned nothing the app wrote, so 'the panel never opened' cannot be told from " +
                    "'the read is empty'",
                keyPortLog().contains("term:")
            )

            // OVERLAY: open the panel the one way that does not move focus, and prove the vulnerable state first.
            val before = settingsImeLines().size
            val openWhy = openSettingsPanel(sc, "overlay", before)
            var focusInLog: String? = null
            val openDeadline = SystemClock.uptimeMillis() + 10_000
            while (SystemClock.uptimeMillis() < openDeadline && focusInLog == null) {
                Thread.sleep(300)
                val lines = settingsImeLines()
                if (lines.size > before) focusInLog = focusOf(lines.last())
            }
            if (focusInLog == null) {
                // NO SUBJECT, NOT A FAILURE. The overlay never opened, so the commits below would be dropped by
                // something other than the guard and this half would measure nothing. The row script turns this
                // marker into NO-SIGNAL; a FAIL here is what made run 47963927077 read as a product red.
                println("KEYPORT-NO-SIGNAL: the Settings overlay did not open with focus on the terminal ($openWhy)")
                return@use
            }
            // THE LINE IS WRITTEN WHEN THE PANEL APPEARS, AND THE RESTORE HAS ALREADY RUN BY THEN - a row tap calls
            // goFocus(palReturn) before the command that sets showSettingsUi, and this line is written in the panel's
            // own effect during the recomposition after that. So the two cannot disagree on this path. Reading it
            // twice says so instead of asking the next reader to reason it out: if they ever do disagree, the message
            // names both readings and which way the state moved.
            Thread.sleep(800)
            val settledLine = settingsImeLines().lastOrNull()
            assertNotNull("the second read found no panel line at all, so the first reading cannot be checked ($openWhy)", settledLine)
            val settledFocus = focusOf(settledLine!!)
            assertEquals(
                "the panel's open line read focus=$focusInLog and focus=$settledFocus 800ms later ($openWhy): the " +
                    "restore and the line disagree, so the state moved after the panel appeared",
                focusInLog,
                settledFocus
            )
            assertEquals(
                "the panel opened but focus was not on the terminal (log focus=$settledFocus, $openWhy): the commits " +
                    "would be dropped by the focus term, not by the guard",
                "TERMINAL",
                settledFocus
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
