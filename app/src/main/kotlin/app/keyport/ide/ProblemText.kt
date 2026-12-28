package app.keyport.ide

/**
 * The open document's problems as text, for pasting into a message, an issue or a note.
 *
 * The problems panel is a list a reader scrolls; getting a problem OUT of the app on a phone means retyping the line,
 * the column and the message by hand, which is exactly the part a script or a colleague needs verbatim. One problem per
 * line, in reading order, in the shape every compiler and editor already uses:
 *
 *     notes.py:12:5: error: unexpected indent (pyflakes)
 *
 * The severity word is the one a person reads (`error`, `warning`, `info`, `hint`), and a producer or code is appended
 * in brackets only when it is known, so a line is never padded with empty punctuation. An empty list answers null: the
 * caller says there is nothing to copy instead of putting an empty string on the clipboard.
 */
object ProblemText {
    fun format(name: String, list: List<Diag>): String? {
        if (list.isEmpty()) return null
        val sorted = list.sortedWith(compareBy<Diag>({ it.line }, { it.col }))
        return sorted.joinToString("\n") { d ->
            val tag = listOfNotNull(d.source, d.code).joinToString("/")
            val where = name + ":" + (d.line + 1) + ":" + (d.col + 1)
            where + ": " + severity(d.severity) + ": " + d.message + (if (tag.isEmpty()) "" else " (" + tag + ")")
        }
    }

    fun severity(s: Int): String = when (s) {
        1 -> "error"
        2 -> "warning"
        3 -> "info"
        4 -> "hint"
        else -> "problem"
    }
}
