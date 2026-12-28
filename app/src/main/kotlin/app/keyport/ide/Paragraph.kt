package app.keyport.ide

/**
 * The paragraph around a caret: the run of non-blank lines it sits in, as a character range.
 *
 * A paragraph is what prose is made of, and on a phone selecting one by dragging two handles is the gesture this
 * replaces - the reader wants the paragraph to copy it, quote it, embolden it or hand it to a search. `Go: Select
 * Block` is the other command and answers a different question: it walks the file's fold ranges, which are indentation
 * blocks in code, and a Markdown note has none.
 *
 * A blank line (only spaces or tabs) is the separator, so a paragraph is bounded by blank lines or by the document's
 * ends. The range covers the paragraph's own text and NOT the newline after it, so a copy does not paste a stray line
 * break. A caret on a blank line answers null: there is no paragraph there, and the caller says so instead of selecting
 * a neighbour the reader did not point at.
 */
object Paragraph {
    /** [start,end) of the paragraph around [offset], or null on a blank line / in an empty document. */
    fun range(text: String, offset: Int): Pair<Int, Int>? {
        if (text.isEmpty()) return null
        val starts = MdLineScan.starts(text)
        val last = starts.size - 1
        val o = offset.coerceIn(0, text.length)
        var line = 0
        for (i in starts.indices) if (starts[i] <= o) line = i else break
        fun body(l: Int): String {
            val s = starts[l]
            var e = text.indexOf('\n', s)
            if (e < 0) e = text.length
            return text.substring(s, e)
        }
        if (body(line).isBlank()) return null
        var first = line
        while (first > 0 && body(first - 1).isNotBlank()) first--
        var end = line
        while (end < last && body(end + 1).isNotBlank()) end++
        val start = starts[first]
        val stop = starts[end] + body(end).length
        return start to stop
    }
}
