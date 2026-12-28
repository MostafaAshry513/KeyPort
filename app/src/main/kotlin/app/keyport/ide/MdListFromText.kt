package app.keyport.ide

/**
 * Turn a column, or one comma-separated line, into a Markdown bullet list.
 *
 * THE PASTE THAT ARRIVES AS DATA AND WANTS TO BE A LIST. A column copied out of a spreadsheet, a `SELECT` result or a
 * log is one item per line; a row of tags is one line with commas in it. Both are the same list to a reader, and both
 * need the same two characters in front of every item - on a phone, a `-` and a space per line, typed at the start of
 * each one.
 *
 * WHICH SEPARATOR IS CHOSEN, AND WHY IT IS DECIDED ONCE. When the selection has more than one line, the LINES are the
 * items and the commas inside a line are part of that item - a log line with commas in it is one item. When the
 * selection is a single line, there are no items to find on their own, so the line is split on commas (or semicolons
 * when there is no comma), which is the shape a tag row has. The decision is made once for the whole selection, so a
 * comma inside a multi-line item is never mistaken for a separator.
 *
 * EVERY ITEM IS TRIMMED AND THE BLANK ONES ARE DROPPED: a trailing newline is how a selection ends, not an item, and
 * `- ` with nothing after it is not a bullet. A `- ` or `* ` or `1. ` the item already carries is REPLACED rather than
 * doubled, so running the command twice gives the same answer as running it once.
 *
 * Nothing to list answers null, and the caller refuses instead of writing an empty list.
 */
object MdListFromText {
    private val MARKER = Regex("^[ \\t]*(?:[-*+]|[0-9]{1,9}[.)])[ \\t]+")

    fun of(text: String): String? {
        if (text.isBlank()) return null
        val lines = text.split("\n").filter { it.isNotBlank() }
        val items: List<String> = if (lines.size > 1) {
            lines
        } else {
            val one = lines.first()
            val sep = if (one.contains(',')) ',' else if (one.contains(';')) ';' else null
            if (sep == null) listOf(one) else one.split(sep)
        }
        // THE MARKER IS STRIPPED BEFORE THE ITEM IS TRIMMED: `- a` needs its space for the marker to be a marker, and a
        // trim first turns `- a` into `- a` with the space gone, which no longer matches and doubles the dash.
        val cleaned = items.map { MARKER.replace(it, "").trim() }.filter { it.isNotEmpty() }
        if (cleaned.isEmpty()) return null
        return cleaned.joinToString("\n") { "- " + it }
    }
}
