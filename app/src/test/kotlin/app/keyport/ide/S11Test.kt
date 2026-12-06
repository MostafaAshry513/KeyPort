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
import androidx.test.core.app.ActivityScenario
import org.junit.After
import org.junit.Assert.*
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
    private val scenarios = ArrayList<ActivityScenario<MainActivity>>()

    /**
     * Every MainActivity this class builds is launched and disposed through ActivityScenario, which drives the
     * lifecycle through the main looper - the same route the compose-rule classes take, via ActivityScenarioRule's
     * after() calling scenario.close(). Nothing about the assertions or the intent changes: this arm asks only
     * whether that route removes the poison. JUnit runs this even when an assertion fails, so the disposal is as
     * unconditional as a finally block.
     *
     * A throwable here is the finding, not a nuisance, so it is printed verbatim rather than rethrown.
     */
    @After
    fun closeTheScenariosItLaunched() {
        var closed = 0
        for (sc in scenarios) {
            try {
                sc.close()
                closed++
            } catch (t: Throwable) {
                println("KPPROBE[scenario] threw ${t.javaClass.name}: ${t.message}")
            }
        }
        println("KPPROBE[scenario] launched=${scenarios.size} closed=$closed")
        scenarios.clear()
    }

    private fun launch(intent: Intent): MainActivity {
        val sc = ActivityScenario.launch<MainActivity>(intent)
        scenarios.add(sc)
        var a: MainActivity? = null
        sc.onActivity { a = it }
        return a!!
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
        val a = launch(intent)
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
        val a = launch(intent)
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
