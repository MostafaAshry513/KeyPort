package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: YANK (Ctrl+Y) - the readline key that puts back what Ctrl+U, Ctrl+K or Ctrl+W just killed. The pane writes
 * 0x19 through sendRaw with no Return behind the shell/SSH guard; the palette row reaches it and reports a missing
 * terminal. The live kill-ring effect is a device leg in BLOCKED.md.
 *
 * Ctrl+Y is `edit.redo` in the editor's keymap, so this command deliberately carries NO chord: the palette row is the
 * phone's route and the editor keeps its own Ctrl+Y.
 */
class TerminalYankTest {
    @Test fun thePaneSendsCtrlYThroughSendRawBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue(Regex("fun sendYank\\(\\): Boolean \\{\\s*if \\(!connected && shell == null\\) return false\\s*sendRaw\\(\"\\\\u0019\"\\)\\s*invalidate\\(\\)\\s*return true\\s*}").containsMatchIn(src))
    }

    @Test fun thePaletteRowAndBindableIdReachTheCommand() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Yank (Ctrl+Y)\", \"\") { if (term?.sendYank() != true) say(\"terminal.yank\", \"No terminal to yank into\") }"))
        assertTrue(act.contains("\"terminal.yank\" to { if (term?.sendYank() != true) say(\"terminal.yank\", \"No terminal to yank into\") }"))
    }

    @Test fun theYankKeyIsNotTheKillKeys() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue("Ctrl+K stays 0x0B", src.contains("sendRaw(\"\\u000b\")"))
        assertTrue("Ctrl+U stays 0x15", src.contains("sendRaw(\"\\u0015\")"))
        assertTrue("Ctrl+Y is 0x19", src.contains("sendRaw(\"\\u0019\")"))
    }

    @Test fun noChordIsAddedSoTheEditorKeepsCtrlYForRedo() {
        val settings = File("src/main/kotlin/app/keyport/ide/Settings.kt").readText()
        assertTrue("Ctrl+Y is still edit.redo in the defaults", settings.contains("\"ctrl+y\" to \"edit.redo\""))
        assertTrue("the terminal command is not in the keymap table", !settings.contains("terminal.yank"))
    }
}
