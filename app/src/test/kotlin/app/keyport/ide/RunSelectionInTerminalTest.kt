package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: RUN THE SELECTED TEXT - the command written in the editor goes to the shell in one step: folded to one line,
 * sent through sendCommand (which appends the Return), refused with no selection, no terminal or an empty fold.
 */
class RunSelectionInTerminalTest {
    @Test fun thePaletteRowAndBindableIdExist() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Run the Selected Text\", \"\") { runSelectionInTerminal() }"))
        assertTrue(act.contains("\"terminal.runSelection\" to { runSelectionInTerminal() }"))
    }

    @Test fun theHandlerFoldsToOneLineAndSendsIt() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val helper = Regex("private fun runSelectionInTerminal\\(\\) \\{([\\s\\S]{0,1200}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue(helper.contains("if (!c.isSelected) { say(\"terminal.runSelection\", \"Select the command to run first\"); return }"))
        assertTrue("the text is folded to one line before it is sent",
            helper.contains("val cmd = ed.text.substring(c.left, c.right).replace('\\r', ' ').replace('\\n', ' ').trim()"))
        assertTrue(helper.contains("term?.sendCommand(cmd) != true"))
        assertTrue(helper.contains("\"No terminal to run it in\""))
    }

    @Test fun sendCommandIsTheOneThatAppendsTheReturn() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        val fn = Regex("fun sendCommand\\(cmd: String\\): Boolean \\{([\\s\\S]{0,400}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("the guard is the session", fn.contains("if (!connected && shell == null) return false"))
        assertTrue("and the Return is appended here, not by the caller", fn.contains("sendRaw(cmd.replace(\"\\r\", \"\").replace(\"\\n\", \" \") + \"\\r\")"))
    }
}
