package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: HOME / END - move to the start or end of a terminal line, another key pair a phone keyboard lacks.
 *
 * The pane sends the standard Home/End CSI sequences (ESC [ H / ESC [ F) through sendRaw with no Return, guarded by
 * a shell/SSH session. A live PTY cannot be driven from the JVM, so the effect is a device leg in BLOCKED.md.
 */
class TerminalHomeEndTest {
    @Test fun thePaneSendsHomeAndEndCsiSequencesBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        val fn = Regex("fun sendEdge\\(end: Boolean\\): Boolean \\{([\\s\\S]{0,400}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("refuses with no shell or SSH session", fn.contains("if (!connected && shell == null) return false"))
        assertTrue("end is ESC [ F and home is ESC [ H", fn.contains("sendRaw(if (end) \"\\u001b[F\" else \"\\u001b[H\")"))
        assertTrue("invalidates", fn.contains("invalidate()"))
    }

    @Test fun thePaletteRowsAndBindableIdsReachTheHelper() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Home\", \"\") { terminalEdge(false) }"))
        assertTrue(act.contains("Cmd(\"Terminal: End\", \"\") { terminalEdge(true) }"))
        assertTrue(act.contains("\"terminal.home\" to { terminalEdge(false) }"))
        assertTrue(act.contains("\"terminal.end\" to { terminalEdge(true) }"))
        assertTrue(act.contains("say(\"terminal.edge\", if (end) \"No terminal to send End to\" else \"No terminal to send Home to\")"))
    }
}
