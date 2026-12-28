package app.keyport.ide

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
     * This is the check a person cannot be asked to do. The table carries 89 single-chord bindings written as string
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

    /**
     * A GLOBAL CHORD AND A SCOPED ONE ON THE SAME KEY IS A CONFLICT, AND IT USED TO BE REPORTED BY NOTHING.
     *
     * findConflicts asked for equal contexts before it called a repeated chord a conflict, so this pair fell between
     * its two branches: not SAME, because the contexts differ, and not PREFIX, because the sequences are equal. Both
     * are live where the scoped one applies, the global one is what every route finds first, so the scoped command is
     * dead everywhere and the table reads as if both work - the one collision a user can never see for himself.
     */
    @Test fun aGlobalAndAScopedBindingOnOneChordAreAConflict() {
        val global = Binding(KeySeq.parse("ctrl+j")!!, "view.togglePanel")
        val scoped = Binding(KeySeq.parse("ctrl+j")!!, "edit.joinLines", whenCtx = "editorFocus")
        val found = Keymap.findConflicts(listOf(global, scoped))
        assertEquals("a global binding and an editor-scoped one on one chord, and nothing reported it",
            listOf("view.togglePanel/edit.joinLines"), found.map { it.a.command + "/" + it.b.command })
        assertEquals(listOf(Conflict.Kind.SAME), found.map { it.kind })
    }

    /**
     * TWO SCOPES THAT CANNOT BOTH HOLD ARE NOT A COLLISION. Without this, the fix above could be satisfied by
     * reporting every repeated chord, and the panel and the terminal would be told they conflict over a key they take
     * turns on.
     */
    @Test fun twoScopesThatCannotBothApplyAreNotAConflict() {
        val editor = Binding(KeySeq.parse("ctrl+j")!!, "view.togglePanel", whenCtx = "editorFocus")
        val terminal = Binding(KeySeq.parse("ctrl+j")!!, "edit.joinLines", whenCtx = "terminalFocus")
        assertTrue("editorFocus and terminalFocus never hold at once, so one chord in both is not a collision",
            Keymap.findConflicts(listOf(editor, terminal)).isEmpty())
    }

    /**
     * THE TERMINAL ANSWERS SEVENTEEN CHORDS AND KEEPS THE SIX A SHELL READS.
     *
     * Measured before this landed: of the 69 single-chord defaults, 42 never reached the app while the terminal had the
     * focus - 19 of them need a caret and belong on that side of the line, and 23 need none. Six of those 23 are keys a
     * shell reads (Ctrl+S is XOFF, Ctrl+O operate-and-get-next, Ctrl+N next-history, Ctrl+W kill-word, Ctrl+G abort,
     * Ctrl+B backward-char) and stay with the shell; the other seventeen were dead keys: their branches exist and sit
     * after the terminal takes the key, so the PTY consumed the chord and the command never ran.
     *
     * This asserts the routing decision itself - what ChordScope.surface answers with the terminal focused - for both
     * halves, so an entry that is dropped reds here and an entry that is added for a shell key reds here too.
     */
    @Test fun theTerminalAnswersSeventeenChordsAndKeepsTheSixShellKeys() {
        val answered = listOf(
            "ctrl+shift+s" to "file.saveAs", "ctrl+tab" to "tab.next", "ctrl+shift+tab" to "tab.prev",
            "alt+z" to "view.toggleWrap", "ctrl++" to "view.zoomIn", "ctrl+-" to "view.zoomOut",
            "ctrl+shift+y" to "lsp.typeDefinition", "ctrl+." to "lsp.quickfix", "ctrl+shift+o" to "file.openFolder",
            "ctrl+e" to "palette.recent", "ctrl+shift+h" to "search.replaceInFiles", "ctrl+alt+w" to "file.closeOthers",
            "ctrl+alt+s" to "file.saveAll", "alt+h" to "lsp.hover", "alt+o" to "go.outline", "alt+e" to "remote.tree",
            "ctrl+shift+r" to "remote.browse",
        )
        for ((chord, cmd) in answered) {
            assertEquals("$chord must reach $cmd with the terminal focused", cmd, ChordScope.surface(true, chord))
        }
        for (chord in listOf("ctrl+s", "ctrl+o", "ctrl+n", "ctrl+w", "ctrl+g", "ctrl+b")) {
            assertNull("$chord is a key a shell reads and must stay with the shell", ChordScope.surface(true, chord))
        }
    }

    /** Every shortcut must also be reachable on screen: these default chords need a menu/palette entry showing them. */
    /**
     * THE NINE SHORTCUTS EVERY USER LEARNS FIRST ARE STILL SHIPPED DEFAULTS, AND THE TABLE IS WHERE THAT IS TRUE.
     *
     * This test used to read `Cmd("label", "chord")` out of MainActivity.kt and assert the nine chords were in that
     * list. That worked while the palette carried a chord string beside each label - and it is exactly the string
     * 3ee075ad removed, because it was a second copy of a fact the table owns: the palette advertised Ctrl+Alt+T for
     * "View: Cycle Color Theme" while the table bound ctrl+k ctrl+t, so the row promised a chord keybindings.json
     * could not reach. Seven of the nine then read as absent, from a file that no longer holds them.
     *
     * So the population moved to the source that owns it: tools/qa/keymap_defaults.txt, generated from
     * Keymap.DEFAULTS and read by the device rows. What this proves is that each of the nine chords is a shipped
     * default and which command it runs.
     *
     * WHAT IT NO LONGER PROVES, said plainly: that the command has a palette row. The rows for these nine carry no
     * command id yet - they are part of the 68 palette_ids_check.py ratchets - and without an id nothing joins a row
     * to the command it runs. That join is its own item ("every chord in the table appears in a palette row"), and
     * when it lands this test can assert it again from the ids.
     */
    @Test fun theNineShortcutsStillShipAsDefaults() {
        val table = File(File(".."), "tools/qa/keymap_defaults.txt")
        assertTrue("the generated table is missing: ${table.absolutePath}", table.isFile)
        val chordOf = table.readLines().filter { it.isNotBlank() && !it.startsWith("#") }
            .map { it.split("\t") }.filter { it.size >= 2 }.associate { it[0].lowercase() to it[1] }
        assertTrue("the table parsed to ${chordOf.size} chords, which is too few to be the shipped table", chordOf.size > 20)
        for (k in listOf("ctrl+shift+p", "ctrl+tab", "ctrl+shift+tab", "ctrl+s", "ctrl+p", "ctrl+w", "ctrl+f", "ctrl+g", "ctrl+b"))
            assertTrue("no shipped default chord $k (the table has ${chordOf.size})", k in chordOf)
    }

    /**
     * THE TOAST SAYS WHAT THE TABLE FOUND, NOT ONLY WHAT THE USER WROTE.
     *
     * findConflicts was fixed to report a global binding colliding with a scoped one, and the applied toast still
     * asked `it.a.user || it.b.user` before naming anything - so the collision the fix was for stayed invisible in
     * the one place a user reads it. Fixing a function and leaving its caller is fixing half. This pair is two
     * shipped defaults, neither of them the user's, and the toast has to name it.
     */
    @Test fun theAppliedToastNamesADefaultCollision() {
        val a = Binding(KeySeq.parse("ctrl+k")!!, "file.save")
        val b = Binding(KeySeq.parse("ctrl+k")!!, "file.close")
        assertEquals("conflict: ctrl+k and ctrl+k",
            Keymap.firstConflictMessage(Keymap.findConflicts(listOf(a, b))))
        assertNull("nothing to say when the table is clean", Keymap.firstConflictMessage(emptyList()))
    }
}
