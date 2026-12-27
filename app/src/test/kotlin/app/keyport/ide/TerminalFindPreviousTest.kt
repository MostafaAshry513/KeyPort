package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: FIND PREVIOUS IN OUTPUT - walk backward through the terminal's 200 rows, the sibling of Find in Output.
 *
 * The pure backward search is case-insensitive, excludes [before], refuses a blank needle and answers null at the
 * top; the command shares the forward find's remembered query and row (Enter alone steps previous, wraps to the
 * bottom), reports the line and says 'No match' otherwise. The rows come from the pane's own buffer, so no device
 * leg is needed for the search itself.
 */
class TerminalFindPreviousTest {
    @Test fun findBackWalksUpwardFromBeforeAndStopsAtTheTop() {
        val rows = listOf("alpha one", "beta ALPHA two", "gamma")
        assertEquals(1 to 5, TerminalText.findBack(rows, "alpha", 3))
        assertEquals(0 to 0, TerminalText.findBack(rows, "alpha", 1))
        assertNull(TerminalText.findBack(rows, "alpha", 0))
        assertNull(TerminalText.findBack(rows, "nope", 3))
        assertEquals(1 to 5, TerminalText.findBack(rows, "alpha", 99))
        assertNull(TerminalText.findBack(rows, "", 3))
        assertNull(TerminalText.findBack(emptyList(), "alpha", 0))
    }

    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Find Previous in Output\", \"\") { findInTerminalPrev() }"))
        assertTrue(act.contains("\"terminal.findPrev\" to { findInTerminalPrev() }"))
    }

    @Test fun theHandlerUsesThePureBackwardSearchAndWrapsWithTheRememberedQuery() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun findInTerminalPrev\\(\\) \\{([\\s\\S]{0,1400}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no terminal is refused", helper.contains("say(\"terminal.findPrev\", \"No terminal is open\")"))
        assertTrue("uses the same remembered query", helper.contains("val needle = if (q.isBlank()) termFindQ else q.trim()"))
        assertTrue("starts before the last match or at the bottom for a new query", helper.contains("val before = if (q.isBlank() && termFindRow >= 0) termFindRow else rows.size"))
        assertTrue("climbs back then wraps to the bottom", helper.contains("TerminalText.findBack(rows, needle, before) ?: TerminalText.findBack(rows, needle, rows.size)"))
        assertTrue("records the found row for the next step", helper.contains("termFindRow = hit.first"))
        assertTrue("names the line", helper.contains("say(\"terminal.findPrev\", \"Line \${hit.first + 1}: \" + rows[hit.first].trim().take(120))"))
        assertTrue("no match says so", helper.contains("say(\"terminal.findPrev\", \"No match for \\\"\$needle\\\"\")"))
    }
}
