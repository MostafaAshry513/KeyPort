package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: SEND ESCAPE - the Esc a phone keyboard does not have.
 *
 * 0x1b through sendRaw is what a terminal program reads as Escape (vim insert mode, menus, prompts), with no Return
 * after it. A live PTY cannot be driven from the JVM, so this pins the pane's byte path and the palette row/id; the
 * effect on a real session is a device leg in BLOCKED.md.
 */
class TerminalEscTest {
    @Test fun thePaneWritesEscapeThroughSendRawWithoutAReturn() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(
            Regex("fun sendEsc\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u001b\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src),
        )
        // sendCommand appends a Return and is not the path; the positive assertion above (sendRaw only) states that.
    }

    @Test fun thePaletteRowAndBindableIdReachTheEscape() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Send Escape\", \"\") { if (term?.sendEsc() != true) say(\"terminal.esc\", \"No terminal to send Escape to\") }"))
        assertTrue(act.contains("\"terminal.esc\" to { if (term?.sendEsc() != true) say(\"terminal.esc\", \"No terminal to send Escape to\") }"))
    }
}
