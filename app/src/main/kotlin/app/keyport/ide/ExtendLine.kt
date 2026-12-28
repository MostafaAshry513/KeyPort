package app.keyport.ide

/**
 * Grow a selection down by one line, the way Shift+Down does on a desktop.
 *
 * Selecting four lines on a phone means dragging a handle and hoping; this grows the selection one line per press from
 * wherever it already is, which is the gesture a reader can aim. The start never moves - the selection only ever gets
 * bigger downward, so pressing it twice gives three lines and pressing it after a drag keeps what was dragged.
 *
 * A bare caret grows to its own whole line first, and a selection that already reaches the last line answers null, so
 * the caller can say it is at the end instead of silently doing nothing.
 */
object ExtendLine {
    /**
     * The other direction: drop the selection's LAST line, for a drag that went one line too far.
     *
     * A one-line selection collapses to the caret at its start, which is what "shrink" means when there is nothing left
     * to give back; an empty selection answers null, because there is nothing to shrink and the caller should say so.
     */
    fun shrink(text: String, start: Int, end: Int): Pair<Int, Int>? {
        val s = start.coerceIn(0, text.length)
        val e = end.coerceIn(0, text.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        if (a == b) return null
        var first = a
        while (first > 0 && text[first - 1] != '\n') first--
        var lastStart = b
        while (lastStart > 0 && text[lastStart - 1] != '\n') lastStart--
        if (lastStart <= first) return a to a
        return first to lastStart - 1
    }

    fun grow(text: String, start: Int, end: Int): Pair<Int, Int>? {
        val s = start.coerceIn(0, text.length)
        val e = end.coerceIn(0, text.length)
        val a = minOf(s, e)
        val b = maxOf(s, e)
        var first = a
        while (first > 0 && text[first - 1] != '\n') first--
        // The end of the line the selection currently reaches.
        var last = b
        while (last < text.length && text[last] != '\n') last++
        // A BARE CARET GROWS TO ITS OWN WHOLE LINE FIRST: pressing once selects the line the reader is on, pressing
        // again adds the next one. Growing straight past it would make the first press select two lines and the gesture
        // unlearnable.
        if (a == b) return first to last
        if (last >= text.length) return null
        // One more line down: from the newline to the end of the next line.
        var next = last + 1
        while (next < text.length && text[next] != '\n') next++
        return first to next
    }
}
