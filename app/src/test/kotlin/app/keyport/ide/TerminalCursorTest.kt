package app.keyport.ide

import java.io.File
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * TERMINAL: CURSOR UP/DOWN/LEFT/RIGHT - the four arrow keys a phone keyboard does not have.
 *
 * A terminal reads the standard CSI sequences ESC [ A/B/C/D; Up/Down recall history, Left/Right move the cursor for
 * editing a command. A live PTY cannot be driven from the JVM, so this pins the pane's mappings/guard and the four
 * palette rows/ids; the effect on a real session is a device leg in BLOCKED.md.
 */
class TerminalCursorTest {
    @Test fun thePaneMapsEachDirectionToItsCsiSequenceBehindTheSessionGuard() {
        val src = File("src/main/kotlin/app/keyport/ide/TerminalPane.kt").readText()
        val fn = Regex("fun sendCursor\\(direction: Char\\): Boolean \\{([\\s\\S]{0,700}?)\\n    }").find(src)?.groupValues?.get(1) ?: ""
        assertTrue("refuses with no shell or SSH session", fn.contains("if (!connected && shell == null) return false"))
        assertTrue("up is ESC [ A", fn.contains("'U' -> \"\\u001b[A\""))
        assertTrue("down is ESC [ B", fn.contains("'D' -> \"\\u001b[B\""))
        assertTrue("right is ESC [ C", fn.contains("'R' -> \"\\u001b[C\""))
        assertTrue("left is ESC [ D", fn.contains("'L' -> \"\\u001b[D\""))
        assertTrue("an unknown direction refuses", fn.contains("else -> return false"))
        assertTrue("sends through sendRaw and invalidates", fn.contains("sendRaw(seq)") && fn.contains("invalidate()"))
    }

    @Test fun theFourPaletteRowsAndBindableIdsReachTheHelper() {
        val act = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        for ((label, dir, id) in listOf(
            Triple("Terminal: Cursor Up", "U", "terminal.up"),
            Triple("Terminal: Cursor Down", "D", "terminal.down"),
            Triple("Terminal: Cursor Left", "L", "terminal.left"),
            Triple("Terminal: Cursor Right", "R", "terminal.right"),
        )) {
            assertTrue("palette row $label", act.contains("Cmd(\"$label\", \"\") { terminalCursor('$dir') }"))
            assertTrue("bindable id $id", act.contains("\"$id\" to { terminalCursor('$dir') }"))
        }
        assertTrue(act.contains("say(\"terminal.cursor\", \"No terminal to send a cursor key to\")"))
    }
}
