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
