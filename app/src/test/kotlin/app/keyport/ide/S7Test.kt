package app.keyport.ide

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.os.Looper
import android.os.Message
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import org.junit.Assert.*
import org.junit.Before
import org.junit.BeforeClass
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowPausedLooper

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S7Test {
    companion object {
        @JvmStatic
        @BeforeClass
        fun kpClassStart() {
            kpSnap("beforeclass-pre")
            try {
                Snapshot.sendApplyNotifications()
                kpSnap("beforeclass-post")
            } catch (e: Throwable) {
                kpSnapLine("KP_SNAP beforeclass-post THREW ${e::class.java.name}: ${e.message}")
            }
        }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    /**
     * Print-only: what the prefix left running. Robolectric resets the looper and its shadows between classes but it
     * does not kill threads, so a leaked thread would be invisible at every class boundary and would re-arm itself
     * inside the class that runs it. This says whether such a thread is alive here, and how deep the queue is.
     */
    @Before
    fun probeWhatThePrefixLeftBehind() {
        kpSnap("before")
        val stacks = Thread.getAllStackTraces()
        val waiters = stacks.entries.filter { e ->
            e.value.any { f -> f.className.startsWith("app.keyport") && f.methodName.contains("onCreate\$lambda") }
        }
        println(
            "KPPROBE[s11arm] liveThreads=${stacks.size} interpreterWaitThreads=${waiters.size} " +
                waiters.joinToString(" ") { "'${it.key.name}' state=${it.key.state} daemon=${it.key.isDaemon}" },
        )
        val shadow = shadowOf(Looper.getMainLooper()) as ShadowPausedLooper
        println("KPPROBE[s11arm] pending=${pendingCount()} idle=${shadow.isIdle} nextTask=${shadow.nextScheduledTaskTime}")
    }

    private fun pendingCount(): String {
        val queue = Looper.getMainLooper().queue
        var c: Class<*>? = queue.javaClass
        while (c != null) {
            try {
                val f = c.getDeclaredField("mMessages")
                f.isAccessible = true
                var m = f.get(queue) as? Message
                val nf = Message::class.java.getDeclaredField("next")
                nf.isAccessible = true
                var n = 0
                while (m != null && n < 2000) {
                    n++
                    m = nf.get(m) as? Message
                }
                return n.toString()
            } catch (e: NoSuchFieldException) {
                c = c.superclass
            }
        }
        return "UNAVAILABLE"
    }

    @Test fun tappingATabSelectsIt() {
        val picked = ArrayList<Int>()
        rule.setContent { TabStrip(listOf("a.py", "b.py", "c.py"), listOf(false, true, false), 2, false, { picked.add(it) }) }
        rule.onNodeWithText("a.py", useUnmergedTree = true).performClick()
        rule.onNodeWithText("\u25CF b.py", useUnmergedTree = true).performClick()
        assertEquals(listOf(0, 1), picked)
    }

    @Test fun termKeysMapPgUpPgDnAndClose() {
        assertEquals(TermKey.NEXT, TermKeys.classify(KeyEvent.KEYCODE_PAGE_DOWN, true, false))
        assertEquals(TermKey.PREV, TermKeys.classify(KeyEvent.KEYCODE_PAGE_UP, true, false))
        assertEquals(TermKey.CLOSE, TermKeys.classify(KeyEvent.KEYCODE_W, true, true))
        assertNull(TermKeys.classify(KeyEvent.KEYCODE_PAGE_UP, false, false))
        assertNull(TermKeys.classify(KeyEvent.KEYCODE_PAGE_UP, true, true))
        assertNull(TermKeys.classify(KeyEvent.KEYCODE_W, true, false))
        assertEquals(TermAppChord.COMMANDS, TermKeys.appChord(KeyEvent.KEYCODE_P, true, true, false))
        assertEquals(TermAppChord.GIT, TermKeys.appChord(KeyEvent.KEYCODE_G, true, true, false))
        assertEquals(TermAppChord.EXPLORER, TermKeys.appChord(KeyEvent.KEYCODE_E, true, true, false))
        assertEquals(TermAppChord.SETTINGS, TermKeys.appChord(KeyEvent.KEYCODE_COMMA, true, false, false))
        assertNull(TermKeys.appChord(KeyEvent.KEYCODE_P, true, false, false))
        assertNull(TermKeys.appChord(KeyEvent.KEYCODE_P, false, true, false))
        assertNull(TermKeys.appChord(KeyEvent.KEYCODE_P, true, true, true))
        for (k in intArrayOf(KeyEvent.KEYCODE_F, KeyEvent.KEYCODE_M, KeyEvent.KEYCODE_V, KeyEvent.KEYCODE_C, KeyEvent.KEYCODE_W, KeyEvent.KEYCODE_SPACE))
            assertNull(TermKeys.appChord(k, true, true, false))
    }

    private fun key(code: Int, meta: Int = 0) = KeyEvent(0, 0, KeyEvent.ACTION_DOWN, code, 0, meta)
    private val CS = KeyEvent.META_CTRL_ON or KeyEvent.META_SHIFT_ON

    @Test fun copyModeCopiesAndSaysSo() {
        val act = Robolectric.buildActivity(Activity::class.java).setup().get()
        val tp = TerminalPane(act, SshVault(act))
        val col = LinearLayout(act)
        col.addView(tp, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 700))
        act.setContentView(col)
        col.measure(View.MeasureSpec.makeMeasureSpec(1080, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(700, View.MeasureSpec.EXACTLY))
        col.layout(0, 0, 1080, 700)
        val notes = ArrayList<String>()
        tp.onNotice = { notes.add(it) }
        tp.onKey(key(KeyEvent.KEYCODE_M, CS))
        assertTrue("Ctrl+Shift+M enters copy mode", tp.inCopyMode)
        tp.onKey(key(KeyEvent.KEYCODE_ENTER))
        assertFalse(tp.inCopyMode)
        assertTrue("notice: $notes", notes.any { it.startsWith("copied") })
        val clip = (act.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip?.getItemAt(0)?.text?.toString()
        assertNotNull(clip)
    }

    @Test fun crlfFileKeepsCrlfAfterAnEdit() {
        val dec = EncodingTools.decode("a = 1\r\nb = 2\r\n".toByteArray())
        assertEquals(LineEnding.CRLF, dec.info.lineEnding)
        val edited = dec.text.replace("b = 2", "b = 3\nc = 4")
        assertEquals("a = 1\r\nb = 3\r\nc = 4\r\n", String(EncodingTools.encodeOrUtf8(edited, dec.info).first))
    }

    @Test fun hotCopyRemembersLineEndings() {
        val s = HotStore.eolEncode(mapOf("id1" to LineEnding.CRLF, "id2" to LineEnding.LF, "id=3" to LineEnding.CR))
        val m = HotStore.eolDecode(s)
        assertEquals(LineEnding.CRLF, m["id1"]); assertNull(m["id2"]); assertEquals(LineEnding.CR, m["id=3"])
        assertTrue(HotStore.eolDecode(null).isEmpty()); assertTrue(HotStore.eolDecode("garbage\nx=NOPE").isEmpty())
    }

    @Test fun shellPickPrefersTermuxThenBusyboxThenSh() {
        val bb = "/data/app/x/lib/arm64/libbusybox.so"
        assertEquals(LocalShell.TERMUX_BASH, LocalShell.pickShell({ true }, bb))
        assertEquals(bb, LocalShell.pickShell({ it == bb }, bb))
        assertEquals(LocalShell.SYSTEM_SH, LocalShell.pickShell({ false }, bb))
        assertEquals(listOf("busybox", "ash"), LocalShell.args(bb, "/rc").toList())
        assertTrue(LocalShell.env(bb, "/h", "/rc", "/h/bin").single { it.startsWith("PATH=") }.startsWith("PATH=/h/bin:"))
        assertTrue(LocalShell.env(LocalShell.SYSTEM_SH, "/h", "/rc", "/h/bin").single { it.startsWith("PATH=") }.startsWith("PATH=/system"))
    }

    /** Runs the real bundled x86_64 busybox on the build host (a phone needs the arm64 one; same build). */
    @Test fun bundledBusyboxRunsAshWithClearAndLs() {
        val src = java.io.File("src/main/jniLibs/x86_64/libbusybox.so")
        assertTrue(src.exists() && src.length() > 500_000)
        assertTrue(java.io.File("src/main/jniLibs/arm64-v8a/libbusybox.so").length() > 500_000)
        val dir = java.nio.file.Files.createTempDirectory("kp").toFile()
        val bb = java.io.File(dir, "libbusybox.so"); src.copyTo(bb); bb.setExecutable(true)
        assumeTrue("host cannot run it", runCatching { ProcessBuilder(bb.path, "--help").start().waitFor() >= 0 }.getOrDefault(false))
        val applets = java.io.File(dir, "bin")
        val run = LocalShell.installApplets(bb.path, applets)
        assertEquals(java.io.File(applets, "busybox").path, run)
        for (a in listOf("ls", "clear", "vi", "grep", "cat", "sed", "ash")) assertTrue(a, java.io.File(applets, a).exists())
        val rc = java.io.File(dir, "rc").also { it.writeText(LocalShell.rc()) }
        val pb = ProcessBuilder(run!!, "ash", "-c", "echo \$((2+3)); ls / | head -1; clear; echo done")
        pb.environment().clear(); LocalShell.env(run, dir.path, rc.path, applets.path).forEach { val (k, v) = it.split("=", limit = 2); pb.environment()[k] = v }
        val out = pb.redirectErrorStream(true).start().let { p -> val t = p.inputStream.readBytes().toString(Charsets.ISO_8859_1); p.waitFor(); t }
        assertTrue(out, out.startsWith("5\n"))
        assertTrue("clear works: $out", out.contains("\u001b[H\u001b[2J") || out.contains("\u001b[2J") || out.contains("\u001b[H"))
        assertTrue(out.trimEnd().endsWith("done"))
    }
}

/**
 * Snapshot state at class start, after sendApplyNotifications(), and at @Before, written to a FILE because a hung
 * class loses its stdout. The workflow uploads arm-status/kp-snapshot.txt with if: always().
 */
private fun kpSnapLine(line: String) {
    println(line)
    try {
        val f = java.io.File(System.getenv("GITHUB_WORKSPACE") ?: ".", "arm-status/kp-snapshot.txt")
        f.parentFile?.mkdirs()
        f.appendText(line + "\n")
    } catch (e: Throwable) {
        println("KP_SNAP_WRITE_FAILED ${e::class.java.name}: ${e.message}")
    }
}

private fun kpSnap(tag: String) {
    val line = try {
        val cur = Snapshot.current
        "KP_SNAP $tag pendingChanges=${cur.hasPendingChanges()} snapshotId=${cur.id} " +
            "threads=${Thread.getAllStackTraces().size} at=${System.currentTimeMillis()}"
    } catch (e: Throwable) {
        "KP_SNAP $tag THREW ${e::class.java.name}: ${e.message} at=${System.currentTimeMillis()}"
    }
    kpSnapLine(line)
}
