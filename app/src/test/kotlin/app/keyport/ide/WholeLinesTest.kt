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

    @Test fun theCaretOnLineThreeColumnSevenSelectsTheWholeLineAndCopyTakesAllOfIt() {
        val text = "one\ntwo\nthree\nfour"
        // Line 3 ("three") starts at offset 8; column 7 is its last character, offset 12.
        val r = WholeLines.range(text, 12, 12)
        assertEquals("the whole of line 3 is selected, not the part after the caret", "three", text.substring(r.first, r.second))
        assertEquals("and it starts at column 0 of that line", 8, r.first)
    }

    @Test fun anExistingMultiLineSelectionExtendsToWholeLinesRatherThanBeingReplaced() {
        val text = "one\ntwo\nthree\nfour"
        // selected from the middle of line 1 to the middle of line 3: offsets 1..10
        val r = WholeLines.range(text, 1, 10)
        assertEquals("the block is not replaced, it grows to both line edges", 0, r.first)
        assertEquals("and it covers all of line 3", 13, r.second)
        assertEquals("one\ntwo\nthree", text.substring(r.first, r.second))
    }

    @Test fun theControlCaseExpandsToTheCaretLineAndNotToTheBuffer() {
        val text = "one\ntwo\nthree\nfour"
        val r = WholeLines.range(text, 12, 12)
        assertEquals("the caret's own line, not the whole buffer", "three", text.substring(r.first, r.second))
        assertTrue("and it is not the whole document", r.second < text.length)
    }

    @Test fun theChordIsCtrlLAndItReachesTheCommand() {
        val settings = File("src/main/kotlin/app/keyport/ide/Settings.kt").readText()
        assertTrue("the binding is Ctrl+L, as main asked", settings.contains("\"ctrl+l\" to \"edit.selectWholeLines\""))
        assertTrue("and Select Line moved to Alt+L so it keeps a route", settings.contains("\"alt+l\" to \"edit.selectLine\""))
        assertTrue(settings.contains("\"edit.selectWholeLines\""))
        val table = File("../tools/qa/keymap_defaults.txt").readText()
        assertTrue("the generated table carries Ctrl+L", table.contains("ctrl+l\tedit.selectWholeLines\trouter\teditor-scope"))
        assertTrue("and Alt+L for Select Line", table.contains("alt+l\tedit.selectLine\trouter\teditor-scope"))
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue("the Ctrl branch dispatches the whole-lines command",
            act.contains("KeyEvent.KEYCODE_L -> if (focus == Focus.EDITOR) { keyRan(\"edit.selectWholeLines\"); selectWholeLines(); return true }"))
        assertTrue("the Alt branch keeps Select Line",
            act.contains("KeyEvent.KEYCODE_L -> { keyRan(\"edit.selectLine\"); editOp { EditOps.selectLine(it) }; return true }"))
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
