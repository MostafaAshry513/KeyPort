package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: COPY PLAIN TEXT - the note without its markers: headings, quotes, list markers, fences, emphasis, code
 * spans and links are stripped, the words and the line structure stay, and identifiers like `snake_case_name` are not
 * mistaken for emphasis.
 */
class MdPlainTextTest {
    @Test fun headingsQuotesAndListMarkersGo() {
        assertEquals("Title\nSub\ntext", MdPlainText.strip("# Title\n## Sub\n- text"))
        assertEquals("quoted\nmore", MdPlainText.strip("> quoted\n> > more"))
        assertEquals("one\ntwo\nthree", MdPlainText.strip("- one\n1. two\n* three"))
        assertEquals("task done", MdPlainText.strip("- [x] task done"))
    }

    @Test fun setextUnderlinesAndFenceDelimitersGoAndTheCodeStays() {
        assertEquals("Title\ntext", MdPlainText.strip("Title\n=====\ntext"))
        assertEquals("code here\nx = 1", MdPlainText.strip("```python\ncode here\nx = 1\n```"))
    }

    @Test fun emphasisStrikethroughAndCodeSpansAreStripped() {
        assertEquals("bold and italic", MdPlainText.strip("**bold** and _italic_"))
        assertEquals("gone", MdPlainText.strip("~~gone~~"))
        assertEquals("x = 1", MdPlainText.strip("`x = 1`"))
        assertEquals("a bold word", MdPlainText.strip("a **bold** word"))
    }

    @Test fun linksAndImagesKeepTheirText() {
        assertEquals("see the docs", MdPlainText.strip("see [the docs](https://example.com/x)"))
        assertEquals("a diagram", MdPlainText.strip("![a diagram](img.png)"))
    }

    @Test fun identifiersAreNotEmphasis() {
        assertEquals("snake_case_name", MdPlainText.strip("snake_case_name"))
        assertEquals("a_b_c and d_e", MdPlainText.strip("a_b_c and d_e"))
        assertEquals("2 * 3 * 4", MdPlainText.strip("2 * 3 * 4"))
    }

    @Test fun theLineStructureAndBlankLinesStay() {
        assertEquals("one\n\ntwo", MdPlainText.strip("# one\n\n- two"))
        assertEquals("", MdPlainText.strip(""))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Copy Plain Text\", \"\") { copyMarkdownPlain() }"))
        assertTrue(act.contains("\"markdown.copyPlain\" to { copyMarkdownPlain() }"))
        val helper = Regex("private fun copyMarkdownPlain\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (doc.scope != \"text.html.markdown\")"))
        assertTrue(helper.contains("if (c != null && c.isSelected) doc.content.substring(c.left, c.right) else doc.content.toString()"))
        assertTrue(helper.contains("MdPlainText.strip(source)"))
        assertTrue(helper.contains("setClipboard(plain)"))
    }
}
