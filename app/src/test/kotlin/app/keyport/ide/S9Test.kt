package app.keyport.ide

import android.view.KeyEvent
import androidx.compose.runtime.MutableState
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.*
import org.junit.BeforeClass
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S9Test {

    companion object {
        /** A blinking cursor re-posts itself every 500 ms, so Compose never reports idle and every test in
         *  this class waits out Espresso's 60 s timeout. The row under test does not need the blink. */
        @BeforeClass @JvmStatic fun steadyCursor() { io.github.rosemoe.sora.widget.CodeEditor.defaultCursorBlinkPeriod = 0 }
    }
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)
    @Suppress("UNCHECKED_CAST")
    private fun focusOf(a: MainActivity): String = (field(a, "focus\$delegate") as MutableState<Any>).value.toString()
    private fun key(code: Int, meta: Int = 0) {
        val a = rule.activity
        rule.runOnUiThread {
            val t = android.os.SystemClock.uptimeMillis()
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_DOWN, code, 0, meta))
            a.dispatchKeyEvent(KeyEvent(t, t, KeyEvent.ACTION_UP, code, 0, meta))
        }
        rule.waitForIdle()
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofSeconds(3))
    }
    private val CTRL = KeyEvent.META_CTRL_ON or KeyEvent.META_CTRL_LEFT_ON

    // Android focus is granted on a later traversal than the key dispatch, so asserting hasFocus() right after the
    // key races the ViewRoot: 4255381 failed here at 12s and the same sha passed two minutes later. This pumps the
    // looper until the view really holds focus, then gives up; it never calls requestFocus, so a focus bug that
    // the app does not fix still fails the assertion.
    private fun awaitFocus(v: android.view.View, ms: Long = 5000): Boolean {
        val deadline = System.currentTimeMillis() + ms
        while (System.currentTimeMillis() < deadline) {
            if (v.hasFocus()) return true
            rule.waitForIdle()
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(100))
        }
        return v.hasFocus()
    }

    @Test fun ctrlBacktickMovesFocusToTerminalAndTextFollows() {
        val a = rule.activity
        rule.waitForIdle()
        assertEquals("EDITOR", focusOf(a))
        key(KeyEvent.KEYCODE_GRAVE, CTRL)
        assertEquals("TERMINAL", focusOf(a))
        @Suppress("UNCHECKED_CAST") val terms = field(a, "terms") as List<TerminalPane>
        assertTrue("terminal pane exists after the panel opens", terms.isNotEmpty())
        assertTrue("terminal view holds Android focus", awaitFocus(terms[0]))
        for (c in listOf(KeyEvent.KEYCODE_E, KeyEvent.KEYCODE_C, KeyEvent.KEYCODE_H, KeyEvent.KEYCODE_O)) key(c)
        assertEquals("echo", terms[0].pendingLine)
        // already open: a second round trip
        key(KeyEvent.KEYCODE_GRAVE, CTRL)
        assertEquals("EDITOR", focusOf(a))
        key(KeyEvent.KEYCODE_GRAVE, CTRL)
        assertEquals("TERMINAL", focusOf(a))
        assertTrue("terminal holds Android focus on the second round trip", awaitFocus(terms[0]))
    }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S9ShellTest {
    private fun mv(v: android.view.View, a: Int, x: Float, y: Float, t0: Long, dt: Long) =
        v.dispatchTouchEvent(android.view.MotionEvent.obtain(t0, t0 + dt, a, x, y, 0))

    @Test fun tapOnTheEditorReportsATapButADragDoesNot() {
        val act = org.robolectric.Robolectric.buildActivity(android.app.Activity::class.java).setup().get()
        val ed = KpEditor(act); ed.setText("x = 1"); act.setContentView(ed)
        ed.measure(android.view.View.MeasureSpec.makeMeasureSpec(1080, android.view.View.MeasureSpec.EXACTLY), android.view.View.MeasureSpec.makeMeasureSpec(600, android.view.View.MeasureSpec.EXACTLY))
        ed.layout(0, 0, 1080, 600)
        var taps = 0; ed.onTapped = { taps++ }
        val t = android.os.SystemClock.uptimeMillis()
        mv(ed, android.view.MotionEvent.ACTION_DOWN, 300f, 200f, t, 0); mv(ed, android.view.MotionEvent.ACTION_UP, 302f, 201f, t, 80)
        assertEquals(1, taps)
        mv(ed, android.view.MotionEvent.ACTION_DOWN, 300f, 200f, t, 0); mv(ed, android.view.MotionEvent.ACTION_UP, 300f, 400f, t, 80)
        assertEquals("a drag is not a tap", 1, taps)
        mv(ed, android.view.MotionEvent.ACTION_DOWN, 300f, 200f, t, 0); mv(ed, android.view.MotionEvent.ACTION_UP, 300f, 200f, t, 900)
        assertEquals("a long press is not a tap", 1, taps)
    }

    @Test fun shellTitleAndBannerSayWhichShellRuns() {
        assertEquals("shell (ash)", LocalShell.title("/data/user/0/app.keyport.ide/files/bin/busybox"))
        assertEquals("shell (sh)", LocalShell.title(LocalShell.SYSTEM_SH))
        assertTrue(LocalShell.rc(true).contains("tty \$(tty)")); assertFalse(LocalShell.rc(false).contains("tty"))
    }

    /** The bundled BusyBox on a real pty (util-linux `script`): it gets a controlling tty, runs the rc banner and `tty` answers. */
    @Test fun busyboxAshOnAPtyHasAControllingTty() {
        val script = listOf("/usr/bin/script", "/bin/script").firstOrNull { java.io.File(it).canExecute() }
        org.junit.Assume.assumeTrue("script not installed", script != null)
        val src = java.io.File("src/main/jniLibs/x86_64/libbusybox.so")
        val dir = java.nio.file.Files.createTempDirectory("kp9").toFile()
        val bb = java.io.File(dir, "libbusybox.so"); src.copyTo(bb); bb.setExecutable(true)
        val run = LocalShell.installApplets(bb.path, java.io.File(dir, "bin"))
        org.junit.Assume.assumeTrue("host cannot run busybox", run != null)
        val rc = java.io.File(dir, "rc").also { it.writeText(LocalShell.rc(true)) }
        val pb = ProcessBuilder(script, "-qec", "$run ash", "/dev/null").redirectErrorStream(true)
        pb.environment()["ENV"] = rc.path; pb.environment()["PATH"] = java.io.File(dir, "bin").path + ":/usr/bin:/bin"; pb.environment()["TERM"] = "xterm-256color"
        val p = pb.start()
        p.outputStream.use { it.write("tty\nsleep 30\n".toByteArray()); it.flush(); Thread.sleep(800); it.write(3); it.flush(); Thread.sleep(500); it.write("echo back\nexit\n".toByteArray()) }
        val out = p.inputStream.readBytes().toString(Charsets.ISO_8859_1); p.waitFor()
        assertTrue("banner with a pts tty: $out", Regex("BusyBox ash, tty /dev/pts/\\d+").containsMatchIn(out))
        assertTrue("tty command answers: $out", Regex("\n/dev/pts/\\d+").containsMatchIn(out.replace("\r", "")))
        assertTrue("Ctrl+C interrupts sleep and the shell goes on: $out", out.contains("back"))
    }
}
