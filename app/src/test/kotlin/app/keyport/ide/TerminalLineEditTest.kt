package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: DELETE PREVIOUS WORD (Ctrl+W) AND CLEAR INPUT LINE (Ctrl+U) - the readline editing keys a phone keyboard
 * does not have.
 *
 * The pane writes 0x17 / 0x15 through sendRaw with no Return, guarded by a shell/SSH session; the palette rows reach
 * them and report a missing terminal. The live effect is a device leg in BLOCKED.md.
 */
class TerminalLineEditTest {
    @Test fun thePaneSendsCtrlWAndCtrlUThroughSendRawBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendKillWord\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0017\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
        assertTrue(Regex("fun sendKillLine\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0015\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowsAndBindableIdsReachTheLineEditingKeys() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Delete Previous Word (Ctrl+W)\", \"\") { if (term?.sendKillWord() != true) say(\"terminal.killWord\", \"No terminal to delete a word in\") }"))
        assertTrue(act.contains("Cmd(\"Terminal: Clear Input Line (Ctrl+U)\", \"\") { if (term?.sendKillLine() != true) say(\"terminal.killLine\", \"No terminal to clear the input line in\") }"))
        assertTrue(act.contains("\"terminal.killWord\" to { if (term?.sendKillWord() != true) say(\"terminal.killWord\""))
        assertTrue(act.contains("\"terminal.killLine\" to { if (term?.sendKillLine() != true) say(\"terminal.killLine\""))
    }
}
