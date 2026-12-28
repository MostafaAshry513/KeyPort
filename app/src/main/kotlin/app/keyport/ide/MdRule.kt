package app.keyport.ide

/**
 * A Markdown horizontal rule inserted at the caret, with exactly one blank line on each side of it.
 *
 * `---` is another marker that has to start at column 0, which on a phone is the expensive column, and a rule typed
 * mid-paragraph does not render as a rule at all - it needs a blank line above and below. This inserts the marker and
 * the spacing together, and only the spacing it needs: a caret already at the start of a paragraph gets one blank line
 * above, not three, so pressing it twice does not leave a growing gap in the note.
 */
object MdRule {
    const val MARKER = "---"

    /** [text] with the rule inserted at [at], and the offset just after it. */
    fun insert(text: String, at: Int): Pair<String, Int> {
        val i = at.coerceIn(0, text.length)
        val before = text.substring(0, i)
        val after = text.substring(i)
        val prefix = when {
            before.isEmpty() -> ""
            before.endsWith("\n\n") -> ""
            before.endsWith("\n") -> "\n"
            else -> "\n\n"
        }
        val suffix = when {
            after.isEmpty() -> "\n"
            after.startsWith("\n\n") -> ""
            after.startsWith("\n") -> "\n"
            else -> "\n\n"
        }
        val out = before + prefix + MARKER + suffix + after
        return out to (i + prefix.length + MARKER.length)
    }
}
