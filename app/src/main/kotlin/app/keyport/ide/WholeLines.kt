package app.keyport.ide

/**
 * Grow a selection to whole lines: from column 0 of the line it starts on to the last character of the line it ends on.
 *
 * A selection made by dragging on a phone almost never lands on the line boundaries, and every command that works on
 * lines - sort, filter, number, indent, comment - reads whole lines. Without this the reader either drags again or gets
 * a result that includes half of the line above. The range stops at the last CHARACTER of the last line, so a copy or a
 * sort does not carry the newline that starts the next one.
 *
 * A caret with nothing selected grows to its own line, which is what a reader pressing it twice means.
 */
object WholeLines {
    fun range(text: String, start: Int, end: Int): Pair<Int, Int> {
        val s = start.coerceIn(0, text.length)
        val e = end.coerceIn(0, text.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        var first = a
        while (first > 0 && text[first - 1] != '\n') first--
        var last = b
        while (last < text.length && text[last] != '\n') last++
        return first to last
    }
}
