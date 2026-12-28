package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * GO: NEXT / PREVIOUS PARAGRAPH - the caret moves to the first line of the next or previous paragraph, no wrapping at
 * either end.
 */
class ParagraphNavTest {
    private val doc = "one\ntwo\n\nthree\n\nfour"

    @Test fun theNextParagraphStartsOnItsFirstLine() {
        assertEquals(3, ParagraphNav.step(doc, 0, true))
        assertEquals("from inside a paragraph it still goes to the next one", 3, ParagraphNav.step(doc, 1, true))
        assertEquals(5, ParagraphNav.step(doc, 3, true))
    }

    @Test fun thePreviousParagraphStartsOnItsFirstLine() {
        assertEquals(3, ParagraphNav.step(doc, 5, false))
        assertEquals(0, ParagraphNav.step(doc, 3, false))
        assertEquals("from inside a paragraph it goes to its own first line", 0, ParagraphNav.step(doc, 1, false))
    }

    @Test fun theEndsDoNotWrap() {
        assertNull(ParagraphNav.step(doc, 5, true))
        assertNull(ParagraphNav.step(doc, 0, false))
        assertNull(ParagraphNav.step(doc, 99, true))
    }

    @Test fun aDocumentOfBlankLinesHasNoParagraph() {
        assertNull(ParagraphNav.step("\n\n\n", 0, true))
        assertNull(ParagraphNav.step("\n\n\n", 2, false))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Go: Next Paragraph\", \"\") { stepParagraph(true) }"))
        assertTrue(act.contains("Cmd(\"Go: Previous Paragraph\", \"\") { stepParagraph(false) }"))
        assertTrue(act.contains("\"go.nextParagraph\" to { stepParagraph(true) }"))
        assertTrue(act.contains("\"go.prevParagraph\" to { stepParagraph(false) }"))
        val helper = Regex("private fun stepParagraph\\(forward: Boolean\\) \\{([\\s\\S]{0,1000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ParagraphNav.step(ed.text.toString(), ed.cursor.leftLine, forward)"))
        assertTrue(helper.contains("ed.setSelectionRegion(target, 0, target, 0)"))
        assertTrue(helper.contains("\"No paragraph below this one\""))
        assertTrue(helper.contains("\"No paragraph above this one\""))
    }
}
