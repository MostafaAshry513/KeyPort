package app.keyport.ide

/**
 * The keymap as text: one `chord  command` per line, for a bug report or a note to a colleague.
 *
 * "Which chord runs that?" and "is that key taken?" are the two questions a reader asks about a keymap, and on a phone
 * the answer means opening the keybindings file and scrolling it. This writes the table the app is actually using - the
 * user's bindings where they exist, the defaults everywhere else - sorted by chord so the same question always gets the
 * same answer in the same place.
 *
 * A binding that is a REMOVAL (`-command`) is written as it is, because "this chord does nothing" is exactly what a
 * reader checking a key needs to see, and a binding with a context says so in brackets, which is the difference between
 * a chord that works everywhere and one that only works in the editor.
 */
object KeymapText {
    fun format(bindings: List<Binding>): String {
        val lines = bindings
            .filter { it.seq.chords.isNotEmpty() }
            .sortedWith(compareBy({ it.seq.toString() }, { it.command }))
            .map { b ->
                val ctx = b.whenCtx?.let { " [" + it + "]" } ?: ""
                b.seq.toString() + "  " + b.command + ctx
            }
        return lines.joinToString("\n")
    }
}
