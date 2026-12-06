package app.keyport.ide

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.*
import org.junit.AfterClass
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

class TaProvider : ContentProvider() {
    companion object { lateinit var file: java.io.File }
    override fun onCreate() = true
    override fun query(u: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor =
        MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)).also { it.addRow(arrayOf("ta.txt", file.length())) }
    override fun getType(u: Uri) = "text/plain"
    override fun openFile(u: Uri, mode: String): ParcelFileDescriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    override fun insert(u: Uri, v: ContentValues?): Uri? = null
    override fun delete(u: Uri, s: String?, a: Array<String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0
}

class DenyProvider : ContentProvider() {
    override fun onCreate() = true
    override fun query(u: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?): Cursor? = throw SecurityException("no grant")
    override fun getType(u: Uri) = "text/plain"
    override fun openFile(u: Uri, mode: String): ParcelFileDescriptor = throw SecurityException("no grant")
    override fun insert(u: Uri, v: ContentValues?): Uri? = null
    override fun delete(u: Uri, s: String?, a: Array<String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34])
class S11Test {
    companion object {
        /**
         * S11Test is the only class in this suite that leaves a pending global-snapshot write behind: flipwhere read
         * false at Chrome's and DFE's @AfterClass (both at snapshotId 108) and true at this class's @AfterClass
         * (snapshotId 146). Applying it here, where it is produced, is what lets the compose classes after it settle:
         * their entry idle at ComposeUiTest.android.kt:326 is pinned by Snapshot.current.hasPendingChanges(), which is
         * process-wide and survives the fresh environment each rule builds. Without this, thirteen of the suite's
         * failures are pre-body idle timeouts.
         *
         * Twice, with a 16ms looper drain between: the first reading proves a write had landed by then, not that no
         * later one can. Nothing drains the paused looper after this teardown for the rest of the run, so the only
         * late arrival possible is a live non-daemon thread writing mutableStateOf from its own thread, and the second
         * flush catches that instead of silently missing it.
         *
         * @AfterClass is safe for Snapshot access - it runs inside sandbox.runOnMainThread long after Robolectric's
         * AndroidTestEnvironment exists. @BeforeClass is not: it runs before setUpApplicationState and initializes
         * android.os.Looper outside it (ExceptionInInitializerError, run 47689246722), which poisons any filtered run.
         *
         * Liveness trade: if this class throws before @AfterClass, the flush stops happening and the compose classes
         * after it hang again. That would look like a regression in the flush and is a failure in S11Test.
         */
        @JvmStatic
        @AfterClass
        fun kpFlushAtClassEnd() {
            KpFlush.run("S11Test-flush1")
            try {
                org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper())
                    .idleFor(java.time.Duration.ofMillis(16))
            } catch (e: Throwable) {
                println("KPFLUSH S11Test drain THREW ${e::class.java.name}: ${e.message}")
            }
            KpFlush.run("S11Test-flush2")
        }
    }

    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun docsOf(a: MainActivity): List<Pair<String, String>> {
        @Suppress("UNCHECKED_CAST") val d = field(a, "docs") as List<Doc>
        return d.map { it.name to it.content.toString() }
    }

    private fun waitFor(a: MainActivity, cond: () -> Boolean) {
        val end = System.currentTimeMillis() + 8000
        while (!cond() && System.currentTimeMillis() < end) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle(); Thread.sleep(50)
        }
    }

    @Test fun contentViewIntentOpensATabWithTheDisplayNameOnColdStart() {
        TaProvider.file = java.io.File.createTempFile("tafile", ".txt").also { it.writeText("hello from ta\n") }
        Robolectric.buildContentProvider(TaProvider::class.java).create("app.keyport.test")
        val uri = Uri.parse("content://app.keyport.test/1000000020")
        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/plain").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val a = Robolectric.buildActivity(MainActivity::class.java, intent).setup().get()
        waitFor(a) { docsOf(a).any { it.second.contains("hello from ta") } }
        val docs = docsOf(a)
        assertTrue("a tab with the file text: $docs", docs.any { it.second.contains("hello from ta") })
        assertTrue("tab is named by the display name: $docs", docs.any { it.first == "ta.txt" })
        assertEquals("no stray empty untitled tab: $docs", 1, docs.size)
        val names = a.getSharedPreferences("keyport", 0).getString("recent_names", null)
        assertEquals("ta.txt", RecentNames.get(names, uri.toString()))
        assertTrue("recent entry recorded", a.getSharedPreferences("keyport", 0).getString("recent_files", "")!!.contains("1000000020"))
    }

    @Test fun unreadableContentUriShowsADialogAndNoRecent() {
        Robolectric.buildContentProvider(DenyProvider::class.java).create("app.keyport.deny")
        val uri = Uri.parse("content://app.keyport.deny/1000000020")
        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/plain")
        val a = Robolectric.buildActivity(MainActivity::class.java, intent).setup().get()
        val end = System.currentTimeMillis() + 8000
        var d: android.app.AlertDialog? = null
        while (d == null && System.currentTimeMillis() < end) {
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle(); Thread.sleep(50)
            d = org.robolectric.shadows.ShadowAlertDialog.getLatestAlertDialog()
        }
        assertNotNull("a visible error dialog", d)
        val msg = org.robolectric.Shadows.shadowOf(d!!).message.toString()
        assertTrue("says why: $msg", msg.contains("No permission") && msg.contains("1000000020"))
        assertEquals("", a.getSharedPreferences("keyport", 0).getString("recent_files", "") ?: "")
    }
}

