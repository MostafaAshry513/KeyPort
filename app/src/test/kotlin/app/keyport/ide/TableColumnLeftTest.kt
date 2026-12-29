package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT A TABLE COLUMN TO THE LEFT - the mirror of the "to the Right" command: the new column goes BEFORE the cell
 * the caret is in, which is what `MdTableColumn.insert` does with the caret's own index.
 */
class TableColumnLeftTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert a Table Column to the Left\", id = \"edit.tableColumnLeft\", \"\") { insertTableColumnLeft() }"))
        assertTrue(act.contains("\"edit.tableColumnLeft\" to { insertTableColumnLeft() }"))
        val helper = Regex("private fun insertTableColumnLeft\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the row is built by the same function", helper.contains("MdTableColumn.insert("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("a line that is not a row is said out loud", helper.contains("not a table row"))
    }

    @Test fun theTwoSidesAreOneApart() {
        // The pair is the point: `insert` puts the new cell AT the index it is given, so "left of the caret's cell" is the
        // caret's own index and "right of it" is one past. If the two handlers ever pass the same index, one of them is
        // lying about its name.
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val left = Regex("private fun insertTableColumnLeft\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        val right = Regex("private fun insertTableColumnRight\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("left passes the caret's index", left.contains("MdTableColumn.insert(tableBlock, index.coerceAtLeast(0))"))
        assertTrue("right passes one past it", right.contains("MdTableColumn.insert(tableBlock, (index + 1).coerceAtLeast(0))"))
    }

    @Test fun thePureArithmeticIsWhatTheNamesSay() {
        val block = listOf("| a | b |")
        val leftOfB = MdTableColumn.insert(block, 1)!!
        val rightOfB = MdTableColumn.insert(block, 2)!!
        assertTrue("at index 1 the new cell is between a and b: $leftOfB", leftOfB[0].startsWith("| a |") && leftOfB[0].endsWith("| b |"))
        assertTrue("at index 2 it is after b: $rightOfB", rightOfB[0].startsWith("| a | b |"))
    }
}
