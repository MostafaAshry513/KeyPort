package app.keyport.ide

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF THREE MARKDOWN HANDLERS, THROUGH THE ACTIVITY.
 *
 * `ListStrip`, `MdListFromText` and `MdTable` each have pure tests and a `MainActivity` handler with none: nothing checked
 * that the handler replaces the range it means to, that a handler which REQUIRES a selection refuses without one, or that a
 * refusal leaves the document untouched.
 *
 * The harness is the one `d0f7f8fa` built: the editor through `ed1`, the handler by name.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityMarkdownOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

    /** Both the editor and the document: a handler may read either, and a test should not depend on which. */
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

    @Test fun theListMarkersComeOffTheWholeDocument() {
        val a = activity()
        setText(a, "- one\n- two\n")
        call(a, "stripListMarkers")
        assertEquals("one\ntwo\n", ed(a).text.toString())
    }

    @Test fun aDocumentWithNoMarkerIsLeftAlone() {
        val a = activity()
        setText(a, "plain text\n")
        call(a, "stripListMarkers")
        assertEquals("plain text\n", ed(a).text.toString())
    }

    @Test fun theSelectionBecomesAList() {
        val a = activity()
        val e = ed(a)
        setText(a, "a, b, c\n")
        e.setSelectionRegion(0, 0, 0, 7)
        call(a, "markdownListFromSelection")
        assertEquals("- a\n- b\n- c\n", e.text.toString())
    }

    @Test fun aHandlerThatNeedsASelectionRefusesWithoutOne() {
        val a = activity()
        val e = ed(a)
        setText(a, "a, b, c\n")
        e.setSelectionRegion(0, 0, 0, 0)
        call(a, "markdownListFromSelection")
        assertEquals("the document is untouched by a refusal", "a, b, c\n", e.text.toString())
    }

    @Test fun theSelectionBecomesATable() {
        val a = activity()
        val e = ed(a)
        setText(a, "a,b\n1,2\n")
        e.setSelectionRegion(0, 0, 1, 3)
        call(a, "markdownTableFromSelection")
        assertEquals("| a | b |\n| --- | --- |\n| 1 | 2 |\n", e.text.toString())
    }
}