class S11PureTest {
    @Test fun earlyInputIsHeldInOrderUntilTheShellIsReady() {
        val e = EarlyInput()
        assertNull(e.offer("e")); assertNull(e.offer("cho hi")); assertNull(e.offer("\r"))
        assertFalse(e.ready)
        assertEquals("echo hi\r", e.markReady())
        assertEquals("x", e.offer("x"))                 // after ready it goes straight through
        assertEquals("", e.markReady())                 // second call: nothing queued, no duplicate
        e.reset(); assertNull(e.offer("a")); assertEquals("a", e.markReady())
    }

    @Test fun promptDetection() {
        assertTrue(PromptCheck.looksReady("KeyPort shell: BusyBox ash, tty /dev/pts/0\r\nkeyport\$ "))
        assertTrue(PromptCheck.looksReady("root@h:~# "))
        assertFalse(PromptCheck.looksReady("")); assertFalse(PromptCheck.looksReady("loading..."))
    }

    @Test fun recentNamesKeepTheDisplayName() {
        var raw: String? = null
        raw = RecentNames.put(raw, "content://media/external/downloads/1000000020", "ta.txt")
        raw = RecentNames.put(raw, "content://x/2", "b.py")
        assertEquals("ta.txt", RecentNames.get(raw, "content://media/external/downloads/1000000020"))
        assertEquals("b.py", RecentNames.get(raw, "content://x/2")); assertNull(RecentNames.get(raw, "content://x/3"))
        raw = RecentNames.put(raw, "content://x/2", "c.py"); assertEquals("c.py", RecentNames.get(raw, "content://x/2"))
        assertNull(RecentNames.get(null, "u"))
    }

    @Test fun installAppletsIsReusedOnTheSecondStart() {
        val src = java.io.File("src/main/jniLibs/x86_64/libbusybox.so")
        val dir = java.nio.file.Files.createTempDirectory("kp11").toFile()
        val bb = java.io.File(dir, "libbusybox.so"); src.copyTo(bb); bb.setExecutable(true)
        org.junit.Assume.assumeTrue(runCatching { ProcessBuilder(bb.path, "--help").start().waitFor() >= 0 }.getOrDefault(false))
        val apps = java.io.File(dir, "bin")
        val a = LocalShell.installApplets(bb.path, apps)!!
        val marker = java.io.File(apps, "marker").also { it.writeText("x") }
        assertEquals(a, LocalShell.installApplets(bb.path, apps))
        assertTrue("second start must not rebuild the directory", marker.exists())
        val bb2 = java.io.File(dir, "other.so"); src.copyTo(bb2); bb2.setExecutable(true)
        assertNotNull(LocalShell.installApplets(bb2.path, apps)); assertFalse("a different binary rebuilds it", marker.exists())
    }
}

class S11HoldTest {
    @Test fun holdQueuesAgainAndFlushesInOrder() {
        val e = EarlyInput(); e.markReady()
        assertEquals("a", e.offer("a"))
        e.hold()
        assertNull(e.offer("b")); assertNull(e.offer("c"))
        assertEquals("bc", e.markReady())
        assertEquals("d", e.offer("d"))
    }
}
