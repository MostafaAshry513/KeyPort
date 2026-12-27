package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: CLEAR SCREEN (Ctrl+L) - the redraw/clear key a phone keyboard does not have.
 *
 * The pane sends the 0x0c form-feed byte through sendRaw with no Return, guarded by a shell/SSH session. Whether the
 * shell or REPL redraws/clears is only observable on a device (BLOCKED.md).
 */
class TerminalClearTest {
    @Test fun thePaneSendsCtrlLThroughSendRawWithoutAReturn() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(
            Regex("fun sendClear\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u000c\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src),
        )
    }

    @Test fun thePaletteRowAndBindableIdReachTheClear() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Clear Screen (Ctrl+L)\", \"\") { if (term?.sendClear() != true) say(\"terminal.clear\", \"No terminal to clear\") }"))
        assertTrue(act.contains("\"terminal.clear\" to { if (term?.sendClear() != true) say(\"terminal.clear\", \"No terminal to clear\") }"))
    }
}
