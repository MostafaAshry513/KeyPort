package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SELECT THE PARAGRAPH AT THE CARET - the run of non-blank lines the caret sits in, bounded by blank lines or the
 * document's ends, without the newline after it; a caret on a blank line is refused.
 */
class ParagraphTest {
    @Test fun theParagraphIsTheRunOfNonBlankLinesAroundTheCaret() {
        val text = "one\ntwo\n\nthree"
        assertEquals(0 to 7, Paragraph.range(text, 0))
        assertEquals("anywhere inside it answers the same paragraph", 0 to 7, Paragraph.range(text, 3))
        assertEquals(9 to 14, Paragraph.range(text, 12))
    }

    @Test fun theDocumentEndsBoundTheParagraphToo() {
        assertEquals(0 to 3, Paragraph.range("one", 1))
        assertEquals(0 to 7, Paragraph.range("one\ntwo", 5))
    }

    @Test fun aBlankLineSeparatorIsNotPartOfTheRange() {
        val text = "a\n\nb"
        assertEquals(0 to 1, Paragraph.range(text, 0))
        assertEquals(3 to 4, Paragraph.range(text, 3))
    }

    @Test fun aCaretOnABlankLineIsRefused() {
        assertNull(Paragraph.range("a\n\nb", 2))
        assertNull(Paragraph.range("a\n   \nb", 4))
        assertNull(Paragraph.range("", 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select the Paragraph at the Caret\", \"\") { selectParagraph() }"))
        assertTrue(act.contains("\"edit.selectParagraph\" to { selectParagraph() }"))
        val helper = Regex("private fun selectParagraph\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("Paragraph.range(text, ed.cursor.left)"))
        assertTrue(helper.contains("if (r == null) { say(\"edit.selectParagraph\", \"The caret is not in a paragraph\"); return }"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
    }
}
