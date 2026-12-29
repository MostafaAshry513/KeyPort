package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * THE COLUMN COMMAND'S SIDE - `Insert a Table Column to the Right` must put the new column to the RIGHT of the cell the
 * caret is in, and `MdTableColumn.insert` pushes what was at the index it is given to the right, so the handler has to
 * pass one past the caret's cell.
 */
class TableColumnSideTest {
    @Test fun theHandlerAsksForOnePastTheCaretsCell() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun insertTableColumnRight\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the handler must pass the caret's index plus one", helper.contains("MdTableColumn.insert(tableBlock, (index + 1).coerceAtLeast(0))"))
        assertTrue("and not the bare index", !helper.contains("MdTableColumn.insert(tableBlock, index.coerceAtLeast(0))"))
    }

    @Test fun theShapeTheCommandProducesIsTheCellToTheRight() {
        // The pure function is unchanged and already tested; this pins the ARITHMETIC the handler relies on: inserting at
        // index 2 of a three-cell row puts the new cell after the second one.
        val block = listOf("| a | b | c |")
        val out = MdTableColumn.insert(block, 2)!!
        assertTrue("the new cell sits between b and c: $out", out[0].startsWith("| a | b |") && out[0].endsWith("| c |"))
        assertTrue("and the row still has four cells", MdTableRow.cells(out[0]).size == 4)
    }
}
