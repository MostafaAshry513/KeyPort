package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * EDIT: SELECT WHOLE LINES - the selection grows to column 0 of its first line and the last character of its last line,
 * without the newline that starts the next one.
 */
class WholeLinesTest {
    private val doc = "one\ntwo\nthree"

    @Test fun aSelectionInsideOneLineGrowsToThatLine() {
        assertEquals(0 to 3, WholeLines.range(doc, 1, 2))
    }

    @Test fun aSelectionAcrossLinesGrowsToBothBoundaries() {
        assertEquals("from the start of one to the end of two", 0 to 7, WholeLines.range(doc, 2, 5))
        assertEquals("and the newline after the last line is not included", 4 to 13, WholeLines.range(doc, 5, 12))
    }

    @Test fun aBareCaretGrowsToItsOwnLine() {
        assertEquals(4 to 7, WholeLines.range(doc, 5, 5))
        assertEquals("the last line has no newline to stop at", 8 to 13, WholeLines.range(doc, 12, 12))
    }

    @Test fun aBackwardsSelectionGrowsTheSameWay() {
        assertEquals(0 to 7, WholeLines.range(doc, 5, 2))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Edit: Select Whole Lines\", \"\") { selectWholeLines() }"))
        assertTrue(act.contains("\"edit.selectWholeLines\" to { selectWholeLines() }"))
        val helper = Regex("private fun selectWholeLines\\(\\) \\{([\\s\\S]{0,700}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("WholeLines.range(ed.text.toString(), c.left, c.right)"))
        assertTrue(helper.contains("ed.setSelectionRegion(p.line, p.column, q.line, q.column)"))
        assertTrue(helper.contains("\"Selected \" + (q.line - p.line + 1) + \" whole line(s)\""))
    }
}
