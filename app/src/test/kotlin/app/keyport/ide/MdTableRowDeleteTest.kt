package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: DELETE THE TABLE ROW AT THE CARET - a line with no pipe is not a row, the separator row is refused because it is
 * what makes the block a table, and the range takes one newline and never a character of another row.
 */
class MdTableRowDeleteTest {
    @Test fun aDataRowCanGo() {
        assertNull(MdTableRowDelete.reason("| a | b |"))
        assertNull(MdTableRowDelete.reason("a | b"))
    }

    @Test fun aLineWithoutAPipeIsNotARow() {
        assertTrue(MdTableRowDelete.reason("just a paragraph")!!.contains("no pipe"))
        assertTrue(MdTableRowDelete.reason("")!!.contains("no pipe"))
    }

    @Test fun theSeparatorRowIsRefusedWithItsReason() {
        assertTrue(MdTableRowDelete.reason("| --- | --- |")!!.contains("separator"))
        assertTrue(MdTableRowDelete.reason("|:--|--:|")!!.contains("separator"))
    }

    @Test fun theRangeTakesOneNewline() {
        assertEquals(2 to 4, MdTableRowDelete.range("a\nb\nc", 1))
        assertEquals(0 to 2, MdTableRowDelete.range("a\nb\nc", 0))
    }

    @Test fun theLastRowTakesTheNewlineBeforeIt() {
        assertEquals(3 to 5, MdTableRowDelete.range("a\nb\nc", 2))
        assertEquals("the only line is the whole text", 0 to 4, MdTableRowDelete.range("only", 0))
    }

    @Test fun aLineThatIsNotThereHasNoRange() {
        assertNull(MdTableRowDelete.range("a\nb", 5))
        assertNull(MdTableRowDelete.range("a\nb", -1))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Delete the Table Row at the Caret\", \"\") { deleteTableRowAtCaret() }"))
        assertTrue(act.contains("\"edit.tableRowDelete\" to { deleteTableRowAtCaret() }"))
        val helper = Regex("private fun deleteTableRowAtCaret\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableRowDelete.reason("))
        assertTrue(helper.contains("MdTableRowDelete.range("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("the refusal is said out loud", helper.contains("Cannot delete"))
    }
}
