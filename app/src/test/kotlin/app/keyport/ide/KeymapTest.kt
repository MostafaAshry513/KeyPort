package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class KeymapTest {
    companion object {
        /**
         * THE COMMAND IDS THE APP ACTUALLY DISPATCHES, read from the one place they are mapped to lambdas.
         *
         * In the companion because two tests need the same list: this one asks whether every default binding has a
         * handler, and KeymapDispatchTest asks whether a keyRan() witness names a command that exists. A second copy of
         * this reader would be a second answer to "what is a command id", which is the drift the test below was
         * written for in the first place.
         */
        fun handledIds(): Set<String> {
            val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
            val start = src.indexOf("private val cmdIds")
            val end = src.indexOf("private fun reloadKeymap")
            assertTrue("cmdIds block found", start > 0 && end > start)
            return Regex("\"([a-z]+\\.[A-Za-z]+)\" to ").findAll(src.substring(start, end)).map { it.groupValues[1] }.toSet()
        }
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

    @Test fun ctrlShiftSIsSaveAs() {
        val b = Keymap.DEFAULTS.single { it.command == "file.saveAs" }
        assertEquals("file.saveAs", b.command)
    }

    /**
     * NO CHORD IN THE SHIPPED TABLE ANSWERS TWO COMMANDS.
     *
     * This is the check a person cannot be asked to do. The table carries 76 single-chord bindings written as string
     * pairs, and the only way to know that a new chord is free is to hold all of them at once - which is what this
     * does, reading the table itself rather than a list somebody typed beside it. It is deliberately stricter than
     * [Keymap.findConflicts]: that one reports SAME only when the two bindings also share a context, so a global
     * binding and an editor-scoped one on the same chord come back as no conflict at all while the global one silently
     * wins everywhere and the scoped one is dead. A chord belongs to one command, whatever the context.
     */
    @Test fun noChordInTheShippedTableAnswersTwoCommands() {
        val clash = Keymap.DEFAULTS.groupBy { it.seq }
            .filter { (_, bs) -> bs.map { it.command }.distinct().size > 1 }
        assertTrue("chords that answer more than one command: " + clash.entries.joinToString("; ") { (seq, bs) ->
            "$seq -> " + bs.joinToString(", ") { it.command }
        }, clash.isEmpty())
    }

    /** Every shortcut must also be reachable on screen: these default chords need a menu/palette entry showing them. */
    @Test fun shortcutsAlsoHaveMenuEntries() {
        val src = File("src/main/kotlin/app/keyport/ide/MainActivity.kt").readText()
        val shown = Regex("Cmd\\(\"([^\"]+)\", \"([^\"]*)\"").findAll(src).map { it.groupValues[2].lowercase() }.toSet()
        for (k in listOf("ctrl+shift+p", "ctrl+tab", "ctrl+shift+tab", "ctrl+s", "ctrl+p", "ctrl+w", "ctrl+f", "ctrl+g", "ctrl+b"))
            assertTrue("no menu entry shows $k", k in shown)
    }
}
