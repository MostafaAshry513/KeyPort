package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: FILTER THE SELECTED LINES BY A COLUMN - the named column decides, the match is a case-insensitive contains, blank
 * lines are dropped, and nothing kept or everything kept is refused.
 */
class ColumnFilterTest {
    private val rows = listOf("1, apple", "apple, 2", "3, pear")

    @Test fun onlyTheNamedColumnDecides() {
        assertEquals(listOf("1, apple"), ColumnFilter.keep(rows, 2, "apple", ','))
        assertEquals(listOf("apple, 2"), ColumnFilter.keep(rows, 1, "apple", ','))
    }

    @Test fun theMatchIsACaseInsensitiveContains() {
        assertEquals(listOf("1, Apple pie"), ColumnFilter.keep(listOf("1, Apple pie", "2, pear"), 2, "apple", ','))
        assertEquals(listOf("1, pineapple"), ColumnFilter.keep(listOf("1, pineapple", "2, pear"), 2, "apple", ','))
    }

    @Test fun blankLinesAreDropped() {
        assertEquals(listOf("1, apple"), ColumnFilter.keep(listOf("1, apple", "", "3, pear"), 2, "apple", ','))
    }

    @Test fun aQuotedCellKeepsItsDelimiter() {
        assertEquals(listOf("1, \"apple, red\""), ColumnFilter.keep(listOf("1, \"apple, red\"", "2, pear"), 2, "apple", ','))
    }

    @Test fun nothingKeptOrEverythingKeptIsRefused() {
        assertNull("nothing matched", ColumnFilter.keep(rows, 2, "zzz", ','))
        assertNull("everything matched", ColumnFilter.keep(rows, 1, "", ','))
        assertNull(ColumnFilter.keep(rows, 0, "apple", ','))
        assertNull(ColumnFilter.keep(listOf("one row"), 1, "one", ','))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Filter the Selected Lines by a Column...\", id = \"edit.filterByColumn\", \"\") { filterLinesByColumn() }"))
        assertTrue(act.contains("\"edit.filterByColumn\" to { filterLinesByColumn() }"))
        val helper = Regex("private fun filterLinesByColumn\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("ColumnFilter.keep("))
        assertTrue("the column and the value are asked for", helper.contains("promptInput("))
        assertTrue("the delimiter is the block's", helper.contains("ColumnSort.delimiterOf("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
    }
}
