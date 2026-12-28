package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT A TABLE ROW BELOW - the new row is the row above with the text taken out: the same number of cells, the
 * same outer pipes, and each cell as wide as the cell above it so the columns stay aligned.
 */
class MdTableRowTest {
    @Test fun theNewRowHasTheSameColumnsAndWidths() {
        assertEquals("|   |   |", MdTableRow.blankRow("| a | b |"))
        assertEquals("|     |   |", MdTableRow.blankRow("| abc | d |"))
        assertEquals("|  |  |", MdTableRow.blankRow("|  |  |"))
    }

    @Test fun theOuterPipesAreKeptOnlyWhenTheyWereThere() {
        assertEquals("  |  ", MdTableRow.blankRow("a | b"))
        assertEquals("|   |  ", MdTableRow.blankRow("| a | b"))
        assertEquals("  |   |", MdTableRow.blankRow("a | b |"))
    }

    @Test fun anEscapedPipeDoesNotDivideCells() {
        assertEquals("|     |   |", MdTableRow.blankRow("| a\\|b | c |"))
        assertEquals(listOf(" a|b ", " c "), MdTableRow.cells("| a\\|b | c |"))
    }

    @Test fun theCellsAreWhatTheLineCarries() {
        assertEquals(listOf(" a ", " b ", " c "), MdTableRow.cells("| a | b | c |"))
        assertEquals(listOf("a ", " b"), MdTableRow.cells("a | b"))
        assertEquals(listOf(" a "), MdTableRow.cells("| a |"))
    }

    @Test fun theSeparatorRowIsStillARow() {
        assertEquals("|     |     |", MdTableRow.blankRow("| --- | --- |"))
        assertEquals("|   |   |", MdTableRow.blankRow("|:--|--:|"))
    }

    @Test fun aLineThatIsNotARowIsRefused() {
        assertNull(MdTableRow.blankRow(""))
        assertNull(MdTableRow.blankRow("just a paragraph"))
        assertNull(MdTableRow.blankRow("   "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert a Table Row Below\", \"\") { insertTableRowBelow() }"))
        assertTrue(act.contains("\"edit.tableRowBelow\" to { insertTableRowBelow() }"))
        val helper = Regex("private fun insertTableRowBelow\\(\\) \\{([\\s\\S]{0,1800}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableRow.blankRow("))
        assertTrue("the caret's line is the row", helper.contains("c.leftLine"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("a line that is not a row is said out loud", helper.contains("not a table row"))
    }
}
