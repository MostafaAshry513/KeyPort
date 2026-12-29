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
