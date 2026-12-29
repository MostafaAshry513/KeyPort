package app.keyport.ide

import android.content.Intent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.annotation.Config

/**
 * THE APPLY HALF OF THREE INSERT HANDLERS, THROUGH THE ACTIVITY.
 *
 * `NameComment`, `StampText` and `DocPath` have pure tests; the handlers that use them had none, so nothing checked that the
 * text lands AT THE CARET, in one edit, with the document marked dirty. These commands insert rather than replace, which is
 * a different arithmetic from the ones the other activity-level classes cover.
 */
@RunWith(KpRobolectricRunner::class)
@Config(sdk = [34])
class MainActivityInsertOpsTest {
    private fun field(o: Any, n: String): Any? = o.javaClass.getDeclaredField(n).also { it.isAccessible = true }.get(o)

    private fun activity(): MainActivity =
        Robolectric.buildActivity(MainActivity::class.java, Intent()).setup().get()

    private fun ed(a: MainActivity): KpEditor = field(a, "ed1") as KpEditor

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

    /** For a handler that takes one boolean (the insert commands take "with time" / "full path"). */
    private fun callBool(a: MainActivity, name: String, value: Boolean) {
        val m = a.javaClass.getDeclaredMethod(name, Boolean::class.javaPrimitiveType)
        m.isAccessible = true
        m.invoke(a, value)
    }

    @Test fun theDateLandsAtTheCaret() {
        val a = activity()
        setText(a, "x")
        ed(a).setSelection(0, 1)
        callBool(a, "insertStamp", false)
        val text = ed(a).text.toString()
        assertTrue("the date is inserted after the caret: $text", text.startsWith("x20"))
        assertTrue("and it is an ISO date", Regex("x\\d{4}-\\d{2}-\\d{2}").matches(text))
    }

    @Test fun theDateAndTimeCarriesATime() {
        val a = activity()
        setText(a, "")
        ed(a).setSelection(0, 0)
        callBool(a, "insertStamp", true)
        assertTrue("a full stamp: ${ed(a).text}", Regex("\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}").containsMatchIn(ed(a).text.toString()))
    }

    @Test fun theFilePathLandsAtTheCaret() {
        val a = activity()
        setText(a, "x")
        ed(a).setSelection(0, 1)
        callBool(a, "insertFileInfo", true)
        val text = ed(a).text.toString()
        assertTrue("something was inserted after the caret: $text", text.length > 1)
        assertTrue("the caret is after what was inserted", ed(a).cursor.leftColumn >= 1)
    }

    @Test fun theNameCommentLandsInTheLanguagesOwnSyntax() {
        // THE SUCCESS PATH the refusal case could not reach: `Doc.scope` is computed from `Doc.name` through
        // `Syntax.scopeFor`, so naming the tab `notes.py` is enough to give it a Python scope - no provider, no file.
        val a = activity()
        @Suppress("UNCHECKED_CAST") val docs = field(a, "docs") as List<Doc>
        docs[0].name = "notes.py"
        docs[0].isWelcome = false
        setText(a, "x")
        ed(a).setSelection(0, 0)
        call(a, "insertNameComment")
        assertEquals("the comment gets its own line", "# notes.py\nx", ed(a).text.toString())
    }

    @Test fun theNameCommentOnAnEmptyLineAddsNoBlankLine() {
        val a = activity()
        @Suppress("UNCHECKED_CAST") val docs = field(a, "docs") as List<Doc>
        docs[0].name = "notes.py"
        docs[0].isWelcome = false
        setText(a, "")
        ed(a).setSelection(0, 0)
        call(a, "insertNameComment")
        assertEquals("# notes.py", ed(a).text.toString())
    }

    @Test fun theNameCommentRefusesAnUnnamedOrCommentlessTab() {
        val a = activity()
        setText(a, "x")
        ed(a).setSelection(0, 1)
        val before = ed(a).text.toString()
        call(a, "insertNameComment")
        assertEquals("an untitled, scope-less tab is refused and the text is untouched", before, ed(a).text.toString())
    }
}
