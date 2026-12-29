package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * MARKDOWN: CONVERT SELECTION TO A TABLE ROW - the delimiter is a tab when there is one and a comma otherwise, the cells
 * are trimmed, a pipe inside a cell is escaped, and one cell is not a row.
 */
class MdTableRowFromTest {
    @Test fun aCsvLineBecomesARow() {
        assertEquals("| a | b | c |", MdTableRowFrom.of("a,b,c"))
        assertEquals("| a | b |", MdTableRowFrom.of("  a ,  b  "))
    }

    @Test fun aTabbedLineBecomesARow() {
        assertEquals("| a | b | c |", MdTableRowFrom.of("a\tb\tc"))
        assertEquals("the tab wins when both are present", "| a | b,c |", MdTableRowFrom.of("a\tb,c"))
    }

    @Test fun aPipeInsideACellIsEscaped() {
        assertEquals("| a\\|b | c |", MdTableRowFrom.of("a|b,c"))
    }

    @Test fun oneCellIsNotARow() {
        assertNull(MdTableRowFrom.of("a"))
        assertNull(MdTableRowFrom.of(""))
        assertNull(MdTableRowFrom.of("   "))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Markdown: Convert Selection to a Table Row\", id = \"edit.tableRowFromSelection\", \"\") { markdownTableRowFromSelection() }"))
        assertTrue(act.contains("\"edit.tableRowFromSelection\" to { markdownTableRowFromSelection() }"))
        val helper = Regex("private fun markdownTableRowFromSelection\\(\\) \\{([\\s\\S]{0,4000}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("MdTableRowFrom.of("))
        assertTrue("a selection is required", helper.contains("if (!c.isSelected)"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("one cell is said out loud", helper.contains("at least two cells"))
    }
}
