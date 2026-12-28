package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: STRIP HTML TAGS FROM THE SELECTION - a tag whose closing `>` sits inside a quoted attribute is still one tag,
 * script and style go with their content, a block boundary becomes a newline, and the named and numeric entities a page
 * uses are decoded.
 */
class HtmlTextTest {
    @Test fun theTagsGoAndTheWordsStay() {
        assertEquals("Some words", HtmlText.strip("<p>Some <b>words</b></p>").let { it!!.trim() })
        assertEquals("a b", HtmlText.strip("<b>a</b> <i>b</i>"))
        assertEquals("click", HtmlText.strip("<a href=\"https://x/y\">click</a>"))
    }

    @Test fun aQuotedAttributeIsNotTheEndOfTheTag() {
        assertEquals("title", HtmlText.strip("<span title=\"a>b\">title</span>"))
        assertEquals("t", HtmlText.strip("<span title='x>y'>t</span>"))
    }

    @Test fun aBlockBoundaryBecomesANewline() {
        assertEquals("a\nb", HtmlText.strip("a<br>b"))
        assertEquals("a\nb", HtmlText.strip("a<br/>b"))
        assertEquals("one\ntwo", HtmlText.strip("<p>one</p><p>two</p>").let { it!!.replace("\n\n", "\n").trim() })
        assertEquals("x\ny", HtmlText.strip("<div>x</div><div>y</div>").let { it!!.replace("\n\n", "\n").trim() })
    }

    @Test fun scriptAndStyleGoWithTheirContent() {
        assertEquals("before after", HtmlText.strip("before<script>var a = 1 < 2;</script> after").let { it!!.replace("  ", " ") })
        assertEquals("text", HtmlText.strip("<style>p { color: red }</style>text"))
    }

    @Test fun theEntitiesAPageUsesAreDecoded() {
        assertEquals("a & b", HtmlText.strip("a &amp; b"))
        assertEquals("<tag>", HtmlText.strip("&lt;tag&gt;"))
        assertEquals("\"q\" 'a'", HtmlText.strip("&quot;q&quot; &apos;a&apos;"))
        assertEquals("a b", HtmlText.strip("a&nbsp;b"))
        assertEquals("caf\u00e9", HtmlText.strip("caf&#233;"))
        assertEquals("caf\u00e9", HtmlText.strip("caf&#xE9;"))
        assertEquals("a & &notanentity;", HtmlText.strip("a &amp; &notanentity;"))
    }

    @Test fun aStrayAngleBracketIsNotATag() {
        assertNull("an unclosed angle bracket is not a tag", HtmlText.strip("a < b"))
        assertEquals("1 < 2 and bold", HtmlText.strip("1 < 2 and <b>bold</b>"))
    }

    @Test fun nothingToStripIsRefused() {
        assertNull(HtmlText.strip(""))
        assertNull("plain text is already plain", HtmlText.strip("just words, no markup"))
        assertNull(HtmlText.strip("a & b"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Strip HTML Tags from the Selection\", \"\") { stripHtmlFromSelection() }"))
        assertTrue(act.contains("\"edit.stripHtml\" to { stripHtmlFromSelection() }"))
        val helper = Regex("private fun stripHtmlFromSelection\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("HtmlText.strip("))
        assertTrue("the selection is the scope when there is one", helper.contains("c.isSelected"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to strip is said out loud", helper.contains("No HTML tags"))
    }
}
