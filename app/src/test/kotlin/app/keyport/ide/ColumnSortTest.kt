package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SORT THE SELECTED LINES BY A COLUMN - one-based columns, a short row given an empty key rather than dropped, the
 * delimiter decided once, blank lines kept at the end, and nothing to sort refused.
 */
class ColumnSortTest {
    @Test fun theBlockSortsByTheColumnAskedFor() {
        val rows = listOf("b, 2", "a, 3", "c, 1")
        assertEquals(listOf("a, 3", "b, 2", "c, 1"), ColumnSort.sort(rows, 1, ','))
        assertEquals(listOf("c, 1", "b, 2", "a, 3"), ColumnSort.sort(rows, 2, ','))
    }

    @Test fun aColumnOfNumbersSortsAsNumbers() {
        val rows = listOf("10, a", "2, b", "1, c")
        assertEquals(listOf("1, c", "2, b", "10, a"), ColumnSort.sort(rows, 1, ','))
        assertEquals("a negative and a decimal are numbers too", listOf("-1, x", "2.5, y", "10, z"),
            ColumnSort.sort(listOf("10, z", "2.5, y", "-1, x"), 1, ','))
    }

    @Test fun oneNonNumberMakesTheWholeColumnText() {
        // ALL OR NOTHING, so the order is predictable from the data rather than from which rows happened to parse: as
        // text, "10" sorts before "2".
        val rows = listOf("x, c", "2, b", "10, a")
        assertEquals(listOf("10, a", "2, b", "x, c"), ColumnSort.sort(rows, 1, ','))
    }

    @Test fun aTabbedBlockSortsByItsColumn() {
        val rows = listOf("b\t2", "a\t3")
        assertEquals(listOf("a\t3", "b\t2"), ColumnSort.sort(rows, 1, '\t'))
    }

    @Test fun aShortRowIsKeptWithAnEmptyKey() {
        val rows = listOf("b, 2", "a", "c, 1")
        assertEquals("the short row sorts first and is not dropped", listOf("a", "c, 1", "b, 2"), ColumnSort.sort(rows, 2, ','))
    }

    @Test fun aQuotedCellKeepsItsDelimiter() {
        val rows = listOf("\"b,1\", x", "\"a,2\", y")
        assertEquals(listOf("\"a,2\", y", "\"b,1\", x"), ColumnSort.sort(rows, 1, ','))
    }

    @Test fun blankLinesAreKeptAtTheEnd() {
        assertEquals(listOf("a, 1", "b, 2", ""), ColumnSort.sort(listOf("", "b, 2", "a, 1"), 1, ','))
    }

    @Test fun theDelimiterIsDecidedOnce() {
        assertEquals('\t', ColumnSort.delimiterOf(listOf("a\tb", "c,d")))
        assertEquals(',', ColumnSort.delimiterOf(listOf("a,b", "c,d")))
    }

    @Test fun nothingToSortIsRefused() {
        assertNull(ColumnSort.sort(listOf("one line"), 1, ','))
        assertNull(ColumnSort.sort(listOf("a, 1", "b, 2"), 0, ','))
        assertNull("already in order", ColumnSort.sort(listOf("a, 1", "b, 2"), 1, ','))
        assertNull(ColumnSort.sort(emptyList(), 1, ','))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Sort the Selected Lines by a Column...\", id = \"edit.sortByColumn\", \"\") { sortLinesByColumn() }"))
        assertTrue(act.contains("\"edit.sortByColumn\" to { sortLinesByColumn() }"))
        val helper = Regex("private fun sortLinesByColumn\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ColumnSort.sort("))
        assertTrue("the column is asked for", helper.contains("promptInput("))
        assertTrue("a bad column is refused", helper.contains("whole number"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}
