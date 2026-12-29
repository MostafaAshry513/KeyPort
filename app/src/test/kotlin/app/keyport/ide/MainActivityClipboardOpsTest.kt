package app.keyport.ide

import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF THREE CLIPBOARD HANDLERS, THROUGH THE ACTIVITY.
 *
 * `FileStats`, `TodoList` and `MdTableCsv` each have pure tests; their handlers had none, and for a COPY command the thing
 * that can be wrong is not the string but WHETHER IT REACHES THE CLIPBOARD and whether the refusal path writes nothing. The
 * clipboard is read back through the same `ClipboardManager` the app uses, the way `S7Test` does.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityClipboardOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

    /**
     * THE HANDLERS READ `doc.content`, NOT `ed.text` - a copy command takes the DOCUMENT's text, so a test that only sets
     * the editor leaves the document empty and every handler refuses. The first version of this class did exactly that and
     * got five refusals with an untouched clipboard.
     */
    private fun setText(a: MainActivity, text: String) {
        ed(a).setText(text)
        @Suppress("UNCHECKED_CAST") val docs = field(a, "docs") as List<Doc>
        val c = docs[0].content
        c.replace(0, c.length, text)
    }

    private fun call(a: MainActivity, name: String) {
        val m = a.javaClass.getDeclaredMethod(name)
        m.isAccessible = true
        m.invoke(a)
    }

    private fun clip(a: MainActivity): String? =
        (a.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip?.getItemAt(0)?.text?.toString()

    private fun clearClip(a: MainActivity) {
        (a.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(
            android.content.ClipData.newPlainText("test", ""))
    }

    @Test fun theTodoListReachesTheClipboard() {
        val a = activity()
        setText(a, "fun a() {}\n// TODO: fix this\n")
        call(a, "copyTodoList")
        val got = clip(a) ?: ""
        assertEquals("one marker, one line", 1, got.lines().count { it.contains("TODO") })
        assertEquals(true, got.contains(":2"))
    }

    @Test fun aFileWithNoMarkerWritesNothing() {
        val a = activity()
        clearClip(a)
        setText(a, "fun a() {}\n")
        call(a, "copyTodoList")
        assertEquals("the refusal leaves the clipboard alone", "", clip(a))
    }

    @Test fun theFileStatisticsReachTheClipboard() {
        val a = activity()
        setText(a, "a b\nc d\n")
        call(a, "copyFileStatistics")
        val got = clip(a) ?: ""
        assertEquals(true, got.contains("2 lines"))
        assertEquals(true, got.contains("4 words"))
    }

    @Test fun theTableAsCsvReachesTheClipboard() {
        val a = activity()
        setText(a, "| a | b |\n| --- | --- |\n| 1 | 2 |\n")
        call(a, "copyMarkdownTableAsCsv")
        assertEquals("a,b\n1,2", clip(a))
    }

    @Test fun theTableAsTsvReachesTheClipboard() {
        val a = activity()
        setText(a, "| a | b |\n| --- | --- |\n| 1 | 2 |\n")
        call(a, "copyMarkdownTableAsTsv")
        assertEquals("a\tb\n1\t2", clip(a))
    }
}
