package app.keyport.ide

/**
 * What "copy the terminal's output" means, as text.
 *
 * ON A PHONE THIS IS HOW A BUILD ERROR LEAVES THE APP. The pane already holds the screen and its scrollback ([TerminalPane.recentLines]),
 * but the only way out was copy mode: select with a finger, scroll, select again - for a stack trace that is twenty rows of dragging. The
 * copy should be the last N rows the reader can see, without the blank tail the screen keeps below the prompt.
 *
 * THE BLANK TAIL IS TRIMMED AND NOTHING ELSE IS: leading blank rows stay (they are where the command's output began), interior blank
 * rows stay (they are the paragraphing of the output), and only the run of empty rows at the very end is dropped, because those are the
 * unused rows of the screen rather than anything the shell printed.
 */
object TerminalText {
    /**
     * The first row at or after [from] that contains [needle], and the column it starts at, or null.
     *
     * CASE-INSENSITIVE, because a reader looking for "error" should not have to remember that the compiler wrote "Error:" - and the
     * search is over what the screen shows, so it is the same text they are reading. A blank needle matches nothing: an empty search
     * would answer row 0 every time, which reads as a hit.
     */
    fun find(lines: List<String>, needle: String, from: Int = 0): Pair<Int, Int>? {
        if (needle.isEmpty() || lines.isEmpty()) return null
        for (r in from.coerceAtLeast(0) until lines.size) {
            val c = lines[r].indexOf(needle, ignoreCase = true)
            if (c >= 0) return r to c
        }
        return null
    }

    /**
     * The last row before [before] (exclusive) that contains [needle], and the column it starts at, or null - the
     * backward sibling of [find], case-insensitive and blank-needle-refusing in the same way. [before] is clamped to
     * the list; a caller wrapping past the top asks again with rows.size.
     */
    fun findBack(lines: List<String>, needle: String, before: Int = lines.size): Pair<Int, Int>? {
        if (needle.isEmpty() || lines.isEmpty()) return null
        var r = (before - 1).coerceAtMost(lines.size - 1)
        while (r >= 0) {
            val c = lines[r].indexOf(needle, ignoreCase = true)
            if (c >= 0) return r to c
            r--
        }
        return null
    }

    /** The last [max] rows of [lines] as one string, with the empty rows at the end removed and nothing else touched. */
    fun copy(lines: List<String>, max: Int = 200): String {
        if (lines.isEmpty() || max <= 0) return ""
        val tail = if (lines.size > max) lines.subList(lines.size - max, lines.size) else lines
        var end = tail.size
        while (end > 0 && tail[end - 1].isBlank()) end--
        return tail.subList(0, end).joinToString("\n")
    }
}
