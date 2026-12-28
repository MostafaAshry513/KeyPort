package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: TOGGLE BLOCKQUOTE - `> ` in front of every selected line, or off again when the whole block already
 * carries it; fenced code and blank lines are refused and the rest of each line is kept.
 */
class MdQuoteTest {
    private fun apply(content: String, first: Int, last: Int): String {
        val edits = MdQuote.plan(content, first, last)
        if (edits.isEmpty()) return content
        val sb = StringBuilder(content)
        for (e in edits.asReversed()) sb.replace(e.start, e.end, e.text)
        return sb.toString()
    }

    @Test fun aBlockIsQuotedAndUnquoted() {
        assertEquals("> a\n> b", apply("a\nb", 0, 1))
        assertEquals("a\nb", apply("> a\n> b", 0, 1))
        assertEquals("the indentation stays", "  > a", apply("  a", 0, 0))
    }

    @Test fun aHalfQuotedBlockGoesOneWayOnly() {
        val edits = MdQuote.plan("> a\nb", 0, 1)
        assertEquals("only the unquoted line is touched", 1, edits.size)
        assertEquals(4, edits[0].start)
        assertEquals(4, edits[0].end)
        assertEquals("> ", edits[0].text)
        assertTrue(edits[0].quoted)
    }

    @Test fun aFencedBlockAndABlankLineAreRefused() {
        val doc = "```\n> not a quote\n```\n\n"
        assertEquals("inside the fence nothing changes", doc, apply(doc, 1, 1))
        assertTrue(MdQuote.plan(doc, 3, 3).isEmpty())
        assertTrue(MdQuote.plan(doc, 0, 3).isEmpty())
    }

    @Test fun theMarkerWithoutASpaceIsStillAQuote() {
        assertEquals("a", apply(">a", 0, 0))
        assertEquals(1, MdQuote.plan(">a", 0, 0).size)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Toggle Blockquote\", \"\") { toggleMarkdownQuote() }"))
        assertTrue(act.contains("\"markdown.quote\" to { toggleMarkdownQuote() }"))
        val helper = Regex("private fun toggleMarkdownQuote\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdQuote.plan(ed.text.toString(), minOf(c.leftLine, c.rightLine), maxOf(c.leftLine, c.rightLine))"))
        assertTrue(helper.contains("for (e in edits.asReversed()) t.replace(e.start, e.end, e.text)"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue(helper.contains("\"No line here can be quoted\""))
    }
}
