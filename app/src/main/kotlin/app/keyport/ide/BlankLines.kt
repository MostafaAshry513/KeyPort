package app.keyport.ide

/**
 * Collapse a run of blank lines to a single blank line, in the selected lines or the whole document.
 *
 * `Edit: Remove Blank Lines` deletes every blank line, which is right for compacting a list and wrong for prose: a
 * paragraph break is a blank line, and a note that has grown three of them between two paragraphs needs one, not none.
 * This keeps the break and drops the extra ones, so the answer is the document a reader would have typed.
 *
 * The range is replaced as one edit (one undo) and nothing outside it is touched; a range with no run of two or more
 * blank lines answers null, because there is nothing to do and the caller should say so rather than rewrite the buffer
 * with itself.
 */
object BlankLines {
    /** [start,end) replaced by [text]; [removed] is how many blank lines went. */
    data class Result(val start: Int, val end: Int, val text: String, val removed: Int)

    fun collapse(content: String, firstLine: Int, lastLine: Int): Result? {
        val starts = MdLineScan.starts(content)
        val last = starts.size - 1
        if (firstLine > last) return null
        val f = firstLine.coerceIn(0, last)
        val l = lastLine.coerceIn(f, last)
        val start = starts[f]
        // The last line's own newline belongs to the range, or the join would glue it to the line after.
        val end = if (l < last) starts[l + 1] else content.length
        val slice = content.substring(start, end)
        val trailing = slice.endsWith("\n")
        val body = if (trailing) slice.dropLast(1) else slice
        val out = ArrayList<String>()
        var removed = 0
        for (line in body.split("\n")) {
            if (line.isBlank() && out.isNotEmpty() && out.last().isBlank()) { removed++; continue }
            out.add(line)
        }
        if (removed == 0) return null
        return Result(start, end, out.joinToString("\n") + (if (trailing) "\n" else ""), removed)
    }
}
