package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: SEND TAB - the completion/indent key a phone keyboard does not have.
 *
 * A terminal driver reads 0x09 as Tab, so the literal tab goes through sendRaw with no Return after it; that is the
 * shell's completion key and a REPL's indent key. A live PTY cannot be driven from the JVM, so this pins the byte path
 * and the palette row/id, with the session effect as a device leg in BLOCKED.md.
 */
class TerminalTabTest {
    @Test fun thePaneWritesATabThroughSendRawWithoutAReturn() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(
            Regex("fun sendTab\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\t\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src),
        )
        // sendCommand appends a Return and is not the path; the positive assertion above (sendRaw only) states that.
    }

    @Test fun thePaletteRowAndBindableIdReachTheTab() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Send Tab\", \"\") { if (term?.sendTab() != true) say(\"terminal.tab\", \"No terminal to send Tab to\") }"))
        assertTrue(act.contains("\"terminal.tab\" to { if (term?.sendTab() != true) say(\"terminal.tab\", \"No terminal to send Tab to\") }"))
    }
}
