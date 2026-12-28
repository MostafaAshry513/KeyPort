package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: DUPLICATE / DELETE THE PARAGRAPH - the paragraph at the caret copied after itself with one blank line (the copy
 * selected), or removed together with the separator that followed it so the note closes up.
 */
class ParagraphOpsTest {
    private fun apply(content: String, e: ParagraphOps.Edit): String =
        content.substring(0, e.start) + e.text + content.substring(e.end)

    @Test fun aParagraphIsDuplicatedBelowItselfWithOneBlankLine() {
        val doc = "one\ntwo\n\nthree"
        val e = ParagraphOps.duplicate(doc, 0)!!
        assertEquals("one\ntwo\n\none\ntwo\n\nthree", apply(doc, e))
        assertEquals("the copy is selected", 9, e.selStart)
        assertEquals(16, e.selEnd)
    }

    @Test fun aDeleteTakesTheSeparatorWithIt() {
        val doc = "one\n\nthree"
        val e = ParagraphOps.delete(doc, 0)!!
        assertEquals("three", apply(doc, e))
    }

    @Test fun aDeleteAtTheEndTakesTheSeparatorAboveItToo() {
        val doc = "one\n\nthree"
        val e = ParagraphOps.delete(doc, 5)!!
        assertEquals("the hole closes up", "one", apply(doc, e))
    }

    @Test fun aDeleteOfTheOnlyParagraphEmptiesTheDocument() {
        val e = ParagraphOps.delete("only", 0)!!
        assertEquals("", apply("only", e))
    }

    @Test fun aCaretOnABlankLineIsRefused() {
        assertNull(ParagraphOps.duplicate("a\n\nb", 2))
        assertNull(ParagraphOps.delete("a\n\nb", 2))
        assertNull(ParagraphOps.duplicate("", 0))
    }

    @Test fun aParagraphSwapsWithTheOneAboveOrBelow() {
        val doc = "one\n\ntwo\n\nthree"
        val up = ParagraphOps.moveUp(doc, 5)!!
        assertEquals("two\n\none\n\nthree", apply(doc, up))
        assertEquals("the moved paragraph is selected where it landed", 0, up.selStart)
        assertEquals(3, up.selEnd)
        val down = ParagraphOps.moveDown(doc, 0)!!
        assertEquals("two\n\none\n\nthree", apply(doc, down))
        assertEquals("two\n\n".length, down.selStart)
    }

    @Test fun theFirstAndLastParagraphHaveNoNeighbour() {
        assertNull(ParagraphOps.moveUp("one\n\ntwo", 0))
        assertNull(ParagraphOps.moveDown("one\n\ntwo", 5))
        assertNull(ParagraphOps.moveUp("only", 0))
    }

    @Test fun thePaletteRowsAndBindableIdsExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Duplicate the Paragraph\", \"\") { duplicateParagraph() }"))
        assertTrue(act.contains("Cmd(\"Edit: Delete the Paragraph\", \"\") { deleteParagraph() }"))
        assertTrue(act.contains("\"edit.duplicateParagraph\" to { duplicateParagraph() }"))
        assertTrue(act.contains("\"edit.deleteParagraph\" to { deleteParagraph() }"))
        assertTrue(act.contains("Cmd(\"Edit: Move the Paragraph Up\", \"\") { moveParagraph(true) }"))
        assertTrue(act.contains("Cmd(\"Edit: Move the Paragraph Down\", \"\") { moveParagraph(false) }"))
        assertTrue(act.contains("\"edit.moveParagraphUp\" to { moveParagraph(true) }"))
        assertTrue(act.contains("\"edit.moveParagraphDown\" to { moveParagraph(false) }"))
        for (name in listOf("duplicateParagraph", "deleteParagraph")) {
            val helper = Regex("private fun $name\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
            assertTrue(helper.contains("ParagraphOps."))
            assertTrue(helper.contains("applyParagraphEdit(ed, e)"))
            assertTrue(helper.contains("doc.dirty = true"))
            assertTrue(helper.contains("\"The caret is not in a paragraph\""))
        }
    }
}
