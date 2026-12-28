package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: DELETE THE TABLE COLUMN AT THE CARET - the cell goes from every row that has one, a short row is left alone, the
 * last column is refused because a table with no columns is not a table, and the outer pipes stay as they were.
 */
class MdTableColumnDeleteTest {
    @Test fun theCellGoesFromEveryRow() {
        val block = listOf("| a | b | c |", "| --- | --- | --- |", "| 1 | 2 | 3 |")
        assertEquals(listOf("| a | c |", "| --- | --- |", "| 1 | 3 |"), MdTableColumnDelete.remove(block, 1))
    }

    @Test fun aShortRowIsLeftAlone() {
        val block = listOf("| a | b |", "| 1 |")
        assertEquals(listOf("| a |", "| 1 |"), MdTableColumnDelete.remove(block, 1))
    }

    @Test fun theOuterPipesStayAsTheyWere() {
        assertEquals(listOf("a | c"), MdTableColumnDelete.remove(listOf("a | b | c"), 1))
        assertEquals(listOf("| a | c"), MdTableColumnDelete.remove(listOf("| a | b | c"), 1))
    }

    @Test fun theLastColumnIsRefusedWithItsReason() {
        assertTrue(MdTableColumnDelete.reason(listOf("| a |"))!!.contains("last column"))
        assertTrue(MdTableColumnDelete.reason(listOf("| a |", "| --- |"))!!.contains("last column"))
        assertNull(MdTableColumnDelete.reason(listOf("| a | b |")))
    }

    @Test fun somethingThatIsNotATableIsRefused() {
        assertTrue(MdTableColumnDelete.reason(listOf("text", ""))!!.contains("no line here has a pipe"))
        assertTrue(MdTableColumnDelete.reason(emptyList())!!.contains("no line here has a pipe"))
    }

    @Test fun nothingRemovedIsRefused() {
        assertNull(MdTableColumnDelete.remove(listOf("text"), 0))
        assertNull("an index past every row", MdTableColumnDelete.remove(listOf("| a | b |"), 5))
        assertNull("a one-cell row has nothing to lose", MdTableColumnDelete.remove(listOf("| a |"), 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Delete the Table Column at the Caret\", \"\") { deleteTableColumnAtCaret() }"))
        assertTrue(act.contains("\"edit.tableColumnDelete\" to { deleteTableColumnAtCaret() }"))
        val helper = Regex("private fun deleteTableColumnAtCaret\\(\\) \\{([\\s\\S]{0,2200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableColumnDelete.reason("))
        assertTrue(helper.contains("MdTableColumnDelete.remove("))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("the refusal is said out loud", helper.contains("Cannot delete"))
    }
}
