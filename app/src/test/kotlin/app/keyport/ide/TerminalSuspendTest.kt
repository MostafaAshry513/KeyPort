package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: SUSPEND THE FOREGROUND JOB (Ctrl+Z) - the byte that stops the running command and hands the prompt back, so
 * a hung command can be kept and resumed with `fg` instead of killed or lost with the tab. The live effect is a device
 * leg in BLOCKED.md.
 */
class TerminalSuspendTest {
    @Test fun thePaneSendsCtrlZThroughSendRawBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendSuspend\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u001a\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Suspend the Foreground Job (Ctrl+Z)\", \"\") { if (term?.sendSuspend() != true) say(\"terminal.suspend\", \"No terminal to suspend a job in\") }"))
        assertTrue(act.contains("\"terminal.suspend\" to { if (term?.sendSuspend() != true) say(\"terminal.suspend\", \"No terminal to suspend a job in\") }"))
    }

    @Test fun theSuspendKeyIsNotTheInterruptOrTheEof() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue("Ctrl+C stays 0x03", src.contains("sendRaw(\"\\u0003\")"))
        assertTrue("Ctrl+D stays 0x04", src.contains("sendRaw(\"\\u0004\")"))
        assertTrue("Ctrl+Z is 0x1A", src.contains("sendRaw(\"\\u001a\")"))
    }
}
