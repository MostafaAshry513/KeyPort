package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: REVERSE HISTORY SEARCH (Ctrl+R) - the readline incremental history-search key a phone lacks.
 *
 * The pane writes 0x12 through sendRaw with no Return, guarded by a shell/SSH session; the palette row reaches it and
 * reports a missing terminal. Typing the query/accepting Enter happens in the terminal as usual. The live effect is a
 * device leg in BLOCKED.md.
 */
class TerminalHistorySearchTest {
    @Test fun thePaneSendsCtrlRThroughSendRawBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendHistorySearch\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0012\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Reverse History Search (Ctrl+R)\", \"\") { if (term?.sendHistorySearch() != true) say(\"terminal.historySearch\", \"No terminal to search history in\") }"))
        assertTrue(act.contains("\"terminal.historySearch\" to { if (term?.sendHistorySearch() != true) say(\"terminal.historySearch\", \"No terminal to search history in\") }"))
    }
}
