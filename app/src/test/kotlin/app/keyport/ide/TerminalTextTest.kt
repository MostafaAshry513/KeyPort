package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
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
        org.junit.Assert.assertTrue(act.contains("val hit = TerminalText.find(rows, needle, from)"))
    }

    @Test fun searchingAgainStartsWhereTheLastMatchWas() {
        // The command's loop: find from the last row + 1, and wrap when there is nothing below - which is what Enter alone does.
        val rows = listOf("error one", "ok", "error two", "error three")
        val first = TerminalText.find(rows, "error", 0)!!
        assertEquals(0, first.first)
        val second = TerminalText.find(rows, "error", first.first + 1)!!
        assertEquals(2, second.first)
        val third = TerminalText.find(rows, "error", second.first + 1)!!
        assertEquals(3, third.first)
        // Nothing below the last match: the search itself answers null, and the COMMAND is what wraps to row 0 (asserted below).
        assertEquals(null, TerminalText.find(rows, "error", third.first + 1))
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("val from = if (q.isBlank()) termFindRow + 1 else 0"))
        assertTrue(act.contains("?: TerminalText.find(rows, needle, 0)"))
    }
}
