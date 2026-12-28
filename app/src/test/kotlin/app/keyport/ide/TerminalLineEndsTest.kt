package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: BEGINNING / END OF LINE (Ctrl+A, Ctrl+E) - the readline keys, distinct from the Home/End sequences the palette
 * already had, because a program with its own line editor answers the control character and not the sequence.
 */
class TerminalLineEndsTest {
    @Test fun thePaneSendsCtrlAAndCtrlEThroughSendRaw() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendLineStart\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0001\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
        assertTrue(Regex("fun sendLineEnd\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0005\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowsAndBindableIdsReachTheCommands() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Beginning of Line (Ctrl+A)\", \"\") { if (term?.sendLineStart() != true) say(\"terminal.lineStart\", \"No terminal to move in\") }"))
        assertTrue(act.contains("Cmd(\"Terminal: End of Line (Ctrl+E)\", \"\") { if (term?.sendLineEnd() != true) say(\"terminal.lineEnd\", \"No terminal to move in\") }"))
        assertTrue(act.contains("\"terminal.lineStart\" to { if (term?.sendLineStart() != true) say(\"terminal.lineStart\", \"No terminal to move in\") }"))
        assertTrue(act.contains("\"terminal.lineEnd\" to { if (term?.sendLineEnd() != true) say(\"terminal.lineEnd\", \"No terminal to move in\") }"))
    }

    @Test fun theControlBytesAreDistinctFromTheOtherKeys() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        for (b in listOf("\\u0001", "\\u0003", "\\u0004", "\\u0005", "\\u000b", "\\u0012", "\\u0015", "\\u0019", "\\u001a")) {
            assertTrue("byte $b is sent somewhere", src.contains("sendRaw(\"$b\")"))
        }
    }
}
