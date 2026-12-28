package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: SCROLL TO THE TOP OF THE SCROLLBACK / TO THE BOTTOM - the two ends of a long log, which on a phone are a very
 * long fling away. The pane's own `top` offset is the scroll position, so the top end is the whole transcript and the
 * bottom end is the live screen; both are guarded on a session and the palette rows report a missing terminal.
 */
class TerminalScrollEndsTest {
    @Test fun thePaneSetsTheScrollOffsetToEachEnd() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun scrollToTop\\(\\): Boolean \\{\\s*val e = emu \\?: return false\\s*top = -e\\.screen\\.activeTranscriptRows\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
        assertTrue(Regex("fun scrollToBottom\\(\\): Boolean \\{\\s*if \\(emu == null\\) return false\\s*top = 0\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowsAndBindableIdsReachTheCommands() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Scroll to the Top of the Scrollback\", \"\") { if (term?.scrollToTop() != true) say(\"terminal.scrollTop\", \"No terminal to scroll\") }"))
        assertTrue(act.contains("Cmd(\"Terminal: Scroll to the Bottom\", \"\") { if (term?.scrollToBottom() != true) say(\"terminal.scrollBottom\", \"No terminal to scroll\") }"))
        assertTrue(act.contains("\"terminal.scrollTop\" to { if (term?.scrollToTop() != true) say(\"terminal.scrollTop\", \"No terminal to scroll\") }"))
        assertTrue(act.contains("\"terminal.scrollBottom\" to { if (term?.scrollToBottom() != true) say(\"terminal.scrollBottom\", \"No terminal to scroll\") }"))
    }
}
