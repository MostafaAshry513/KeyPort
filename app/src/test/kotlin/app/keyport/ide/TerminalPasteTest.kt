package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: PASTE FROM CLIPBOARD - the Ctrl+Shift+V a phone has no keyboard for.
 *
 * A live PTY cannot be driven from the JVM, so this pins the two shapes that make the command honest: the pane's paste
 * sends the clipboard text with line breaks turned into CR for a shell (the terminal's Return) or hands it to the
 * emulator's own paste, and the palette row refuses an empty clipboard / missing terminal out loud, shows the terminal
 * and puts focus there before pasting. The actual bytes reaching the shell are a device leg in BLOCKED.md.
 */
class TerminalPasteTest {
    @Test fun thePanePastesClipboardTextThroughTheSessionAwarePath() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        assertTrue("paste reads the system clipboard", Regex("fun paste\\(\\) \\{[\\s\\S]{0,300}?primaryClip").containsMatchIn(src))
        assertTrue(
            "a shell gets CR line breaks, an emulator gets its own paste, and the fallback keeps one line",
            Regex("if \\(shell != null\\) sendRaw\\(t\\.replace\\(\"\\\\r\\\\n\", \"\\\\r\"\\)\\.replace\\('\\\\n', '\\\\r'\\)\\) else if \\(connected\\) emu\\?\\.paste\\(t\\) else \\{ line\\.append\\(t\\.replace\\(\"\\\\n\", \" \"\\)\\); print\\(t\\.replace\\(\"\\\\n\", \" \"\\)\\) }").containsMatchIn(src),
        )
    }

    @Test fun thePaletteRowAndTheIdBothReachTheTerminalPaste() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        assertTrue(act.contains("Cmd(\"Terminal: Paste from Clipboard\", \"\") { pasteIntoTerminal() }"))
        assertTrue(act.contains("\"terminal.paste\" to { pasteIntoTerminal() }"))
        val helper = Regex("private fun pasteIntoTerminal\\(\\) \\{([\\s\\S]{0,900}?)\\n    }").find(act)?.groupValues?.get(1) ?: ""
        assertTrue("no terminal is refused with a message", helper.contains("say(\"terminal.paste\", \"No terminal is open\")"))
        assertTrue("an empty clipboard is refused with a message", helper.contains("say(\"terminal.paste\", \"The clipboard is empty\")"))
        assertTrue("the terminal is shown and focused", helper.contains("termOpen = true") && helper.contains("goFocus(Focus.TERMINAL)"))
        assertTrue("the pane's own paste is called", helper.contains("t.paste()"))
        assertTrue("the paste is reported", helper.contains("say(\"terminal.paste\", \"Pasted "))
    }
}
