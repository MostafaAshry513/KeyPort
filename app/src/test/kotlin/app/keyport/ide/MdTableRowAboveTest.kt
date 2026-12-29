package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: INSERT A TABLE ROW ABOVE - the same empty row `Insert a Table Row Below` builds, put BEFORE the caret's line, and a
 * line that is not a row refused. The row's own shape is pinned by `MdTableRowTest`; this class pins the placement.
 */
class MdTableRowAboveTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Insert a Table Row Above\", id = \"edit.tableRowAbove\", \"\") { insertTableRowAbove() }"))
        assertTrue(act.contains("\"edit.tableRowAbove\" to { insertTableRowAbove() }"))
        val helper = Regex("private fun insertTableRowAbove\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("the row is the same one the command below builds", helper.contains("MdTableRow.blankRow("))
        assertTrue("it goes BEFORE the caret's line", helper.contains("t.insert(line, 0, row + \"\\n\")"))
        assertTrue("one batch edit, one undo", helper.contains("beginBatchEdit()") && helper.contains("endBatchEdit()"))
        assertTrue(helper.contains("doc.dirty = true"))
        assertTrue("a line that is not a row is said out loud", helper.contains("not a table row"))
        assertTrue("the caret is left on the new row", helper.contains("setSelectionRegion("))
    }

    @Test fun theRowShapeIsTheOneTheOtherCommandUses() {
        // The placement differs; the shape must not. If the two commands ever disagree about the row they build, a table
        // would gain a row of one width above and another below.
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val above = Regex("private fun insertTableRowAbove\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        val below = Regex("private fun insertTableRowBelow\\(\\) \\{([\\s\\S]{0,1600}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(above.contains("MdTableRow.blankRow(text)"))
        assertTrue(below.contains("MdTableRow.blankRow(text)"))
    }
}
