package app.keyport.ide

/**
 * Turn a column of values into a quoted list: `a`, `b`, `c` becomes `'a', 'b', 'c'`.
 *
 * THE LIST THAT IS ALWAYS TYPED BY HAND. A column copied out of a spreadsheet, a `SELECT` result or a log becomes the
 * body of a `WHERE x IN (...)` or a JavaScript array, and every value in it needs the same two quote marks and the same
 * comma. `Join Lines with a Separator` puts the commas in but leaves the quotes off, so the reader still types the pair
 * around every item - on a phone, that is two taps per value.
 *
 * WHAT IS AN ITEM. One non-blank line, trimmed. Blank lines are dropped rather than becoming `''`: a trailing newline is
 * how a selection ends, not a value, and an empty string in the list is almost never what the column meant. A value that
 * already carries the quote is NOT doubled silently - an inner quote is escaped the way the style's own language does it
 * (`''` for SQL's single quote, `""` for a double quote, a backslash for a backtick), so `it's` becomes `'it''s'` and
 * the statement still parses.
 *
 * Nothing to quote answers null, and the caller refuses out loud instead of writing an empty list.
 */
object QuotedList {
    /** The three quote styles, each with the mark it puts around an item and how it escapes that mark inside one. */
    enum class Style(val mark: String, val label: String) {
        SINGLE("'", "single quotes"),
        DOUBLE("\"", "double quotes"),
        BACKTICK("`", "backticks"),
    }

    /** Escape the style's own mark inside [item] so the quoted value is still the value. */
    fun escape(item: String, style: Style): String = when (style) {
        QuotedList.Style.SINGLE -> item.replace("'", "''")
        QuotedList.Style.DOUBLE -> item.replace("\"", "\"\"")
        QuotedList.Style.BACKTICK -> item.replace("`", "\\`")
    }

    /** The quoted, comma-separated list for [text]'s non-blank lines, or null when there are none. */
    fun join(text: String, style: Style): String? {
        val items = text.split("\n").map { it.trim() }.filter { it.isNotEmpty() }
        if (items.isEmpty()) return null
        return items.joinToString(", ") { style.mark + escape(it, style) + style.mark }
    }
}
