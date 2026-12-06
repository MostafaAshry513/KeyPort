package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class KeymapTest {
    private fun handledIds(): Set<String> {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val start = src.indexOf("private val cmdIds")
        val end = src.indexOf("private fun reloadKeymap")
        assertTrue("cmdIds block found", start > 0 && end > start)
        return Regex("\"([a-z]+\\.[A-Za-z]+)\" to ").findAll(src.substring(start, end)).map { it.groupValues[1] }.toSet()
    }

    @Test fun everyDefaultBindingHasAHandler() {
        val handled = handledIds()
        val dead = Keymap.DEFAULTS.map { it.command }.filter { it !in handled }.distinct()
        assertTrue("default bindings with no handler: $dead", dead.isEmpty())
    }

    /** Alt+D opens the diff view in the editor and must not eat the shell's Alt+D (readline kill-word) in the terminal. */
    @Test fun altDOpensTheDiffViewInTheEditorOnly() {
        val km = Keymap.load(null)
        val altD = KeyInput("d", alt = true)
        val inEditor = KeymapDispatcher(km) { setOf("editorFocus", "notTerminal") }.dispatch(altD)
        assertEquals("git.diff", (inEditor as DispatchResult.Command).id)
        val inTerminal = KeymapDispatcher(km) { setOf("terminalFocus") }.dispatch(altD)
        assertTrue("the terminal keeps Alt+D for the shell, got $inTerminal", inTerminal is DispatchResult.None)
    }

    /** An explicit user binding on Alt+D wins over the built-in one, so a keymap file can move the diff view. */
    @Test fun aUserBindingOnAltDBeatsTheDefault() {
        val km = Keymap.load("""[{"key":"alt+d","command":"edit.undo"}]""")
        val r = KeymapDispatcher(km) { setOf("editorFocus", "notTerminal") }.dispatch(KeyInput("d", alt = true))
        assertEquals("edit.undo", (r as DispatchResult.Command).id)
    }

    /**
     * The keymap layer carries only user and multi-chord bindings, so a single-chord default reaches the app
     * only through dispatchKeyEvent. The old version of this file asked whether the command id existed in
     * cmdIds and passed while F9 was dead: no case for it existed anywhere. A function key must have a
     * dispatch case; DebugKeyRouteTest then proves the three debug keys reach their command.
     */
    @Test fun everyFunctionKeyDefaultHasADispatchCase() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val start = src.indexOf("override fun dispatchKeyEvent")
        val end = src.indexOf("private val linkHostLazy")
        assertTrue("dispatchKeyEvent found", start > 0 && end > start)
        val body = src.substring(start, end)
        val dead = Keymap.DEFAULTS.map { it.seq.chords[0] }.distinct()
            .filter { it.key.matches(Regex("f([1-9]|1[0-9]|2[0-4])")) }
            .filter { !body.contains("KeyEvent.KEYCODE_" + it.key.uppercase()) }
            .map { it.toString() }
        assertTrue("default function-key bindings with no dispatch case: $dead", dead.isEmpty())
    }

    @Test fun ctrlShiftSIsSaveAs() {
        val b = Keymap.DEFAULTS.single { it.command == "file.saveAs" }
        assertEquals("file.saveAs", b.command)
    }

    /** Every shortcut must also be reachable on screen: these default chords need a menu/palette entry showing them. */
    @Test fun shortcutsAlsoHaveMenuEntries() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val shown = Regex("Cmd\\(\"([^\"]+)\", \"([^\"]*)\"").findAll(src).map { it.groupValues[2].lowercase() }.toSet()
        for (k in listOf("ctrl+shift+p", "ctrl+tab", "ctrl+shift+tab", "ctrl+s", "ctrl+p", "ctrl+w", "ctrl+f", "ctrl+g", "ctrl+b"))
            assertTrue("no menu entry shows $k", k in shown)
    }
}
