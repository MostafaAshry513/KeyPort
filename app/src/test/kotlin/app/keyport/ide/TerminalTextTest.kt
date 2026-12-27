package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * COPYING THE TERMINAL'S OUTPUT: the lines that were printed, not the empty rows the screen keeps below the prompt.
 *
 * The distinction is the whole feature: a screen is a grid, its unused bottom rows are blank, and copying those turns a stack trace
 * into a trace followed by a screenful of nothing. Interior and leading blanks are output, so they stay.
 */
class TerminalTextTest {
    @Test fun theEmptyTailIsDroppedAndTheRestIsKept() {
        assertEquals("line one\nline two", TerminalText.copy(listOf("line one", "line two", "", "", "")))
        // A blank line the shell printed in the middle stays: it is part of the output.
        assertEquals("a\n\nb", TerminalText.copy(listOf("a", "", "b", "", "")))
        // A leading blank row stays too: that is where the output began.
        assertEquals("\na", TerminalText.copy(listOf("", "a", "", "")))
    }

    @Test fun onlyTheLastRowsAreTaken() {
        assertEquals("c\nd", TerminalText.copy(listOf("a", "b", "c", "d"), max = 2))
        assertEquals("", TerminalText.copy(emptyList()))
        assertEquals("", TerminalText.copy(listOf("a"), max = 0))
        // A screen of nothing but blanks copies nothing, which the command then says rather than putting an empty string on the clipboard.
        assertEquals("", TerminalText.copy(listOf("", "", "")))
    }

    @Test fun theCommandReadsThePaneAndCopiesIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        org.junit.Assert.assertTrue(act.contains("Cmd(\"Terminal: Copy Output\", \"\") { copyTerminalOutput() }"))
        org.junit.Assert.assertTrue(act.contains("\"terminal.copyOutput\" to { copyTerminalOutput() }"))
        org.junit.Assert.assertTrue(act.contains("val text = TerminalText.copy(t.recentLines(200))"))
    }

    @Test fun theOutputSearchIsCaseInsensitiveAndStartsWhereItIsTold() {
        val rows = listOf("$ make", "Error: not a thing", "ok", "another error")
        assertEquals(1 to 0, TerminalText.find(rows, "error"))
        assertEquals(3 to 8, TerminalText.find(rows, "error", from = 2))
        assertEquals(null, TerminalText.find(rows, "error", from = 4))
        assertEquals(null, TerminalText.find(rows, ""))
        assertEquals(null, TerminalText.find(emptyList(), "x"))
    }

    @Test fun theFindCommandIsWired() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        org.junit.Assert.assertTrue(act.contains("Cmd(\"Terminal: Find in Output\", \"\") { findInTerminal() }"))
        org.junit.Assert.assertTrue(act.contains("\"terminal.find\" to { findInTerminal() }"))
        org.junit.Assert.assertTrue(act.contains("val hit = TerminalText.find(rows, q.trim())"))
    }
}
