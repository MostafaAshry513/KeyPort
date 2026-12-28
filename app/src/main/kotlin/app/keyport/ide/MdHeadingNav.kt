package app.keyport.ide

/**
 * The next or previous heading line in a Markdown note, for jumping around a long one.
 *
 * Scrolling a note to find the next section on a phone is a fling and a squint; the headings are already in the file,
 * so the step is decided here and the caller only moves the caret. ATX headings only (`# ` through `###### `, with up
 * to three leading spaces, which is what CommonMark allows), and a heading inside a fenced code block is NOT a heading
 * - the fence scan is [MdLineScan]'s, the same one the heading and list cycles read.
 *
 * The step does not wrap: the last heading has no next one and the first has no previous one, so the caller can say so
 * instead of teleporting the reader to the other end of the note.
 */
object MdHeadingNav {
    private val ATX = Regex("^[ \\t]{0,3}#{1,6}([ \\t]+|$)")

    /**
     * The lines of the SECTION the caret is in: from the nearest heading at or above [line] (or the first line when the
     * note has no heading above it) to the line before the next heading, or the last line when there is none.
     *
     * Moving, copying or deleting a whole section on a phone means dragging a selection handle from one heading to the
     * next, which is the gesture this replaces. The range ends at the last character of the section's last line, so a
     * copy does not carry the newline that starts the next section.
     */
    fun section(content: String, line: Int): Pair<Int, Int>? {
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (line < 0 || line > last) return null
        val fenced = MdLineScan.fenced(content, starts)
        var first = 0
        for (l in line downTo 0) {
            if (fenced[l]) continue
            if (ATX.containsMatchIn(MdLineScan.body(content, starts, l))) { first = l; break }
        }
        var end = last
        for (l in line + 1..last) {
            if (fenced[l]) continue
            if (ATX.containsMatchIn(MdLineScan.body(content, starts, l))) { end = l - 1; break }
        }
        // A trailing blank line belongs to neither section.
        while (end > first && MdLineScan.body(content, starts, end).isBlank()) end--
        val stop = starts[end] + MdLineScan.body(content, starts, end).length
        return starts[first] to stop
    }

    /** The line of the next heading after [line], or the previous one before it; null when there is none. */
    fun step(content: String, line: Int, forward: Boolean): Int? {
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (line < 0 || line > last) return null
        val fenced = MdLineScan.fenced(content, starts)
        if (forward) {
            for (l in line + 1..last) {
                if (fenced[l]) continue
                if (ATX.containsMatchIn(MdLineScan.body(content, starts, l))) return l
            }
        } else {
            for (l in line - 1 downTo 0) {
                if (fenced[l]) continue
                if (ATX.containsMatchIn(MdLineScan.body(content, starts, l))) return l
            }
        }
        return null
    }
}
