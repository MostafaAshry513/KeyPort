package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT A TABLE COLUMN TO THE RIGHT - every row of the block gains a cell in the same place, the separator row
 * gains dashes rather than spaces, and the new cell is as wide as the widest cell already in that column.
 */
class MdTableColumnTest {
    @Test fun everyRowGainsACellInTheSamePlace() {
        val block = listOf("| a | b |", "| --- | --- |", "| 1 | 2 |")
        assertEquals(listOf("| a |     | b |", "| --- | --- | --- |", "| 1 |     | 2 |"), MdTableColumn.insert(block, 1))
    }

    @Test fun theSeparatorRowGainsDashesNotSpaces() {
        val out = MdTableColumn.insert(listOf("| a | b |", "| --- | --- |"), 1)!!
        assertTrue("the separator row must stay a separator", out[1].contains("---"))
        assertEquals("| --- | --- | --- |", out[1])
    }

    @Test fun theWidthIsTheWidestCellInThatColumn() {
        val block = listOf("| a | long |", "| --- | --- |", "| 1 | x |")
        assertEquals(listOf("| a |      | long |", "| --- | ---- | --- |", "| 1 |      | x |"), MdTableColumn.insert(block, 1))
    }

    @Test fun aShortRowIsPaddedOutToTheNewIndex() {
        val block = listOf("| a | b | c |", "| 1 |")
        val out = MdTableColumn.insert(block, 2)!!
        assertEquals("| 1 |   |   |", out[1])
    }

    @Test fun anIndexPastTheEndAppends() {
        assertEquals(listOf("| a | b |   |"), MdTableColumn.insert(listOf("| a | b |"), 5))
    }

    @Test fun theOuterPipesAreKeptOnlyWhenTheyWereThere() {
        assertEquals("a three-character floor keeps the column able to hold a separator", listOf("a |   | b"), MdTableColumn.insert(listOf("a | b"), 1))
        assertEquals(listOf("| a |   | b"), MdTableColumn.insert(listOf("| a | b"), 1))
    }

    @Test fun aLineThatIsNotARowIsLeftAloneAndAnEmptyBlockIsRefused() {
        assertEquals(listOf("text", "| a |   |"), MdTableColumn.insert(listOf("text", "| a |"), 1))
        assertNull(MdTableColumn.insert(listOf("text", ""), 0))
        assertNull(MdTableColumn.insert(emptyList(), 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert a Table Column to the Right\", \"\") { insertTableColumnRight() }"))
        assertTrue(act.contains("\"edit.tableColumnRight\" to { insertTableColumnRight() }"))
        val helper = Regex("private fun insertTableColumnRight\\(\\) \\{([\\s\\S]{0,2200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableColumn.insert("))
        assertTrue("the block around the caret is the scope", helper.contains("tableBlock"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("a line that is not a row is said out loud", helper.contains("not a table row"))
    }
}
