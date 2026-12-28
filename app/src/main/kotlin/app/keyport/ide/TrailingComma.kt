package app.keyport.ide

/**
 * Put a trailing comma on every selected line, or take it off again.
 *
 * THE EDIT THAT IS ALWAYS THE SAME AND NEVER FREE. A JSON array, a JavaScript object literal, a Python tuple or a SQL
 * column list is written one item per line, and adding the comma to each line is the same keystroke repeated - on a
 * phone, at the end of every line, after the caret has been moved there. Removing them again is the same work in
 * reverse, which is what a reader does when the list stops being the last element.
 *
 * THE DECISION IS PER LINE, AND IT IS THE LINE'S OWN LAST CHARACTER THAT DECIDES. A line whose last non-space character
 * is `,` loses it; a line whose last non-space character is anything else gains one, inserted BEFORE its trailing
 * whitespace so the line's shape does not change. Blank lines are left exactly as they are - they carry no item.
 *
 * A COMMA IS NEVER ADDED AFTER AN OPENER, A CLOSER OR A COLON. `{`, `[`, `(` and `:` end a line that is opening
 * something, not a line that carries an item, and `{ ,` is not valid in any of the languages this is for. A closer is
 * the same argument from the other side: `},` is right for an element of an array and a syntax error for a block at the
 * top level, and this command cannot tell which one it is looking at - so it does not guess. The cost of that choice is
 * one comma the reader adds by hand; the cost of the other choice is a file that no longer parses. Those lines are
 * still cleaned in the REMOVING direction, which is the asymmetry a reader wants: the command can always take a stray
 * comma off, and it will not invent one where one may not go.
 *
 * Nothing changed - every line already carried what it should, or there was nothing but blank lines - answers null, and
 * the caller says so instead of writing an identical buffer.
 */
object TrailingComma {
    private val NO_COMMA = setOf('{', '[', '(', ':', '}', ']', ')')

    /** The toggled text, or null when no line would change. */
    fun toggle(text: String): String? {
        if (text.isEmpty()) return null
        val lines = text.split("\n")
        var changed = false
        val out = lines.map { line ->
            if (line.isBlank()) return@map line
            val body = line.trimEnd()
            val tail = line.substring(body.length)
            val last = body.lastOrNull() ?: return@map line
            when {
                last == ',' -> { changed = true; body.dropLast(1) + tail }
                last in NO_COMMA -> line
                else -> { changed = true; body + "," + tail }
            }
        }
        if (!changed) return null
        return out.joinToString("\n")
    }
}
