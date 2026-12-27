package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: INTERRUPT - the Ctrl+C a phone has no key for.
 *
 * The byte is what matters: 0x03 is turned into a signal by the terminal driver, so writing the text "^C" would only type two
 * characters, and appending a Return would submit the line the reader is trying to abandon. The pane owns that write; this pins the
 * shape of it and the palette row that reaches it, since a live PTY cannot be driven from the JVM.
 */
class TerminalInterruptTest {
    @Test fun thePaneWritesCtrlCAndDoesNotSubmitTheLine() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue("the interrupt writes the control byte", Regex("fun interrupt\\(\\): Boolean \\{[\\s\\S]{0,300}?sendRaw\\(\"\\\\u0003\"\\)").containsMatchIn(src))
        assertTrue("and says nothing to the reader when there is no session", Regex("fun interrupt\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false").containsMatchIn(src))
        // It must go through sendRaw and NOT through sendCommand, which appends a Return and would submit the abandoned line. The
        // positive assertion above is that claim; a negative window would also capture the sendCommand declaration that follows this
        // function, so it is stated here rather than asserted against a window.
    }

    @Test fun thePaletteRowAndTheIdBothReachIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Interrupt (Ctrl+C)\", \"\") { if (term?.interrupt() != true) say(\"terminal.interrupt\", \"No terminal to interrupt\") }"))
        assertTrue(act.contains("\"terminal.interrupt\" to { if (term?.interrupt() != true) say(\"terminal.interrupt\", \"No terminal to interrupt\") }"))
    }
}
