package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: ALIGN THE TABLE'S COLUMNS - every cell padded to its column's width with one space each side, the separator row
 * keeping its alignment colons, a short row padded out, and a table that is already aligned refused.
 */
class MdTableAlignTest {
    @Test fun theColumnsLineUp() {
        val block = listOf("| a | bbbbb |", "| --- | --- |", "| ccccc | d |")
        assertEquals(listOf("| a     | bbbbb |", "| ----- | ----- |", "| ccccc | d     |"), MdTableAlign.align(block))
    }

    @Test fun theSeparatorRowKeepsItsColons() {
        val block = listOf("| a | b |", "|:--|--:|", "| c | d |")
        assertEquals(listOf("| a   | b   |", "| :-- | --: |", "| c   | d   |"), MdTableAlign.align(block))
    }

    @Test fun aCentredColumnKeepsBothColons() {
        val block = listOf("| a |", "| :-: |", "| b |")
        assertEquals(listOf("| a   |", "| :-: |", "| b   |"), MdTableAlign.align(block))
    }

    @Test fun aShortRowIsPaddedOutToTheColumnCount() {
        val block = listOf("| a | b |", "| --- | --- |", "| c |")
        assertEquals(listOf("| a   | b   |", "| --- | --- |", "| c   |     |"), MdTableAlign.align(block))
    }

    @Test fun anAlreadyAlignedTableIsRefused() {
        assertNull(MdTableAlign.align(listOf("| a   | b   |", "| --- | --- |", "| c   | d   |")))
        assertNull(MdTableAlign.align(listOf("no table here")))
        assertNull(MdTableAlign.align(emptyList()))
    }

    @Test fun theFloorIsThreeSoASeparatorCanExist() {
        val block = listOf("| a | b |", "| - | - |")
        assertEquals(listOf("| a   | b   |", "| --- | --- |"), MdTableAlign.align(block))
    }

    @Test fun anEscapedPipeStaysEscaped() {
        // THE ESCAPE IS PART OF THE CELL, NOT OF THE TABLE: `a\|b` is one cell whose text contains a pipe. Re-emitting it
        // unescaped would turn one cell into two and change the table's shape, which is the one thing aligning must not do.
        val block = listOf("| a\\|b | c |", "| --- | --- |", "| d | e |")
        val out = MdTableAlign.align(block)!!
        // THE WIDTH IS THE VISIBLE TEXT: `a|b` is three characters, so the column is three wide and the escape does not
        // widen it.
        assertEquals(listOf("| a\\|b | c   |", "| --- | --- |", "| d   | e   |"), out)
        assertEquals("the cell is still one cell", 2, MdTableRow.cells(out[0]).size)
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Align the Table's Columns\", id = \"edit.alignTable\", \"\") { alignTable() }"))
        assertTrue(act.contains("\"edit.alignTable\" to { alignTable() }"))
        val helper = Regex("private fun alignTable\\(\\) \\{([\\s\\S]{0,2000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableAlign.align("))
        assertTrue("the block around the caret is the scope", helper.contains("tableBlock"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("nothing to align is said out loud", helper.contains("already aligned"))
    }
}
