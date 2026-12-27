package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: SEND EOF - the Ctrl+D a phone has no key for.
 *
 * Like interrupt's 0x03, the byte is the point: 0x04 through sendRaw is what the line discipline turns into end of
 * input (exit a shell, close a here-doc, end a Python REPL), and appending Return would submit an empty line instead.
 * A live PTY cannot be driven from the JVM, so this pins the pane's byte path and the palette row/id that reach it;
 * the effect on a real session is a device leg in BLOCKED.md.
 */
class TerminalEofTest {
    @Test fun thePaneWritesCtrlDThroughSendRawWithoutAReturn() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(
            Regex("fun sendEof\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0004\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src),
        )
        // sendCommand appends a Return and is not the path; the positive assertion above (sendRaw only) states that.
        // A negative window would also capture the sendCommand declaration that follows this function.
    }

    @Test fun thePaletteRowAndBindableIdReachTheEOF() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Send EOF (Ctrl+D)\", \"\") { if (term?.sendEof() != true) say(\"terminal.eof\", \"No terminal to send EOF to\") }"))
        assertTrue(act.contains("\"terminal.eof\" to { if (term?.sendEof() != true) say(\"terminal.eof\", \"No terminal to send EOF to\") }"))
    }
}
