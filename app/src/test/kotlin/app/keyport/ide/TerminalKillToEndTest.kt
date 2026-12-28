package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: DELETE TO END OF LINE (Ctrl+K) - the readline kill-to-end key a phone lacks (Ctrl+U clears the whole line,
 * Ctrl+W one word). The pane writes 0x0B through sendRaw with no Return behind the shell/SSH guard; the palette row
 * reaches it and reports a missing terminal. The live readline effect is a device leg in BLOCKED.md.
 */
class TerminalKillToEndTest {
    @Test fun thePaneSendsCtrlKThroughSendRawBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendKillToEnd\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u000b\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Delete to End of Line (Ctrl+K)\", \"\") { if (term?.sendKillToEnd() != true) say(\"terminal.killToEnd\", \"No terminal to delete to the end of the line in\") }"))
        assertTrue(act.contains("\"terminal.killToEnd\" to { if (term?.sendKillToEnd() != true) say(\"terminal.killToEnd\", \"No terminal to delete to the end of the line in\") }"))
        assertTrue("the no-terminal case is said, not silent", act.contains("\"No terminal to delete to the end of the line in\""))
    }

    @Test fun theKeyIsNotTheOneCtrlUClearsTheLineWith() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue("Ctrl+U stays 0x15", src.contains("sendRaw(\"\\u0015\")"))
        assertTrue("Ctrl+K is 0x0B", src.contains("sendRaw(\"\\u000b\")"))
    }
}
