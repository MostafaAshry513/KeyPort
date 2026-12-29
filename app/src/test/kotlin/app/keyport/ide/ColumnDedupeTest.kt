package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: REMOVE DUPLICATE ROWS BY A COLUMN - the first row wins, the key is case-insensitive, a row with no cell at that
 * column gets an empty key, blank lines are kept at the end, and nothing dropped is refused.
 */
class ColumnDedupeTest {
    @Test fun theFirstRowWithAKeyWins() {
        val rows = listOf("1, apple", "1, pear", "2, plum")
        assertEquals(listOf("1, apple", "2, plum"), ColumnDedupe.keep(rows, 1, ','))
    }

    @Test fun theKeyIsCaseInsensitive() {
        assertEquals(listOf("ABC, x", "def, y"), ColumnDedupe.keep(listOf("ABC, x", "abc, z", "def, y"), 1, ','))
    }

    @Test fun aRowWithoutThatColumnGetsAnEmptyKey() {
        assertEquals("the second keyless row is a duplicate of the first", listOf("a", "b, 1"),
            ColumnDedupe.keep(listOf("a", "b, 1", "c"), 2, ','))
    }

    @Test fun blankLinesAreKeptAtTheEnd() {
        assertEquals(listOf("1, a", "2, b", ""), ColumnDedupe.keep(listOf("", "1, a", "1, z", "2, b"), 1, ','))
    }

    @Test fun aQuotedCellKeepsItsDelimiter() {
        assertEquals(listOf("1, \"a,b\"", "2, c"), ColumnDedupe.keep(listOf("1, \"a,b\"", "1, x", "2, c"), 1, ','))
    }

    @Test fun nothingDroppedIsRefused() {
        assertNull(ColumnDedupe.keep(listOf("1, a", "2, b"), 1, ','))
        assertNull(ColumnDedupe.keep(listOf("one row"), 1, ','))
        assertNull(ColumnDedupe.keep(listOf("1, a"), 0, ','))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Remove Duplicate Rows by a Column...\", id = \"edit.dedupeByColumn\", \"\") { dedupeRowsByColumn() }"))
        assertTrue(act.contains("\"edit.dedupeByColumn\" to { dedupeRowsByColumn() }"))
        val helper = Regex("private fun dedupeRowsByColumn\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ColumnDedupe.keep("))
        assertTrue("the column is asked for", helper.contains("promptInput("))
        assertTrue("the delimiter is the block's", helper.contains("ColumnSort.delimiterOf("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}
