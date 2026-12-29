package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: ADD A ROW NUMBER COLUMN - the number is a cell separated by the block's delimiter, blank lines do not consume a
 * number, the start value is honoured, and no rows is refused.
 */
class RowNumbersTest {
    @Test fun everyRowGetsANumberCell() {
        assertEquals(listOf("1, a, 1", "2, b, 2"), RowNumbers.prefix(listOf("a, 1", "b, 2"), 1, ','))
        assertEquals(listOf("1\ta\t1"), RowNumbers.prefix(listOf("a\t1"), 1, '\t'))
    }

    @Test fun theStartValueIsHonoured() {
        assertEquals(listOf("10, a", "11, b"), RowNumbers.prefix(listOf("a", "b"), 10, ','))
    }

    @Test fun aBlankLineDoesNotConsumeANumber() {
        assertEquals(listOf("1, a", "", "2, b"), RowNumbers.prefix(listOf("a", "", "b"), 1, ','))
    }

    @Test fun noRowsIsRefused() {
        assertNull(RowNumbers.prefix(emptyList(), 1, ','))
        assertNull(RowNumbers.prefix(listOf("", "   "), 1, ','))
    }

    @Test fun theRowStillHasItsOwnFields() {
        // The index is a CELL, not a marker: the row's fields are still there, one column further along.
        val out = RowNumbers.prefix(listOf("a, b, c"), 1, ',')!!
        assertEquals(listOf("1", "a", "b", "c"), CsvRow.split(out[0], ',').map { it.trim() })
    }

    @Test fun renumberReplacesALeadingNumberCell() {
        assertEquals(listOf("1, a", "2, b"), RowNumbers.renumber(listOf("9, a", "8, b"), 1, ','))
        assertEquals("a row with no index gets one", listOf("1, a", "2, b"), RowNumbers.renumber(listOf("a", "b"), 1, ','))
        assertEquals("mixed rows come out uniformly numbered", listOf("1, a", "2, b"),
            RowNumbers.renumber(listOf("7, a", "b"), 1, ','))
        assertEquals(listOf("1\ta"), RowNumbers.renumber(listOf("9\ta"), 1, '\t'))
    }

    @Test fun renumberRefusesAnEmptyBlock() {
        assertNull(RowNumbers.renumber(emptyList(), 1, ','))
        assertNull(RowNumbers.renumber(listOf("", "  "), 1, ','))
    }

    @Test fun theRenumberRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Renumber the Rows...\", id = \"edit.renumberRows\", \"\") { renumberRows() }"))
        assertTrue(act.contains("\"edit.renumberRows\" to { renumberRows() }"))
        val helper = Regex("private fun renumberRows\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("RowNumbers.renumber("))
        assertTrue("the start is asked for", helper.contains("promptInput("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Add a Row Number Column\", id = \"edit.rowNumberColumn\", \"\") { addRowNumberColumn() }"))
        assertTrue(act.contains("\"edit.rowNumberColumn\" to { addRowNumberColumn() }"))
        val helper = Regex("private fun addRowNumberColumn\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("RowNumbers.prefix("))
        assertTrue("the delimiter is the block's", helper.contains("ColumnSort.delimiterOf("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}
